import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

/// Notificaciones locales. Siempre "best effort": si la plataforma no las
/// soporta o el usuario no da permiso, la app continúa sin ellas y los
/// recordatorios siguen visibles en el dashboard.
class LocalNotifications {
  LocalNotifications._();
  static final instance = LocalNotifications._();
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _details = NotificationDetails(
    android: AndroidNotificationDetails('hada_reminders', 'Recordatorios',
        channelDescription: 'Tareas, préstamos, descansos y estudio', importance: Importance.defaultImportance),
    iOS: DarwinNotificationDetails(),
    macOS: DarwinNotificationDetails(),
    linux: LinuxNotificationDetails(),
  );

  Future<void> init() async {
    try {
      tzdata.initializeTimeZones();
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(),
          macOS: DarwinInitializationSettings(),
          linux: LinuxInitializationSettings(defaultActionName: 'Abrir HaDa Dent'),
          windows: WindowsInitializationSettings(
            appName: 'HaDa Dent',
            appUserModelId: 'com.hadadent.app',
            guid: '6f1d3c3e-8f5a-4d55-9a8e-2b9e1c0a7d41',
          ),
        ),
      );
      _ready = true;
    } catch (e) {
      debugPrint('Notificaciones no disponibles: $e');
    }
  }

  Future<void> requestPermission() async {
    if (!_ready) return;
    try {
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      await _plugin
          .resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, sound: true);
    } catch (_) {}
  }

  Future<void> show(int id, String title, String body) async {
    if (!_ready) return;
    try {
      await _plugin.show(id: id, title: title, body: body, notificationDetails: _details);
    } catch (_) {}
  }

  /// Programa una notificación en un instante absoluto (UTC).
  Future<void> scheduleAt(int id, DateTime when, String title, String body) async {
    if (!_ready || kIsWeb || when.isBefore(DateTime.now())) return;
    try {
      await _plugin.zonedSchedule(
        id: id,
        scheduledDate: tz.TZDateTime.from(when.toUtc(), tz.UTC),
        notificationDetails: _details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        title: title,
        body: body,
      );
    } catch (_) {}
  }

  Future<void> cancel(int id) async {
    if (!_ready) return;
    try {
      await _plugin.cancel(id: id);
    } catch (_) {}
  }

  /// Id estable a partir de un uuid.
  static int idFor(String key) => key.hashCode & 0x7fffffff;
}
