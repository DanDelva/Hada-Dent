import 'dart:convert';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/router.dart';
import '../../core/ai/ai_service.dart';
import '../../core/auth/session.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/sync/sync_service.dart';
import '../../core/util/files.dart';
import '../../core/util/notifications.dart';
import '../../core/widgets/common.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final n = ref.read(settingsProvider.notifier);
    final ai = ref.watch(aiProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Ajustes')),
      body: PageBody(children: [
        const SectionTitle('Perfil'),
        Card(
          child: Column(children: [
            _TextTile(label: 'Nombre', value: s.userName, onSave: (v) => n.update((x) => x.copyWith(userName: v))),
            _TextTile(label: 'Universidad', value: s.university, onSave: (v) => n.update((x) => x.copyWith(university: v))),
            _TextTile(label: 'Semestre', value: s.semester, onSave: (v) => n.update((x) => x.copyWith(semester: v)), number: true),
            ListTile(
              title: const Text('Rol'),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 8),
                child: SegmentedButton<String>(
                  segments: const [ButtonSegment(value: 'student', label: Text('Estudiante')), ButtonSegment(value: 'teacher', label: Text('Docente'))],
                  selected: {s.role},
                  onSelectionChanged: (v) => n.update((x) => x.copyWith(role: v.first)),
                ),
              ),
            ),
          ]),
        ),
        const SectionTitle('Apariencia'),
        Card(
          child: ListTile(
            title: const Text('Tema'),
            trailing: SegmentedButton<ThemeMode>(
              segments: const [
                ButtonSegment(value: ThemeMode.system, icon: Icon(Icons.brightness_auto_rounded)),
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_rounded)),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_rounded)),
              ],
              selected: {s.themeMode},
              onSelectionChanged: (v) => n.update((x) => x.copyWith(themeMode: v.first)),
            ),
          ),
        ),
        const SectionTitle('Finanzas'),
        Card(
          child: Column(children: [
            _TextTile(label: 'Moneda', value: s.currency, onSave: (v) => n.update((x) => x.copyWith(currency: v.toUpperCase()))),
            _TextTile(
              label: 'Presupuesto mensual',
              value: s.monthlyBudget == 0 ? '' : s.monthlyBudget.toStringAsFixed(2),
              number: true,
              onSave: (v) => n.update((x) => x.copyWith(monthlyBudget: toDouble(v))),
            ),
          ]),
        ),
        const SectionTitle('Inteligencia artificial (opcional)'),
        Card(
          child: Column(children: [
            SwitchListTile(
              title: const Text('Activar Mentor IA'),
              subtitle: Text('Estado: ${aiStatusLabel(ai.status)}. Ningún módulo depende de la IA.'),
              value: s.aiEnabled,
              onChanged: (v) => n.update((x) => x.copyWith(aiEnabled: v)),
            ),
            _TextTile(
              label: 'Servidor HaDa Dent (URL)',
              value: s.backendUrl,
              hint: 'https://api.tu-universidad.edu',
              onSave: (v) async {
                final url = v.trim();
                if (url.isNotEmpty && !RegExp(r'^https?://').hasMatch(url)) {
                  toast(context, 'La URL debe empezar con http:// o https://');
                  return;
                }
                if (url.startsWith('http://') && !RegExp(r'^http://(localhost|127\.0\.0\.1|10\.0\.2\.2|192\.168\.)').hasMatch(url)) {
                  toast(context, 'Aviso: sin HTTPS tus datos viajan sin cifrar. Úsalo solo en red local.');
                }
                await n.update((x) => x.copyWith(backendUrl: url));
              },
            ),
            const ListTile(
              dense: true,
              leading: Icon(Icons.lock_outline_rounded),
              title: Text('Solo IA local y gratuita (Ollama o llama.cpp en tu equipo). Sin APIs de pago ni claves en la app.'),
            ),
          ]),
        ),
        const SectionTitle('Sincronización y privacidad'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.cloud_sync_rounded),
              title: const Text('Cuenta y sincronización'),
              subtitle: Text(switch (s.syncProvider) {
                SyncProvider.none => 'Solo local',
                SyncProvider.fastapi => 'Servidor HaDa Dent',
                SyncProvider.firebase => 'Firebase',
              }),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/profile/account'),
            ),
            SwitchListTile(
              title: const Text('Sincronizar datos clínicos'),
              subtitle: const Text('Expedientes, odontogramas y radiografías. Desactivado por defecto: se quedan solo en este dispositivo.'),
              value: s.syncClinicalRecords,
              onChanged: (v) async {
                if (v) {
                  final ok = await confirm(context, '¿Sincronizar datos clínicos?',
                      message: 'Solo hazlo si tu institución lo autoriza, con consentimiento informado y usando un servidor seguro. '
                          'Los registros usan identificadores anónimos; las imágenes no se sincronizan.',
                      ok: 'Activar');
                  if (!ok) return;
                }
                await n.update((x) => x.copyWith(syncClinicalRecords: v));
                if (v) {
                  final store = ref.read(storeProvider);
                  for (final t in T.clinical) {
                    await store.enqueueAllOfType(t);
                  }
                  ref.read(syncProvider.notifier).syncNow();
                }
              },
            ),
            const _PinTile(),
          ]),
        ),
        const SectionTitle('Notificaciones'),
        Card(
          child: SwitchListTile(
            title: const Text('Recordatorios'),
            subtitle: const Text('Pendientes, préstamos y pausas posturales'),
            value: s.notificationsEnabled,
            onChanged: (v) async {
              if (v) await LocalNotifications.instance.requestPermission();
              await n.update((x) => x.copyWith(notificationsEnabled: v));
            },
          ),
        ),
        const SectionTitle('Copia de seguridad'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.download_rounded),
              title: const Text('Exportar copia de seguridad'),
              subtitle: const Text('Archivo JSON con todos tus registros (sin imágenes). Guárdalo en un lugar seguro.'),
              onTap: () async {
                final data = await ref.read(storeProvider).exportAll();
                if (!context.mounted) return;
                final now = DateTime.now();
                await saveOrShare(context, Uint8List.fromList(utf8.encode(jsonEncode(data))), 'hada-dent-respaldo-${now.year}${two(now.month)}${two(now.day)}.json');
              },
            ),
            ListTile(
              leading: const Icon(Icons.upload_rounded),
              title: const Text('Restaurar copia de seguridad'),
              subtitle: const Text('No sobrescribe datos más recientes.'),
              onTap: () async {
                final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: ['json']);
                if (f == null) return;
                try {
                  final json = jsonDecode(utf8.decode(await f.xFile.readAsBytes())) as Map<String, dynamic>;
                  final n = await ref.read(storeProvider).importAll(json);
                  if (context.mounted) toast(context, 'Restaurados $n registros.');
                } catch (e) {
                  if (context.mounted) toast(context, 'No se pudo restaurar: $e');
                }
              },
            ),
          ]),
        ),
        const SectionTitle('Acerca de'),
        const Card(
          child: ListTile(
            title: Text('HaDa Dent 1.0.0'),
            subtitle: Text('Herramienta educativa para estudiantes de odontología. Los contenidos clínicos están en revisión docente y no sustituyen la supervisión clínica.'),
          ),
        ),
      ]),
    );
  }
}

class _TextTile extends StatelessWidget {
  const _TextTile({required this.label, required this.value, required this.onSave, this.hint, this.number = false});
  final String label;
  final String value;
  final String? hint;
  final bool number;
  final Future<void> Function(String) onSave;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(label),
      subtitle: Text(value.isEmpty ? (hint ?? 'Sin definir') : value, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: const Icon(Icons.edit_rounded, size: 18),
      onTap: () async {
        final c = TextEditingController(text: value);
        final r = await showDialog<String>(
          context: context,
          builder: (d) => AlertDialog(
            title: Text(label),
            content: TextField(
              controller: c,
              autofocus: true,
              keyboardType: number ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.text,
              decoration: InputDecoration(hintText: hint),
              onSubmitted: (v) => Navigator.pop(d, v),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
              FilledButton(onPressed: () => Navigator.pop(d, c.text), child: const Text('Guardar')),
            ],
          ),
        );
        if (r != null) await onSave(r.trim());
      },
    );
  }
}

class _PinTile extends ConsumerStatefulWidget {
  const _PinTile();
  @override
  ConsumerState<_PinTile> createState() => _PinTileState();
}

class _PinTileState extends ConsumerState<_PinTile> {
  bool? _enabled;

  @override
  void initState() {
    super.initState();
    ref.read(appLockProvider).isEnabled().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      title: const Text('Bloqueo con PIN'),
      subtitle: const Text('Protege los datos clínicos de este dispositivo'),
      value: _enabled ?? false,
      onChanged: _enabled == null
          ? null
          : (v) async {
              final lock = ref.read(appLockProvider);
              if (!v) {
                await lock.clear();
                setState(() => _enabled = false);
                return;
              }
              final pin = await _askPin(context);
              if (pin == null) return;
              try {
                await lock.setPin(pin);
                ref.read(unlockedProvider.notifier).unlock();
                setState(() => _enabled = true);
                if (context.mounted) toast(context, 'PIN activado. Se pedirá al abrir la app.');
              } on AuthException catch (e) {
                if (context.mounted) toast(context, e.message);
              }
            },
    );
  }

  Future<String?> _askPin(BuildContext context) async {
    final a = TextEditingController(), b = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Nuevo PIN'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: a, obscureText: true, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: 'PIN (4–8 dígitos)')),
          TextField(controller: b, obscureText: true, keyboardType: TextInputType.number, maxLength: 8, decoration: const InputDecoration(labelText: 'Confirmar PIN')),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (a.text != b.text) return toast(d, 'Los PIN no coinciden');
              Navigator.pop(d, a.text);
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}
