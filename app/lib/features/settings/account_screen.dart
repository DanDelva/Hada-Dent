import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/auth/google_auth.dart';
import '../../core/auth/google_button_stub.dart' if (dart.library.js_interop) '../../core/auth/google_button_web.dart';
import '../../core/auth/session.dart';
import '../../core/settings.dart';
import '../../core/sync/sync_service.dart';
import '../../core/widgets/common.dart';
import '../hubs/hubs.dart' show syncPhaseLabel;

/// Cuenta en la nube (opcional) y estado de sincronización.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});
  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _email = TextEditingController();
  final _pass = TextEditingController();
  final _apiKey = TextEditingController();
  final _project = TextEditingController();
  final _clientId = TextEditingController();
  StreamSubscription<String>? _webGoogle;
  Future<void>? _googleInit;
  String? _googleInitFor;
  bool _register = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _apiKey.text = s.firebaseApiKey;
    _project.text = s.firebaseProjectId;
    _clientId.text = s.googleClientId;
    if (ref.read(googleAuthProvider).usesOfficialButton) {
      // Web: el botón oficial de Google avisa por este flujo de eventos.
      _webGoogle = ref.read(googleAuthProvider).idTokens.listen(
            (t) => _run(() => ref.read(sessionProvider.notifier).signInWithGoogleIdToken(t), before: _saveFirebaseConfig),
            onError: (Object e) => mounted ? setState(() => _error = describeGoogleError(e)) : null,
          );
    }
  }

  @override
  void dispose() {
    _webGoogle?.cancel();
    for (final c in [_email, _pass, _apiKey, _project, _clientId]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _saveFirebaseConfig() => ref.read(settingsProvider.notifier).update((x) => x.copyWith(
        firebaseApiKey: _apiKey.text.trim(),
        firebaseProjectId: _project.text.trim(),
        googleClientId: _clientId.text.trim(),
      ));

  /// Ejecuta un inicio de sesión mostrando progreso y errores en español.
  Future<void> _run(Future<void> Function() signIn, {Future<void> Function()? before}) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await before?.call();
      await signIn();
      _pass.clear();
      ref.read(syncProvider.notifier).syncNow();
      if (mounted) toast(context, 'Sesión iniciada. Sincronizando…');
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = 'No se pudo conectar: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _submit(SyncProvider p) => _run(
        () => ref.read(sessionProvider.notifier).signIn(p, _email.text.trim(), _pass.text,
            register: _register, name: ref.read(settingsProvider).userName),
        before: p == SyncProvider.firebase ? _saveFirebaseConfig : null,
      );

  /// Android: selector de cuentas de Google → sesión de Firebase.
  Future<void> _googleNative() => _run(() async {
        final g = ref.read(googleAuthProvider);
        await g.ensureInitialized(_clientId.text);
        final token = await g.authenticate();
        await ref.read(sessionProvider.notifier).signInWithGoogleIdToken(token);
      }, before: _saveFirebaseConfig);

  bool get _clientIdValid => _clientId.text.trim().endsWith('.apps.googleusercontent.com');

  Widget _googleSection(BuildContext context) {
    final g = ref.read(googleAuthProvider);
    final Widget action;
    if (!_clientIdValid) {
      action = const Text('Para "Continuar con Google", escribe arriba el Client ID web de Google y habilita el proveedor '
          'Google en Firebase → Authentication.');
    } else if (g.usesOfficialButton) {
      final id = _clientId.text.trim();
      if (_googleInitFor != id) {
        _googleInitFor = id;
        _googleInit = Future.sync(() => g.ensureInitialized(id));
      }
      action = FutureBuilder<void>(
        future: _googleInit,
        builder: (context, snap) {
          if (snap.hasError) return Text(describeGoogleError(snap.error!), style: const TextStyle(color: HadaColors.red));
          if (snap.connectionState != ConnectionState.done) return const LinearProgressIndicator();
          return Center(child: googleSignInButton(dark: Theme.of(context).brightness == Brightness.dark));
        },
      );
    } else {
      action = SizedBox(
        width: double.infinity,
        child: OutlinedButton.icon(
          onPressed: _busy ? null : _googleNative,
          icon: const _GoogleMark(),
          label: const Text('Continuar con Google'),
        ),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      action,
      const SizedBox(height: 12),
      Row(children: [
        const Expanded(child: Divider()),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Text('o con correo', style: Theme.of(context).textTheme.bodySmall)),
        const Expanded(child: Divider()),
      ]),
      const SizedBox(height: 8),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final session = ref.watch(sessionProvider).value;
    final sync = ref.watch(syncProvider);
    final pending = ref.watch(pendingSyncCountProvider).value ?? 0;
    final p = s.syncProvider;
    final signedIn = session != null && session.provider == p;

    return Scaffold(
      appBar: AppBar(title: const Text('Cuenta y sincronización')),
      body: PageBody(children: [
        const Text('Tus datos siempre se guardan primero en este dispositivo. La sincronización es opcional y sirve para respaldo y para usar varios dispositivos.'),
        const SizedBox(height: 12),
        SegmentedButton<SyncProvider>(
          segments: const [
            ButtonSegment(value: SyncProvider.none, label: Text('Solo local'), icon: Icon(Icons.phone_android_rounded)),
            ButtonSegment(value: SyncProvider.fastapi, label: Text('Servidor'), icon: Icon(Icons.dns_rounded)),
            ButtonSegment(value: SyncProvider.firebase, label: Text('Firebase'), icon: Icon(Icons.local_fire_department_rounded)),
          ],
          selected: {p},
          onSelectionChanged: (v) async {
            await ref.read(settingsProvider.notifier).update((x) => x.copyWith(syncProvider: v.first));
            setState(() => _error = null);
          },
        ),
        const SizedBox(height: 16),
        if (p != SyncProvider.none)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(Icons.circle, size: 10, color: switch (sync.phase) {
                    SyncPhase.idle => HadaColors.green,
                    SyncPhase.syncing => HadaColors.blue,
                    SyncPhase.offline || SyncPhase.signedOut => HadaColors.amber,
                    SyncPhase.error => HadaColors.red,
                    SyncPhase.disabled => const Color(0xFF94A3B8),
                  }),
                  const SizedBox(width: 8),
                  Expanded(child: Text(syncPhaseLabel(sync.phase), style: const TextStyle(fontWeight: FontWeight.w700))),
                  TextButton.icon(
                    onPressed: sync.phase == SyncPhase.syncing ? null : () => ref.read(syncProvider.notifier).syncNow(),
                    icon: const Icon(Icons.sync_rounded),
                    label: const Text('Sincronizar ahora'),
                  ),
                ]),
                Text('Cambios pendientes de subir: $pending'),
                if (sync.lastSyncAt != null) Text('Última sincronización: ${fmtDateTime(sync.lastSyncAt!)} · ↑${sync.pushed} ↓${sync.pulled}'),
                if (sync.message != null) Text(sync.message!, style: Theme.of(context).textTheme.bodySmall),
              ]),
            ),
          ),
        if (p == SyncProvider.none)
          const Card(
            child: ListTile(
              leading: Icon(Icons.lock_rounded),
              title: Text('Modo local'),
              subtitle: Text('Nada sale del dispositivo. Usa Ajustes → Copia de seguridad para respaldar tus datos.'),
            ),
          ),
        if (p == SyncProvider.fastapi && !s.hasBackend)
          const DisclaimerBanner('Configura la URL del servidor HaDa Dent en Ajustes antes de iniciar sesión.'),
        if (p == SyncProvider.firebase) ...[
          const SectionTitle('Proyecto de Firebase'),
          const Text('Usa tu propio proyecto (plan Spark gratuito): habilita Authentication → Email/Password (y Google, si lo usarás) y Firestore, '
              'y publica las reglas incluidas en firebase/firestore.rules. La "Web API key" identifica al proyecto; '
              'la seguridad la dan las reglas de Firestore.'),
          const SizedBox(height: 8),
          TextField(controller: _project, enabled: !signedIn, decoration: const InputDecoration(labelText: 'Project ID')),
          const SizedBox(height: 8),
          TextField(controller: _apiKey, enabled: !signedIn, decoration: const InputDecoration(labelText: 'Web API key')),
          if (GoogleAuth.platformSupported) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _clientId,
              enabled: !signedIn,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Client ID web de Google (opcional)',
                helperText: 'Termina en .apps.googleusercontent.com (Authentication → Google → Configuración del SDK web).',
                helperMaxLines: 3,
              ),
            ),
          ],
        ],
        if (p != SyncProvider.none) ...[
          const SectionTitle('Sesión'),
          if (signedIn)
            Card(
              child: ListTile(
                leading: const Icon(Icons.verified_user_rounded, color: HadaColors.green),
                title: Text(session.email),
                subtitle: Text('Rol: ${session.role} · ${p == SyncProvider.firebase ? 'Firebase' : 'Servidor HaDa Dent'}'),
                trailing: TextButton(
                  onPressed: () async {
                    await ref.read(sessionProvider.notifier).signOut();
                    await ref.read(googleAuthProvider).signOut();
                    ref.invalidate(syncProvider);
                  },
                  child: const Text('Cerrar sesión'),
                ),
              ),
            )
          else ...[
            if (p == SyncProvider.firebase && GoogleAuth.platformSupported) _googleSection(context),
            TextField(controller: _email, keyboardType: TextInputType.emailAddress, autofillHints: const [AutofillHints.email], decoration: const InputDecoration(labelText: 'Correo')),
            const SizedBox(height: 8),
            TextField(controller: _pass, obscureText: true, autofillHints: const [AutofillHints.password], decoration: const InputDecoration(labelText: 'Contraseña')),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: _register,
              onChanged: (v) => setState(() => _register = v ?? false),
              title: const Text('Crear cuenta nueva'),
            ),
            if (_error != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(_error!, style: const TextStyle(color: HadaColors.red))),
            Row(children: [
              if (p == SyncProvider.firebase)
                TextButton(
                  onPressed: _busy
                      ? null
                      : () async {
                          try {
                            await ref.read(settingsProvider.notifier).update((x) => x.copyWith(firebaseApiKey: _apiKey.text.trim(), firebaseProjectId: _project.text.trim()));
                            await ref.read(authServiceProvider).sendPasswordReset(_email.text.trim());
                            if (context.mounted) toast(context, 'Te enviamos un correo para restablecer la contraseña.');
                          } on AuthException catch (e) {
                            setState(() => _error = e.message);
                          }
                        },
                  child: const Text('Olvidé mi contraseña'),
                ),
              const Spacer(),
              FilledButton(
                onPressed: _busy ? null : () => _submit(p),
                child: _busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : Text(_register ? 'Crear cuenta' : 'Iniciar sesión'),
              ),
            ]),
          ],
          const SizedBox(height: 16),
          DisclaimerBanner(s.syncClinicalRecords
              ? 'Los datos clínicos (anónimos) también se sincronizan. Puedes desactivarlo en Ajustes.'
              : 'Los datos clínicos NO se sincronizan: permanecen solo en este dispositivo.'),
        ],
      ]),
    );
  }
}

/// Marca "G" de Google para el botón nativo (Android).
class _GoogleMark extends StatelessWidget {
  const _GoogleMark();
  @override
  Widget build(BuildContext context) => Container(
        width: 22,
        height: 22,
        alignment: Alignment.center,
        decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
        child: const Text('G', style: TextStyle(color: Color(0xFF4285F4), fontWeight: FontWeight.w900, fontSize: 15, height: 1)),
      );
}
