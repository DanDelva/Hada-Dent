import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/export/exporters.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';
import '../endolimpro/protocols.dart';
import '../odontogram/odontogram_screen.dart';

const ageRanges = ['0-5', '6-11', '12-17', '18-29', '30-44', '45-59', '60+'];

/// Código anonimizado no derivado de datos personales.
String newAnonCode([Random? rnd]) {
  final r = rnd ?? Random.secure();
  const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
  return 'PAC-${List.generate(6, (_) => chars[r.nextInt(chars.length)]).join()}';
}

class RecordsScreen extends ConsumerWidget {
  const RecordsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(docsProvider(T.clinicalRecord)).value ?? [];
    final syncClinical = ref.watch(settingsProvider.select((s) => s.syncClinicalRecords));
    return Scaffold(
      appBar: AppBar(title: const Text('Expedientes académicos')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editRecord(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Expediente'),
      ),
      body: PageBody(children: [
        DisclaimerBanner('Registro académico de prácticas supervisadas. No escribas nombres, teléfonos ni datos '
            'identificables: usa el código anonimizado. ${syncClinical ? 'La sincronización de expedientes está ACTIVADA.' : 'Estos datos permanecen solo en este dispositivo.'} '
            'Protege la app con PIN en Ajustes.'),
        const SizedBox(height: 8),
        if (records.isEmpty)
          EmptyState(
            icon: Icons.folder_shared_outlined,
            title: 'Sin expedientes',
            message: 'Crea un expediente anonimizado con consentimiento para registrar sesiones, odontogramas y radiografías.',
            action: FilledButton.icon(onPressed: () => editRecord(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Crear')),
          ),
        for (final r in records)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                onTap: () => context.push('/clinic/records/${r.id}'),
                leading: const CircleAvatar(child: Icon(Icons.badge_outlined)),
                title: Text('${r.data['anonCode']}', style: const TextStyle(fontWeight: FontWeight.w700, fontFamily: 'monospace')),
                subtitle: Text('${r.data['reason'] ?? ''}\n${r.data['ageRange'] ?? ''} años · ${fmtDate(r.createdAt)}'),
                isThreeLine: true,
                trailing: r.data['consent'] == true
                    ? const Tooltip(message: 'Consentimiento registrado', child: Icon(Icons.verified_user_rounded, color: HadaColors.green))
                    : const Tooltip(message: 'Sin consentimiento', child: Icon(Icons.gpp_maybe_rounded, color: HadaColors.amber)),
              ),
            ),
          ),
      ]),
    );
  }
}

Future<void> editRecord(BuildContext context, WidgetRef ref, {Doc? existing}) async {
  final code = existing?.data['anonCode'] as String? ?? newAnonCode();
  final reason = TextEditingController(text: '${existing?.data['reason'] ?? ''}');
  final medical = TextEditingController(text: '${existing?.data['medicalNotes'] ?? ''}');
  final supervisor = TextEditingController(text: '${existing?.data['supervisor'] ?? ''}');
  var age = existing?.data['ageRange'] as String? ?? '18-29';
  var consent = existing?.data['consent'] == true;
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: existing == null ? 'Nuevo expediente' : 'Editar expediente', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Form(
        key: key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          InputDecorator(decoration: const InputDecoration(labelText: 'Código anonimizado'), child: Text(code, style: const TextStyle(fontFamily: 'monospace'))),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: age,
            decoration: const InputDecoration(labelText: 'Rango de edad'),
            items: [for (final a in ageRanges) DropdownMenuItem(value: a, child: Text('$a años'))],
            onChanged: (v) => age = v ?? age,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: reason,
            decoration: const InputDecoration(labelText: 'Motivo de consulta'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null,
          ),
          const SizedBox(height: 12),
          TextField(controller: medical, maxLines: 2, decoration: const InputDecoration(labelText: 'Antecedentes relevantes (alergias, condiciones)')),
          const SizedBox(height: 12),
          TextField(controller: supervisor, decoration: const InputDecoration(labelText: 'Docente supervisor')),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: consent,
            onChanged: (v) => set(() => consent = v),
            title: const Text('Consentimiento informado firmado según protocolo institucional'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  if (!await confirm(c, '¿Eliminar expediente?', message: 'Se eliminarán también sus sesiones.')) return;
                  final store = ref.read(storeProvider);
                  for (final s in await store.all(T.recordSession)) {
                    if (s.data['recordId'] == existing.id) await store.delete(s.id);
                  }
                  await store.delete(existing.id);
                  if (c.mounted) Navigator.pop(c);
                  if (context.mounted) context.pop();
                },
                child: const Text('Eliminar'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                if (!key.currentState!.validate()) return;
                await ref.read(storeProvider).put(T.clinicalRecord, {
                  ...?existing?.data,
                  'anonCode': code,
                  'ageRange': age,
                  'reason': reason.text.trim(),
                  'medicalNotes': medical.text.trim(),
                  'supervisor': supervisor.text.trim(),
                  'consent': consent,
                  'consentAt': consent ? (existing?.data['consentAt'] ?? DateTime.now().toUtc().toIso8601String()) : null,
                }, id: existing?.id);
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Guardar'),
            ),
          ]),
        ]),
      );
    });
  });
}

class RecordDetailScreen extends ConsumerWidget {
  const RecordDetailScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rec = ref.watch(docProvider(id)).value;
    if (rec == null) return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.folder_off_outlined, title: 'Expediente no disponible'));
    final sessions = (ref.watch(docsProvider(T.recordSession)).value ?? []).where((s) => s.data['recordId'] == id).toList()
      ..sort((a, b) => '${b.data['date']}'.compareTo('${a.data['date']}'));
    final odontos = (ref.watch(docsProvider(T.odontogram)).value ?? []).where((o) => o.data['recordId'] == id).toList();
    final rx = (ref.watch(docsProvider(T.radiograph)).value ?? []).where((o) => o.data['recordId'] == id).toList();
    final photos = ((rec.data['photos'] as List?) ?? const []).cast<String>();
    return Scaffold(
      appBar: AppBar(
        title: Text('${rec.data['anonCode']}'),
        actions: [
          IconButton(tooltip: 'Editar', icon: const Icon(Icons.edit_rounded), onPressed: () => editRecord(context, ref, existing: rec)),
          IconButton(
            tooltip: 'Exportar PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded),
            onPressed: () async {
              final bytes = await toPdf([
                ExportTable(
                  title: 'Expediente académico ${rec.data['anonCode']}',
                  subtitle: 'Edad ${rec.data['ageRange']} · Motivo: ${rec.data['reason']} · Supervisor: ${rec.data['supervisor']}',
                  headers: ['Fecha', 'Procedimiento', 'Tipo', 'Hallazgos / evolución', 'Supervisor'],
                  rows: [
                    for (final s in sessions)
                      [
                        parseDate(s.data['date']) == null ? '' : fmtDate(parseDate(s.data['date'])!),
                        s.data['procedure'],
                        procedureModes[s.data['mode']] ?? '',
                        s.data['findings'],
                        s.data['supervisor'],
                      ]
                  ],
                ),
              ], docTitle: 'Expediente ${rec.data['anonCode']}');
              if (context.mounted) await saveOrShare(context, bytes, 'expediente_${rec.data['anonCode']}.pdf');
            },
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editSession(context, ref, id),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Sesión'),
      ),
      body: PageBody(children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Motivo: ${rec.data['reason']}', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Edad: ${rec.data['ageRange']} años'),
              if ('${rec.data['medicalNotes'] ?? ''}'.isNotEmpty) Text('Antecedentes: ${rec.data['medicalNotes']}'),
              if ('${rec.data['supervisor'] ?? ''}'.isNotEmpty) Text('Supervisor: ${rec.data['supervisor']}'),
              const SizedBox(height: 6),
              Pill(rec.data['consent'] == true ? 'Consentimiento registrado' : 'Sin consentimiento registrado',
                  color: rec.data['consent'] == true ? HadaColors.green : HadaColors.amber),
            ]),
          ),
        ),
        SectionTitle('Odontogramas', trailing: TextButton.icon(
          onPressed: () => createOdontogram(context, ref, recordId: id, label: '${rec.data['anonCode']}'),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Nuevo'),
        )),
        if (odontos.isEmpty) const Text('Sin odontogramas vinculados.'),
        for (final o in odontos)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.grid_view_rounded),
            title: Text('${o.data['label']}'),
            subtitle: Text('Actualizado ${fmtDateTime(o.updatedAt)}'),
            onTap: () => context.push('/clinic/odontogram/${o.id}'),
          ),
        SectionTitle('Radiografías', trailing: TextButton.icon(
          onPressed: () => context.push('/clinic/radiology'),
          icon: const Icon(Icons.open_in_new_rounded),
          label: const Text('Biblioteca'),
        )),
        if (rx.isEmpty) const Text('Vincula radiografías desde la biblioteca de radiología.'),
        for (final r in rx)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: ClipRRect(borderRadius: BorderRadius.circular(6), child: BlobImage(r.data['blob'] as String?, width: 44, height: 44)),
            title: Text('${r.data['title']}'),
            onTap: () => context.push('/clinic/radiology/${r.id}'),
          ),
        SectionTitle('Fotografías autorizadas', trailing: TextButton.icon(
          onPressed: rec.data['consent'] != true
              ? null
              : () async {
                  final blob = await pickImageBlob(context, ref);
                  if (blob == null) return;
                  await ref.read(storeProvider).put(T.clinicalRecord, {...rec.data, 'photos': [...photos, blob]}, id: id);
                },
          icon: const Icon(Icons.add_a_photo_rounded),
          label: const Text('Agregar'),
        )),
        if (rec.data['consent'] != true) const Text('Registra el consentimiento para poder agregar fotografías.'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final p in photos)
            GestureDetector(
              onLongPress: () async {
                if (!await confirm(context, '¿Eliminar fotografía?')) return;
                await ref.read(storeProvider).put(T.clinicalRecord, {...rec.data, 'photos': photos.where((x) => x != p).toList()}, id: id);
                await ref.read(blobStoreProvider).delete(p);
              },
              child: ClipRRect(borderRadius: BorderRadius.circular(8), child: BlobImage(p, width: 96, height: 96)),
            ),
        ]),
        SectionTitle('Sesiones y evolución (${sessions.length})'),
        if (sessions.isEmpty) const Text('Registra cada sesión clínica supervisada.'),
        for (final s in sessions)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                onTap: () => editSession(context, ref, id, existing: s),
                title: Text('${s.data['procedure']}'),
                subtitle: Text([
                  if (parseDate(s.data['date']) != null) fmtDate(parseDate(s.data['date'])!),
                  procedureModes[s.data['mode']] ?? '',
                  if ('${s.data['findings'] ?? ''}'.isNotEmpty) '${s.data['findings']}',
                  if ('${s.data['materials'] ?? ''}'.isNotEmpty) 'Materiales: ${s.data['materials']}',
                ].join('\n')),
                isThreeLine: true,
                trailing: s.data['validated'] == true ? const Icon(Icons.verified_rounded, color: HadaColors.green) : null,
              ),
            ),
          ),
      ]),
    );
  }
}

Future<void> editSession(BuildContext context, WidgetRef ref, String recordId, {Doc? existing}) async {
  final proc = TextEditingController(text: '${existing?.data['procedure'] ?? ''}');
  final findings = TextEditingController(text: '${existing?.data['findings'] ?? ''}');
  final materials = TextEditingController(text: '${existing?.data['materials'] ?? ''}');
  final supervisor = TextEditingController(text: '${existing?.data['supervisor'] ?? ''}');
  var date = parseDate(existing?.data['date']) ?? DateTime.now();
  var mode = existing?.data['mode'] as String? ?? 'clinical_supervised';
  var validated = existing?.data['validated'] == true;
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: existing == null ? 'Nueva sesión' : 'Editar sesión', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Form(
        key: key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DateField(label: 'Fecha', value: date, onChanged: (d) => set(() => date = d ?? date)),
          const SizedBox(height: 12),
          TextFormField(controller: proc, decoration: const InputDecoration(labelText: 'Procedimiento'), validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [for (final m in procedureModes.entries) ButtonSegment(value: m.key, label: Text(m.value))],
            selected: {mode},
            onSelectionChanged: (s) => set(() => mode = s.first),
          ),
          const SizedBox(height: 12),
          TextField(controller: findings, maxLines: 3, decoration: const InputDecoration(labelText: 'Hallazgos, notas y evolución')),
          const SizedBox(height: 12),
          TextField(controller: materials, decoration: const InputDecoration(labelText: 'Materiales utilizados')),
          const SizedBox(height: 12),
          TextField(controller: supervisor, decoration: const InputDecoration(labelText: 'Docente supervisor')),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: validated,
            onChanged: (v) => set(() => validated = v),
            title: const Text('Validada por el docente'),
          ),
          const SizedBox(height: 12),
          Row(children: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  await ref.read(storeProvider).delete(existing.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Eliminar'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                if (!key.currentState!.validate()) return;
                await ref.read(storeProvider).put(T.recordSession, {
                  'recordId': recordId,
                  'date': date.toUtc().toIso8601String(),
                  'procedure': proc.text.trim(),
                  'mode': mode,
                  'findings': findings.text.trim(),
                  'materials': materials.text.trim(),
                  'supervisor': supervisor.text.trim(),
                  'validated': validated,
                }, id: existing?.id);
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Guardar'),
            ),
          ]),
        ]),
      );
    });
  });
}
