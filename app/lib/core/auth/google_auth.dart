import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_sign_in/google_sign_in.dart';

import 'session.dart';

/// "Continuar con Google" sin SDK de Firebase: el plugin oficial de Flutter
/// (`google_sign_in`, BSD-3) entrega un ID token de Google y [AuthService] lo
/// intercambia por una sesión de Firebase con la API REST `signInWithIdp`.
///
/// - Android: Credential Manager. Requiere registrar en Firebase el SHA-1 de la
///   clave con la que se firma el APK.
/// - Web (y iPhone como PWA): botón oficial de Google Identity Services, que
///   exige que el dominio esté en los "orígenes de JavaScript autorizados".
class GoogleAuth {
  GoogleAuth({GoogleSignIn? signIn}) : _gs = signIn ?? GoogleSignIn.instance;

  final GoogleSignIn _gs;
  String? _initFor;
  Future<void>? _initializing;

  /// Plataformas donde está implementado y documentado en esta app.
  static bool get platformSupported => kIsWeb || defaultTargetPlatform == TargetPlatform.android;

  bool get isInitialized => _initFor != null;

  /// En web no se puede abrir el flujo desde un botón propio: hay que mostrar el
  /// botón oficial ([googleSignInButton]) y escuchar [idTokens].
  bool get usesOfficialButton => kIsWeb;

  /// Inicializa el plugin una sola vez con el Client ID web del proyecto.
  Future<void> ensureInitialized(String webClientId) {
    final id = webClientId.trim();
    if (_initFor != null) {
      if (_initFor != id) {
        throw AuthException('Cambiaste el Client ID de Google: cierra y vuelve a abrir la app para usarlo.');
      }
      return Future.value();
    }
    return _initializing ??= () async {
      try {
        // En web el ID va como clientId; en Android, como serverClientId (el
        // token resultante va dirigido al cliente web, que Firebase acepta).
        await _gs
            .initialize(clientId: kIsWeb ? id : null, serverClientId: kIsWeb ? null : id)
            .timeout(const Duration(seconds: 20));
        _initFor = id;
      } on TimeoutException {
        _initializing = null;
        throw AuthException('No hay conexión con Google. Revisa tu internet e intenta de nuevo.');
      } catch (e) {
        _initializing = null;
        throw AuthException('No se pudo preparar el inicio con Google: ${describeGoogleError(e)}');
      }
    }();
  }

  /// Android: abre el selector de cuentas y devuelve el ID token.
  Future<String> authenticate() async {
    try {
      final account = await _gs.authenticate();
      final token = account.authentication.idToken;
      if (token == null || token.isEmpty) throw AuthException('Google no devolvió un ID token. Revisa el Client ID web.');
      return token;
    } on GoogleSignInException catch (e) {
      throw AuthException(describeGoogleError(e));
    }
  }

  /// ID tokens de los inicios de sesión hechos con el botón oficial (web).
  Stream<String> get idTokens => _gs.authenticationEvents
      .where((e) => e is GoogleSignInAuthenticationEventSignIn)
      .map((e) => (e as GoogleSignInAuthenticationEventSignIn).user.authentication.idToken ?? '')
      .where((t) => t.isNotEmpty);

  /// Permiso de solo lectura de Google Drive (la app nunca modifica ni borra nada).
  static const driveScopes = ['https://www.googleapis.com/auth/drive.readonly'];
  String? _driveToken;

  /// Token de acceso a Drive (solo en memoria; nunca se guarda en disco).
  ///
  /// Con [interactive] en `false` solo se obtiene si Google ya lo concedió antes
  /// sin mostrar nada; si no, lanza [DriveNotLinked]. [refresh] descarta el
  /// token actual (p. ej. tras un 401).
  Future<String> driveToken(String webClientId, {required bool interactive, bool refresh = false}) async {
    if (refresh && _driveToken != null) {
      final old = _driveToken!;
      _driveToken = null;
      try {
        await _gs.authorizationClient.clearAuthorizationToken(accessToken: old);
      } catch (_) {}
    }
    if (_driveToken != null) return _driveToken!;
    await ensureInitialized(webClientId);
    try {
      final c = _gs.authorizationClient;
      var a = await c.authorizationForScopes(driveScopes);
      if (a == null) {
        if (!interactive) throw DriveNotLinked();
        a = await c.authorizeScopes(driveScopes);
      }
      return _driveToken = a.accessToken;
    } on GoogleSignInException catch (e) {
      throw AuthException(describeGoogleError(e));
    }
  }

  /// Revoca el permiso de Drive concedido a la app.
  Future<void> unlinkDrive() async {
    final t = _driveToken;
    _driveToken = null;
    if (_initFor == null) return;
    try {
      if (t != null) await _gs.authorizationClient.clearAuthorizationToken(accessToken: t);
      await _gs.disconnect();
    } catch (_) {}
  }

  /// Cierra también la sesión de Google para que la próxima vez se pueda elegir cuenta.
  Future<void> signOut() async {
    if (_initFor == null) return;
    try {
      await _gs.signOut();
    } catch (_) {}
  }
}

/// Drive aún no está vinculado (o el permiso expiró y hay que pedirlo otra vez).
class DriveNotLinked extends AuthException {
  DriveNotLinked() : super('Conecta tu Google Drive para continuar.');
}

/// Mensaje en español para errores del plugin de Google.
String describeGoogleError(Object e) {
  if (e is AuthException) return e.message;
  if (e is GoogleSignInException) {
    return switch (e.code) {
      GoogleSignInExceptionCode.canceled =>
        'Inicio con Google cancelado. Si elegiste una cuenta y aun así se canceló, revisa que el SHA-1 del APK esté registrado en Firebase.',
      GoogleSignInExceptionCode.clientConfigurationError =>
        'Configuración de Google incompleta: revisa el Client ID web y el SHA-1 del APK en Firebase.',
      GoogleSignInExceptionCode.providerConfigurationError =>
        'Google Play Services no está disponible o está desactualizado en este dispositivo.',
      GoogleSignInExceptionCode.uiUnavailable => 'No se pudo mostrar el selector de cuentas de Google.',
      GoogleSignInExceptionCode.interrupted => 'El inicio con Google se interrumpió. Intenta de nuevo.',
      _ => 'Error de Google: ${e.description ?? e.code.name}',
    };
  }
  return '$e';
}

final googleAuthProvider = Provider<GoogleAuth>((ref) => GoogleAuth());
