import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hada_dent/app/router.dart';
import 'package:hada_dent/app/theme.dart';
import 'package:hada_dent/core/widgets/common.dart';
import 'package:hada_dent/core/auth/google_auth.dart';
import 'package:hada_dent/core/auth/session.dart';
import 'package:hada_dent/core/db/database.dart';
import 'package:hada_dent/core/drive/drive_api.dart';
import 'package:dio/dio.dart';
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
    AppSettings settings = const AppSettings(onboarded: true, userName: 'Ana López', aiEnabled: true),
    List<dynamic> overrides = const [],
  }) async {
    SharedPreferences.setMockInitialValues({
      if (onboarded) 'hada_settings_v1': jsonEncode(settings.toJson()),
    });
    final prefs = await SharedPreferences.getInstance();
    final db = AppDatabase(NativeDatabase.memory());
    final c = ProviderContainer(
      overrides: [
        sharedPrefsProvider.overrideWithValue(prefs),
        databaseProvider.overrideWithValue(db),
        deviceIdProvider.overrideWithValue('test-device'),
        secretStoreProvider.overrideWithValue(MemorySecretStore()),
        ...overrides.cast(),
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
          '/learn/library/drive',
          '/learn/boards',
          '/learn/atlas3d',
          '/learn/atlas3d/tooth/36',
          '/learn/atlas3d/tooth/21',
          '/learn/atlas3d/topic/endodoncia',
          '/learn/atlas3d/topic/implante',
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
          '/profile/guide',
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

  testWidgets('Continuar con Google inicia sesión en Firebase con el ID token', (tester) async {
    final google = _FakeGoogleAuth();
    // Al iniciar sesión arranca la sincronización, que escucha la conectividad.
    final m = tester.binding.defaultBinaryMessenger;
    m.setMockStreamHandler(const EventChannel('dev.fluttercommunity.plus/connectivity_status'),
        MockStreamHandler.inline(onListen: (_, _) {}));
    m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity'), (_) async => ['none']);
    addTearDown(() {
      m.setMockStreamHandler(const EventChannel('dev.fluttercommunity.plus/connectivity_status'), null);
      m.setMockMethodCallHandler(const MethodChannel('dev.fluttercommunity.plus/connectivity'), null);
    });
    final (c, db) = await boot(
      tester,
      size: const Size(390, 1400),
      settings: const AppSettings(
        onboarded: true,
        userName: 'Ana López',
        syncProvider: SyncProvider.firebase,
        firebaseApiKey: 'clave-web',
        firebaseProjectId: 'hada-dent-demo',
        googleClientId: '123-abc.apps.googleusercontent.com',
      ),
      overrides: [
        googleAuthProvider.overrideWithValue(google),
        authServiceProvider.overrideWith((ref) => _FakeAuthService(ref.watch(secretStoreProvider), () => ref.read(settingsProvider))),
      ],
    );
    c.read(routerProvider).go('/profile/account');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Continuar con Google'), findsOneWidget);
    await tester.ensureVisible(find.text('Continuar con Google'));
    await tester.tap(find.text('Continuar con Google'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(google.initializedWith, '123-abc.apps.googleusercontent.com');
    expect(find.text('ana@gmail.com'), findsOneWidget);
    expect(c.read(sessionProvider).value?.userId, 'uid-google');
    await close(tester, c, db);
  });

  testWidgets('sin Client ID, Google explica qué falta en vez de un botón inerte', (tester) async {
    final (c, db) = await boot(
      tester,
      settings: const AppSettings(onboarded: true, userName: 'Ana', syncProvider: SyncProvider.firebase),
    );
    c.read(routerProvider).go('/profile/account');
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Continuar con Google'), findsNothing);
    expect(find.textContaining('escribe arriba el Client ID web'), findsOneWidget);
    await close(tester, c, db);
  });

  testWidgets('Google Drive: explora carpetas e importa a la biblioteca', (tester) async {
    final http = _DriveHttp();
    final (c, db) = await boot(
      tester,
      size: const Size(390, 1200),
      settings: const AppSettings(
        onboarded: true,
        userName: 'Ana',
        googleClientId: '123-abc.apps.googleusercontent.com',
        driveLinked: true,
      ),
      overrides: [
        driveApiProvider.overrideWithValue(DriveApi(
          ({required bool interactive, bool refresh = false}) async => 'token',
          dio: Dio()..httpClientAdapter = http,
        )),
      ],
    );
    Future<void> settle() async {
      for (var i = 0; i < 6; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    c.read(routerProvider).go('/learn/library/drive');
    await settle();
    // "Clínica" también es una pestaña de la barra inferior: se busca la carpeta.
    final carpeta = find.widgetWithText(ListTile, 'Clínica');
    expect(carpeta, findsOneWidget);
    expect(find.text('Guía de endodoncia.pdf'), findsOneWidget);

    await tester.tap(carpeta);
    await settle();
    expect(http.lastQuery, contains("'carpeta-1' in parents"));
    expect(find.text('Apuntes de operatoria'), findsOneWidget);

    await tester.tap(find.text('Apuntes de operatoria'));
    await settle();
    final docs = await tester.runAsync(() => c.read(storeProvider).all(T.document));
    expect(docs!.single.data['name'], 'Apuntes de operatoria.docx');
    expect(docs.single.data['driveId'], 'doc-1');
    expect(docs.single.data['source'], 'drive');
    expect(find.textContaining('en tu biblioteca'), findsOneWidget);
    await close(tester, c, db);
  });

  testWidgets('el Organizador visual muestra tableros y mueve tarjetas', (tester) async {
    final (c, db) = await boot(tester, size: const Size(1280, 900));
    final store = c.read(storeProvider);
    final board = (await tester.runAsync(() => store.put(T.board, {'name': 'Parcial 2', 'order': 0, 'color': 0xFF7C3AED})))!;
    final note = (await tester.runAsync(() => store.put(T.studyNote, {'kind': 'summary', 'title': 'Caries rampante', 'body': 'Factores de riesgo'})))!;
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 40)));
        await tester.pump(const Duration(milliseconds: 150));
      }
    }

    c.read(routerProvider).go('/learn/boards');
    await settle();
    expect(find.text('Bandeja'), findsOneWidget);
    expect(find.text('Parcial 2'), findsOneWidget);
    expect(find.text('Caries rampante'), findsOneWidget);

    final card = find.ancestor(of: find.text('Caries rampante'), matching: find.byType(InkWell)).first;
    await tester.tap(find.descendant(of: card, matching: find.byTooltip('Opciones')));
    await settle();
    await tester.tap(find.text('Mover a…'));
    await settle();
    await tester.tap(find.widgetWithText(ListTile, 'Parcial 2'));
    await settle();
    final moved = await tester.runAsync(() => store.get(note.id));
    expect(moved!.data['boardId'], board.id);
    expect(moved.data['body'], 'Factores de riesgo');

    await tester.tap(find.byTooltip('Ver en mosaico'));
    await settle();
    expect(find.text('Caries rampante'), findsOneWidget);
    await close(tester, c, db);
  });
}

class _FakeGoogleAuth extends GoogleAuth {
  String? initializedWith;
  @override
  bool get usesOfficialButton => false;
  @override
  Future<void> ensureInitialized(String webClientId) async => initializedWith = webClientId;
  @override
  Future<String> authenticate() async => 'google-id-token';
  @override
  Future<void> signOut() async {}
}

class _FakeAuthService extends AuthService {
  _FakeAuthService(super.secrets, super.settings);
  @override
  Future<CloudSession> signInWithGoogleIdToken(String idToken) async {
    expect(idToken, 'google-id-token');
    return CloudSession(
      provider: SyncProvider.firebase,
      userId: 'uid-google',
      email: 'ana@gmail.com',
      token: 't',
      refreshToken: 'r',
      expiresAt: DateTime.now().add(const Duration(hours: 1)),
    );
  }
}

/// Drive falso: raíz con una carpeta y un PDF; la carpeta tiene un Documento de Google.
class _DriveHttp implements HttpClientAdapter {
  String lastQuery = '';
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<List<int>>? requestStream, Future<void>? cancelFuture) async {
    if (o.path.endsWith('/files')) {
      lastQuery = '${o.queryParameters['q']}';
      final files = lastQuery.contains("'carpeta-1' in parents")
          ? [
              {'id': 'doc-1', 'name': 'Apuntes de operatoria', 'mimeType': 'application/vnd.google-apps.document'},
            ]
          : [
              {'id': 'carpeta-1', 'name': 'Clínica', 'mimeType': DriveFile.folderMime},
              {'id': 'pdf-1', 'name': 'Guía de endodoncia.pdf', 'mimeType': 'application/pdf', 'size': '4096'},
            ];
      return ResponseBody.fromString(jsonEncode({'files': files}), 200, headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      });
    }
    return ResponseBody.fromBytes(utf8.encode('contenido'), 200);
  }

  @override
  void close({bool force = false}) {}
}
