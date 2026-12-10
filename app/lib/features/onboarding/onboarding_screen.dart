import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../app/theme.dart';
import '../../core/auth/session.dart';
import '../../core/settings.dart';
import '../../core/util/notifications.dart';

/// Primer uso: perfil local. No requiere cuenta ni conexión.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _uni = TextEditingController();
  final _sem = TextEditingController();
  String _role = 'student';
  bool _consent = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Form(
              key: _form,
              child: ListView(padding: const EdgeInsets.all(24), children: [
                const SizedBox(height: 24),
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(color: HadaColors.blue, borderRadius: BorderRadius.circular(18)),
                  child: const Icon(Icons.health_and_safety_rounded, color: Colors.white, size: 36),
                ),
                const SizedBox(height: 20),
                Text('Bienvenido a HaDa Dent', style: t.headlineMedium?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                Text('Tu plataforma para organizar, aprender y registrar tu formación en odontología. '
                    'Todo funciona sin conexión; la nube y la IA son opcionales.', style: t.bodyMedium),
                const SizedBox(height: 24),
                TextFormField(
                  controller: _name,
                  decoration: const InputDecoration(labelText: '¿Cómo te llamas?'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe tu nombre' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(controller: _uni, decoration: const InputDecoration(labelText: 'Universidad (opcional)')),
                const SizedBox(height: 12),
                TextFormField(controller: _sem, decoration: const InputDecoration(labelText: 'Semestre (opcional)')),
                const SizedBox(height: 12),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'student', label: Text('Estudiante'), icon: Icon(Icons.school_rounded)),
                    ButtonSegment(value: 'teacher', label: Text('Docente'), icon: Icon(Icons.co_present_rounded)),
                  ],
                  selected: {_role},
                  onSelectionChanged: (s) => setState(() => _role = s.first),
                ),
                const SizedBox(height: 16),
                CheckboxListTile(
                  value: _consent,
                  contentPadding: EdgeInsets.zero,
                  onChanged: (v) => setState(() => _consent = v ?? false),
                  title: const Text('Entiendo que HaDa Dent es una herramienta educativa: no sustituye la supervisión '
                      'clínica, y los datos de pacientes deben registrarse anonimizados y con autorización.'),
                ),
                const SizedBox(height: 16),
                FilledButton(
                  onPressed: !_consent
                      ? null
                      : () async {
                          if (!_form.currentState!.validate()) return;
                          await ref.read(settingsProvider.notifier).update((s) => s.copyWith(
                                onboarded: true,
                                userName: _name.text.trim(),
                                university: _uni.text.trim(),
                                semester: _sem.text.trim(),
                                role: _role,
                              ));
                          await LocalNotifications.instance.requestPermission();
                        },
                  child: const Text('Comenzar'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class LockScreen extends ConsumerStatefulWidget {
  const LockScreen({super.key});
  @override
  ConsumerState<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends ConsumerState<LockScreen> {
  final _pin = TextEditingController();
  String? _error;
  int _fails = 0;
  DateTime? _blockedUntil;

  Future<void> _try() async {
    if (_blockedUntil != null && DateTime.now().isBefore(_blockedUntil!)) {
      setState(() => _error = 'Demasiados intentos. Espera unos segundos.');
      return;
    }
    final ok = await ref.read(appLockProvider).verify(_pin.text);
    if (ok) {
      ref.read(unlockedProvider.notifier).unlock();
    } else {
      _fails++;
      if (_fails >= 5) _blockedUntil = DateTime.now().add(Duration(seconds: 10 * (_fails - 4)));
      setState(() {
        _error = 'PIN incorrecto';
        _pin.clear();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 360),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.lock_rounded, size: 48, color: HadaColors.blue),
              const SizedBox(height: 12),
              Text('HaDa Dent está bloqueada', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              TextField(
                controller: _pin,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: InputDecoration(labelText: 'PIN', errorText: _error),
                onSubmitted: (_) => _try(),
              ),
              const SizedBox(height: 8),
              SizedBox(width: double.infinity, child: FilledButton(onPressed: _try, child: const Text('Desbloquear'))),
            ]),
          ),
        ),
      ),
    );
  }
}
