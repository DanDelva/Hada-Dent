import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hada_dent/app/router.dart';
import 'package:hada_dent/app/theme.dart';
import 'package:hada_dent/core/widgets/common.dart';
import 'package:hada_dent/core/auth/session.dart';
import 'package:hada_dent/core/db/database.dart';
import 'package:hada_dent/core/providers.dart';
import 'package:hada_dent/core/settings.dart';
import 'package:hada_dent/core/util/seed.dart';
import 'package:hada_dent/main.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Recorre todas las pantallas sin red ni IA: ninguna debe fallar ni quedar
/// vacía. Verifica la regla "la IA nunca bloquea la app".
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  Future<(ProviderContainer, AppDatabase)> boot(
    WidgetTester tester, {
    bool onboarded = true,
    Size size = const Size(1280, 900),
  }) async {
    SharedPreferences.setMockInitialValues({
      if (onboarded)
        'hada_settings_v1': jsonEncode(
          const AppSettings(
            onboarded: true,
            userName: 'Ana López',
            aiEnabled: true,
          ).toJson(),
        ),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final c = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue('test-device'),
        secretStoreProvider.overrideWithValue(MemorySecretStore()),
      ],
    );
    await tester.runAsync(() => seedInitialData(c.read(storeProvider)));
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    await tester.pumpWidget(
      UncontrolledProviderScope(container: c, child: const HadaDentApp()),
    );
    await tester.pump(const Duration(milliseconds: 300));
    return (c, db);
  }

  Future<void> close(
    WidgetTester tester,
    ProviderContainer c,
    AppDatabase db,
  ) async {
    await tester.pumpWidget(const SizedBox());
    c.dispose();
    // drift agenda un temporizador de limpieza al cancelar streams.
    await tester.pump(const Duration(seconds: 1));
    // Operaciones de drift iniciadas dentro de la zona de tiempo simulado
    // pueden quedar pendientes; la base en memoria se descarta sin esperar.
    unawaited(db.close());
    tester.view.reset();
  }

  testWidgets('sin onboarding muestra la bienvenida', (tester) async {
    final (c, db) = await boot(tester, onboarded: false);
    expect(find.textContaining('HaDa Dent'), findsWidgets);
    expect(
      c.read(routerProvider).routerDelegate.currentConfiguration.uri.path,
      '/welcome',
    );
    await close(tester, c, db);
  });

  for (final size in const [Size(1280, 900), Size(390, 844)]) {
    testWidgets(
      'todas las pantallas cargan sin IA ni red (${size.width.toInt()}px)',
      (tester) async {
        final (c, db) = await boot(tester, size: size);
        expect(find.textContaining('Ana'), findsWidgets);
        const routes = [
          '/',
          '/organizer',
          '/search?q=conducto',
          '/focus',
          '/calculators',
          '/learn',
          '/learn/endo',
          '/learn/endo/protocol/aislamiento',
          '/learn/anatomy',
          '/learn/anatomy/36',
          '/learn/simulations',
          '/learn/simulations/canales?level=beginner',
          '/learn/study',
          '/learn/study/flashcards',
          '/learn/study/quiz',
          '/learn/library',
          '/clinic',
          '/clinic/odontogram',
          '/clinic/records',
          '/clinic/checklists',
          '/clinic/biosafety',
          '/clinic/radiology',
          '/clinic/instruments',
          '/clinic/materials',
          '/clinic/scanner',
          '/clinic/portfolio',
          '/mentor',
          '/profile',
          '/profile/settings',
          '/profile/account',
          '/profile/achievements',
          '/profile/reports',
          '/profile/community',
        ];
        // Se recorren todas las rutas y se reportan juntas las que fallen.
        final failures = <String>[];
        final previous = FlutterError.onError;
        String? current;
        FlutterError.onError = (d) => failures.add('$current: ${d.exceptionAsString().split('\n').first}');
        for (final r in routes) {
          current = r;
          c.read(routerProvider).go(r);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          if (find.byType(Scaffold).evaluate().isEmpty) failures.add('$r: sin Scaffold');
        }
        FlutterError.onError = previous;
        await close(tester, c, db);
        expect(failures, isEmpty);
      },
    );
  }

  testWidgets('el Mentor responde con búsqueda local cuando no hay IA', (
    tester,
  ) async {
    final (c, db) = await boot(tester);
    c.read(routerProvider).go('/mentor');
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Desconectado'), findsOneWidget);
    await tester.enterText(
      find.byType(TextField).last,
      '¿Qué es la conductometría?',
    );
    await tester.tap(find.byIcon(Icons.send_rounded));
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('Búsqueda local (sin IA)'), findsOneWidget);
    await close(tester, c, db);
  });

  for (final b in Brightness.values) {
    testWidgets('hoja de formulario de vidrio (${b.name})', (tester) async {
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(b),
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => showFormSheet<void>(context, title: 'Nueva tarea', builder: (_) => const TextField()),
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();
      expect(find.text('Nueva tarea'), findsOneWidget);
      expect(find.byType(TextField), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }
}
