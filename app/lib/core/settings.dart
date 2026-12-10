import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum SyncProvider { none, fastapi, firebase }

/// Preferencias no sensibles. Los tokens van en almacenamiento seguro.
class AppSettings {
  const AppSettings({
    this.themeMode = ThemeMode.system,
    this.aiEnabled = true,
    this.backendUrl = const String.fromEnvironment('HADA_API_URL', defaultValue: ''),
    this.syncProvider = SyncProvider.none,
    this.firebaseApiKey = const String.fromEnvironment('FIREBASE_API_KEY', defaultValue: ''),
    this.firebaseProjectId = const String.fromEnvironment('FIREBASE_PROJECT_ID', defaultValue: ''),
    this.googleClientId = const String.fromEnvironment('GOOGLE_CLIENT_ID', defaultValue: ''),
    this.driveLinked = false,
    this.syncClinicalRecords = false,
    this.notificationsEnabled = true,
    this.onboarded = false,
    this.userName = '',
    this.university = '',
    this.semester = '',
    this.role = 'student',
    this.currency = 'MXN',
    this.monthlyBudget = 0,
    this.pomodoroWork = 25,
    this.pomodoroBreak = 5,
    this.postureReminderMin = 30,
  });

  final ThemeMode themeMode;
  final bool aiEnabled;
  final String backendUrl;
  final SyncProvider syncProvider;
  final String firebaseApiKey;
  final String firebaseProjectId;

  /// ID de cliente OAuth *web* del proyecto de Firebase (no es secreto). Habilita
  /// "Continuar con Google" en web y Android.
  final String googleClientId;

  /// El usuario vinculó su Google Drive (solo lectura) para importar documentos.
  final bool driveLinked;
  final bool syncClinicalRecords;
  final bool notificationsEnabled;
  final bool onboarded;
  final String userName;
  final String university;
  final String semester;
  final String role;
  final String currency;
  final double monthlyBudget;
  final int pomodoroWork;
  final int pomodoroBreak;
  final int postureReminderMin;

  bool get hasBackend => backendUrl.trim().isNotEmpty;
  bool get hasFirebase => firebaseApiKey.trim().isNotEmpty && firebaseProjectId.trim().isNotEmpty;
  bool get hasGoogleClient => googleClientId.trim().endsWith('.apps.googleusercontent.com');

  AppSettings copyWith({
    ThemeMode? themeMode,
    bool? aiEnabled,
    String? backendUrl,
    SyncProvider? syncProvider,
    String? firebaseApiKey,
    String? firebaseProjectId,
    String? googleClientId,
    bool? driveLinked,
    bool? syncClinicalRecords,
    bool? notificationsEnabled,
    bool? onboarded,
    String? userName,
    String? university,
    String? semester,
    String? role,
    String? currency,
    double? monthlyBudget,
    int? pomodoroWork,
    int? pomodoroBreak,
    int? postureReminderMin,
  }) =>
      AppSettings(
        themeMode: themeMode ?? this.themeMode,
        aiEnabled: aiEnabled ?? this.aiEnabled,
        backendUrl: backendUrl ?? this.backendUrl,
        syncProvider: syncProvider ?? this.syncProvider,
        firebaseApiKey: firebaseApiKey ?? this.firebaseApiKey,
        firebaseProjectId: firebaseProjectId ?? this.firebaseProjectId,
        googleClientId: googleClientId ?? this.googleClientId,
        driveLinked: driveLinked ?? this.driveLinked,
        syncClinicalRecords: syncClinicalRecords ?? this.syncClinicalRecords,
        notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
        onboarded: onboarded ?? this.onboarded,
        userName: userName ?? this.userName,
        university: university ?? this.university,
        semester: semester ?? this.semester,
        role: role ?? this.role,
        currency: currency ?? this.currency,
        monthlyBudget: monthlyBudget ?? this.monthlyBudget,
        pomodoroWork: pomodoroWork ?? this.pomodoroWork,
        pomodoroBreak: pomodoroBreak ?? this.pomodoroBreak,
        postureReminderMin: postureReminderMin ?? this.postureReminderMin,
      );

  Map<String, dynamic> toJson() => {
        'themeMode': themeMode.name,
        'aiEnabled': aiEnabled,
        'backendUrl': backendUrl,
        'syncProvider': syncProvider.name,
        'firebaseApiKey': firebaseApiKey,
        'firebaseProjectId': firebaseProjectId,
        'googleClientId': googleClientId,
        'driveLinked': driveLinked,
        'syncClinicalRecords': syncClinicalRecords,
        'notificationsEnabled': notificationsEnabled,
        'onboarded': onboarded,
        'userName': userName,
        'university': university,
        'semester': semester,
        'role': role,
        'currency': currency,
        'monthlyBudget': monthlyBudget,
        'pomodoroWork': pomodoroWork,
        'pomodoroBreak': pomodoroBreak,
        'postureReminderMin': postureReminderMin,
      };

  factory AppSettings.fromJson(Map<String, dynamic> j) {
    const d = AppSettings();
    T pick<T>(String k, T fallback) => j[k] is T ? j[k] as T : fallback;
    return AppSettings(
      themeMode: ThemeMode.values.firstWhere((m) => m.name == j['themeMode'], orElse: () => d.themeMode),
      aiEnabled: pick('aiEnabled', d.aiEnabled),
      backendUrl: pick<String>('backendUrl', '').isEmpty ? d.backendUrl : j['backendUrl'] as String,
      syncProvider:
          SyncProvider.values.firstWhere((m) => m.name == j['syncProvider'], orElse: () => d.syncProvider),
      firebaseApiKey: pick<String>('firebaseApiKey', '').isEmpty ? d.firebaseApiKey : j['firebaseApiKey'] as String,
      firebaseProjectId:
          pick<String>('firebaseProjectId', '').isEmpty ? d.firebaseProjectId : j['firebaseProjectId'] as String,
      googleClientId: pick<String>('googleClientId', '').isEmpty ? d.googleClientId : j['googleClientId'] as String,
      driveLinked: pick('driveLinked', d.driveLinked),
      syncClinicalRecords: pick('syncClinicalRecords', d.syncClinicalRecords),
      notificationsEnabled: pick('notificationsEnabled', d.notificationsEnabled),
      onboarded: pick('onboarded', d.onboarded),
      userName: pick('userName', d.userName),
      university: pick('university', d.university),
      semester: pick('semester', d.semester),
      role: pick('role', d.role),
      currency: pick('currency', d.currency),
      monthlyBudget: (j['monthlyBudget'] as num?)?.toDouble() ?? d.monthlyBudget,
      pomodoroWork: pick('pomodoroWork', d.pomodoroWork),
      pomodoroBreak: pick('pomodoroBreak', d.pomodoroBreak),
      postureReminderMin: pick('postureReminderMin', d.postureReminderMin),
    );
  }
}

final sharedPrefsProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPrefsProvider debe sobrescribirse en main()');
});

class SettingsNotifier extends Notifier<AppSettings> {
  static const _key = 'hada_settings_v1';

  @override
  AppSettings build() {
    final raw = ref.watch(sharedPrefsProvider).getString(_key);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> update(AppSettings Function(AppSettings s) fn) async {
    state = fn(state);
    await ref.read(sharedPrefsProvider).setString(_key, jsonEncode(state.toJson()));
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);
