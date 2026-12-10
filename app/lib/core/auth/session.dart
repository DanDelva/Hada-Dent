import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../settings.dart';

/// Almacenamiento de secretos (tokens, hash del PIN).
abstract class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String? value);
}

class SecureSecretStore implements SecretStore {
  const SecureSecretStore();
  static const _s = FlutterSecureStorage();
  @override
  Future<String?> read(String key) async {
    try {
      return await _s.read(key: key);
    } catch (_) {
      return null; // p. ej. llavero no disponible: la app sigue funcionando
    }
  }

  @override
  Future<void> write(String key, String? value) async {
    try {
      if (value == null) {
        await _s.delete(key: key);
      } else {
        await _s.write(key: key, value: value);
      }
    } catch (_) {}
  }
}

class MemorySecretStore implements SecretStore {
  final _m = <String, String>{};
  @override
  Future<String?> read(String key) async => _m[key];
  @override
  Future<void> write(String key, String? value) async => value == null ? _m.remove(key) : _m[key] = value;
}

final secretStoreProvider = Provider<SecretStore>((ref) => const SecureSecretStore());

/// Sesión de cuenta en la nube (opcional: la app funciona sin ella).
class CloudSession {
  CloudSession({
    required this.provider,
    required this.userId,
    required this.email,
    required this.token,
    required this.refreshToken,
    required this.expiresAt,
    this.role = 'student',
  });

  final SyncProvider provider;
  final String userId;
  final String email;
  final String token;
  final String refreshToken;
  final DateTime expiresAt;
  final String role;

  bool get expiringSoon => DateTime.now().isAfter(expiresAt.subtract(const Duration(minutes: 2)));

  Map<String, dynamic> toJson() => {
        'provider': provider.name,
        'userId': userId,
        'email': email,
        'token': token,
        'refreshToken': refreshToken,
        'expiresAt': expiresAt.toIso8601String(),
        'role': role,
      };

  factory CloudSession.fromJson(Map<String, dynamic> j) => CloudSession(
        provider: SyncProvider.values.byName(j['provider'] as String),
        userId: j['userId'] as String,
        email: j['email'] as String,
        token: j['token'] as String,
        refreshToken: j['refreshToken'] as String,
        expiresAt: DateTime.parse(j['expiresAt'] as String),
        role: (j['role'] as String?) ?? 'student',
      );
}

class AuthException implements Exception {
  AuthException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Traduce errores de Firebase Identity Toolkit al español.
String firebaseErrorEs(String code) => switch (code.split(' ').first) {
      'EMAIL_EXISTS' => 'Ese correo ya tiene una cuenta.',
      'EMAIL_NOT_FOUND' || 'INVALID_PASSWORD' || 'INVALID_LOGIN_CREDENTIALS' => 'Correo o contraseña incorrectos.',
      'WEAK_PASSWORD' => 'La contraseña debe tener al menos 6 caracteres.',
      'INVALID_EMAIL' => 'Correo no válido.',
      'TOO_MANY_ATTEMPTS_TRY_LATER' => 'Demasiados intentos. Intenta más tarde.',
      'USER_DISABLED' => 'La cuenta está deshabilitada.',
      'OPERATION_NOT_ALLOWED' => 'Habilita ese proveedor (Email/Password o Google) en Firebase → Authentication.',
      'INVALID_IDP_RESPONSE' => 'Firebase no aceptó la cuenta de Google: revisa que el Client ID web sea del mismo proyecto.',
      'API_KEY_INVALID' || 'INVALID_API_KEY' => 'La API key de Firebase no es válida.',
      _ => 'Error de autenticación ($code).',
    };

class AuthService {
  AuthService(this._secrets, this._settings, {Dio? dio})
      : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 12), receiveTimeout: const Duration(seconds: 20)));

  final SecretStore _secrets;
  final AppSettings Function() _settings;
  final Dio _dio;
  static const _key = 'hada_cloud_session';

  Future<CloudSession?> load() async {
    final raw = await _secrets.read(_key);
    if (raw == null) return null;
    try {
      return CloudSession.fromJson((jsonDecode(raw) as Map).cast<String, dynamic>());
    } catch (_) {
      return null;
    }
  }

  Future<void> _save(CloudSession? s) => _secrets.write(_key, s == null ? null : jsonEncode(s.toJson()));

  Future<void> signOut() => _save(null);

  String _api(String path) {
    final base = _settings().backendUrl.trim().replaceAll(RegExp(r'/+$'), '');
    if (base.isEmpty) throw AuthException('Configura la URL del servidor HaDa Dent en Ajustes.');
    return '$base$path';
  }

  Future<CloudSession> signIn(SyncProvider p, String email, String password, {bool register = false, String? name}) async {
    final s = switch (p) {
      SyncProvider.firebase => await _firebaseAuth(email, password, register: register),
      SyncProvider.fastapi => await _fastapiAuth(email, password, register: register, name: name),
      SyncProvider.none => throw AuthException('Selecciona un proveedor de sincronización.'),
    };
    await _save(s);
    return s;
  }

  Future<CloudSession> _firebaseAuth(String email, String password, {required bool register}) async {
    final cfg = _settings();
    if (!cfg.hasFirebase) throw AuthException('Configura API key y Project ID de Firebase en Ajustes.');
    final op = register ? 'signUp' : 'signInWithPassword';
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        'https://identitytoolkit.googleapis.com/v1/accounts:$op',
        queryParameters: {'key': cfg.firebaseApiKey.trim()},
        data: {'email': email.trim(), 'password': password, 'returnSecureToken': true},
      );
      final d = r.data!;
      return CloudSession(
        provider: SyncProvider.firebase,
        userId: d['localId'] as String,
        email: d['email'] as String,
        token: d['idToken'] as String,
        refreshToken: d['refreshToken'] as String,
        expiresAt: DateTime.now().add(Duration(seconds: int.parse('${d['expiresIn']}'))),
      );
    } on DioException catch (e) {
      throw AuthException(_firebaseMessage(e));
    }
  }

  /// Intercambia el ID token de Google por una sesión de Firebase (REST, plan Spark).
  Future<CloudSession> signInWithGoogleIdToken(String idToken) async {
    final cfg = _settings();
    if (!cfg.hasFirebase) throw AuthException('Configura API key y Project ID de Firebase en Ajustes.');
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        'https://identitytoolkit.googleapis.com/v1/accounts:signInWithIdp',
        queryParameters: {'key': cfg.firebaseApiKey.trim()},
        data: {
          'postBody': Uri(queryParameters: {'id_token': idToken, 'providerId': 'google.com'}).query,
          'requestUri': 'http://localhost',
          'returnIdpCredential': true,
          'returnSecureToken': true,
        },
      );
      final d = r.data!;
      if (d['needConfirmation'] == true || d['idToken'] == null) {
        throw AuthException('Ese correo ya tiene una cuenta con contraseña. Inicia sesión con correo y contraseña.');
      }
      final s = CloudSession(
        provider: SyncProvider.firebase,
        userId: d['localId'] as String,
        email: (d['email'] as String?) ?? '',
        token: d['idToken'] as String,
        refreshToken: d['refreshToken'] as String,
        expiresAt: DateTime.now().add(Duration(seconds: int.parse('${d['expiresIn']}'))),
      );
      await _save(s);
      return s;
    } on DioException catch (e) {
      throw AuthException(_firebaseMessage(e));
    }
  }

  String _firebaseMessage(DioException e) {
    final data = e.response?.data;
    if (data is Map && data['error'] is Map) return firebaseErrorEs('${data['error']['message']}');
    return 'No se pudo conectar con Firebase. Revisa tu conexión.';
  }

  Future<void> sendPasswordReset(String email) async {
    final cfg = _settings();
    if (cfg.syncProvider == SyncProvider.firebase) {
      try {
        await _dio.post('https://identitytoolkit.googleapis.com/v1/accounts:sendOobCode',
            queryParameters: {'key': cfg.firebaseApiKey.trim()},
            data: {'requestType': 'PASSWORD_RESET', 'email': email.trim()});
      } on DioException catch (e) {
        throw AuthException(_firebaseMessage(e));
      }
    } else {
      throw AuthException('Para el servidor propio, solicita el restablecimiento al administrador.');
    }
  }

  Future<CloudSession> _fastapiAuth(String email, String password, {required bool register, String? name}) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        _api(register ? '/auth/register' : '/auth/login'),
        data: {'email': email.trim(), 'password': password, 'display_name': ?name},
      );
      return _fromFastapi(r.data!);
    } on DioException catch (e) {
      final d = e.response?.data;
      throw AuthException(d is Map && d['detail'] != null ? '${d['detail']}' : 'No se pudo conectar con el servidor.');
    }
  }

  CloudSession _fromFastapi(Map<String, dynamic> d) {
    final user = (d['user'] as Map).cast<String, dynamic>();
    return CloudSession(
      provider: SyncProvider.fastapi,
      userId: user['id'] as String,
      email: user['email'] as String,
      role: (user['role'] as String?) ?? 'student',
      token: d['access_token'] as String,
      refreshToken: d['refresh_token'] as String,
      expiresAt: DateTime.now().add(Duration(seconds: (d['expires_in'] as num).toInt())),
    );
  }

  /// Devuelve una sesión con token vigente, refrescándolo si hace falta.
  Future<CloudSession?> validSession() async {
    final s = await load();
    if (s == null) return null;
    if (!s.expiringSoon) return s;
    try {
      final CloudSession fresh;
      if (s.provider == SyncProvider.firebase) {
        final r = await _dio.post<Map<String, dynamic>>(
          'https://securetoken.googleapis.com/v1/token',
          queryParameters: {'key': _settings().firebaseApiKey.trim()},
          data: {'grant_type': 'refresh_token', 'refresh_token': s.refreshToken},
          options: Options(contentType: Headers.formUrlEncodedContentType),
        );
        final d = r.data!;
        fresh = CloudSession(
          provider: s.provider,
          userId: d['user_id'] as String,
          email: s.email,
          token: d['id_token'] as String,
          refreshToken: d['refresh_token'] as String,
          expiresAt: DateTime.now().add(Duration(seconds: int.parse('${d['expires_in']}'))),
        );
      } else {
        final r = await _dio.post<Map<String, dynamic>>(_api('/auth/refresh'), data: {'refresh_token': s.refreshToken});
        fresh = _fromFastapi(r.data!);
      }
      await _save(fresh);
      return fresh;
    } on DioException catch (e) {
      if (e.response?.statusCode == 400 || e.response?.statusCode == 401) {
        await _save(null); // refresh inválido: se requiere iniciar sesión otra vez
        throw AuthException('La sesión expiró. Inicia sesión nuevamente.');
      }
      rethrow; // error de red: el llamador lo trata como "sin conexión"
    }
  }
}

final authServiceProvider = Provider<AuthService>((ref) {
  return AuthService(ref.watch(secretStoreProvider), () => ref.read(settingsProvider));
});

/// Sesión actual observable por la UI.
class SessionNotifier extends AsyncNotifier<CloudSession?> {
  @override
  Future<CloudSession?> build() => ref.watch(authServiceProvider).load();

  Future<void> signIn(SyncProvider p, String email, String password, {bool register = false, String? name}) async {
    final s = await ref.read(authServiceProvider).signIn(p, email, password, register: register, name: name);
    state = AsyncData(s);
  }

  Future<void> signInWithGoogleIdToken(String idToken) async {
    state = AsyncData(await ref.read(authServiceProvider).signInWithGoogleIdToken(idToken));
  }

  Future<void> signOut() async {
    await ref.read(authServiceProvider).signOut();
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, CloudSession?>(SessionNotifier.new);

// ------------------------------------------------------------------ PIN local

/// Bloqueo local por PIN para proteger datos clínicos en el dispositivo.
class AppLock {
  AppLock(this._secrets);
  final SecretStore _secrets;
  static const _key = 'hada_pin_hash';

  static String hashPin(String pin, String salt) {
    List<int> h = utf8.encode('$salt:$pin');
    for (var i = 0; i < 20000; i++) {
      h = sha256.convert(h).bytes;
    }
    return base64Encode(h);
  }

  Future<bool> isEnabled() async => (await _secrets.read(_key)) != null;

  Future<void> setPin(String pin) async {
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) throw AuthException('El PIN debe tener entre 4 y 8 dígitos.');
    final rnd = Random.secure();
    final salt = base64UrlEncode(List<int>.generate(16, (_) => rnd.nextInt(256)));
    await _secrets.write(_key, '$salt\$${hashPin(pin, salt)}');
  }

  Future<void> clear() => _secrets.write(_key, null);

  Future<bool> verify(String pin) async {
    final v = await _secrets.read(_key);
    if (v == null) return true;
    final i = v.indexOf(r'$');
    final salt = v.substring(0, i);
    final a = hashPin(pin, salt), b = v.substring(i + 1);
    // Comparación en tiempo constante.
    if (a.length != b.length) return false;
    var diff = 0;
    for (var k = 0; k < a.length; k++) {
      diff |= a.codeUnitAt(k) ^ b.codeUnitAt(k);
    }
    return diff == 0;
  }
}

final appLockProvider = Provider<AppLock>((ref) => AppLock(ref.watch(secretStoreProvider)));
