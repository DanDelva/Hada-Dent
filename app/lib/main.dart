import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import 'app/router.dart';
import 'app/theme.dart';
import 'core/auth/session.dart';
import 'core/db/database.dart';
import 'core/providers.dart';
import 'core/settings.dart';
import 'core/util/notifications.dart';
import 'core/util/seed.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = await SharedPreferences.getInstance();
  var deviceId = prefs.getString('hada_device_id');
  if (deviceId == null) {
    deviceId = const Uuid().v4();
    await prefs.setString('hada_device_id', deviceId);
  }
  final db = AppDatabase.open();
  final pinEnabled = await AppLock(const SecureSecretStore()).isEnabled();
  // Las notificaciones no bloquean el arranque.
  LocalNotifications.instance.init();

  final container = ProviderContainer(overrides: [
    sharedPrefsProvider.overrideWithValue(prefs),
    databaseProvider.overrideWithValue(db),
    deviceIdProvider.overrideWithValue(deviceId),
    pinEnabledProvider.overrideWithValue(pinEnabled),
  ]);
  await seedInitialData(container.read(storeProvider));
  runApp(UncontrolledProviderScope(container: container, child: const HadaDentApp()));
}

class HadaDentApp extends ConsumerWidget {
  const HadaDentApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final themeMode = ref.watch(settingsProvider.select((s) => s.themeMode));
    return MaterialApp.router(
      title: 'HaDa Dent',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(Brightness.light),
      darkTheme: buildTheme(Brightness.dark),
      themeMode: themeMode,
      routerConfig: ref.watch(routerProvider),
      locale: const Locale('es'),
      supportedLocales: const [Locale('es'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
    );
  }
}
