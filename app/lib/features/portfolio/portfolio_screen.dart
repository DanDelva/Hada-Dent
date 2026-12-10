import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/export/export_button.dart';
import '../../core/export/exporters.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';
import '../endolimpro/protocols.dart';

const entryKinds = {'practice': 'Práctica', 'competency': 'Competencia', 'certificate': 'Certificado', 'evaluation': 'Evaluación'};

Color modeColor(String? m) => switch (m) {
      'simulated' => HadaColors.violet,
      'preclinical' => HadaColors.amber,
      'clinical_supervised' => HadaColors.green,
      _ => HadaColors.blue,
    };

class PortfolioScreen extends ConsumerStatefulWidget {
  const PortfolioScreen({super.key});
  @override
  ConsumerState<PortfolioScreen> createState() => _PortfolioScreenState();
}

class _PortfolioScreenState extends ConsumerState<PortfolioScreen> {
  String? _mode;

  @override
  Widget build(BuildContext context) {
    final entries = ref.watch(docsProvider(T.portfolio)).value ?? [];
    final goals = ref.watch(docsProvider(T.goal)).value ?? [];
    final filtered = entries.where((e) => _mode == null || e.data['mode'] == _mode).toList();
    final counts = {for (final m in procedureModes.keys) m: entries.where((e) => e.data['mode'] == m).length};
    return Scaffold(
      appBar: AppBar(
        title: const Text('Portafolio profesional'),
        actions: [
          ExportButton(
            fileBase: 'portafolio',
            tables: () => [
              ExportTable(
                title: 'Portafolio profesional',
                subtitle: '${ref.read(settingsProvider).userName} · ${ref.read(settingsProvider).university}',
                headers: ['Fecha', 'Título', 'Tipo de práctica', 'Competencia', 'Evaluación', 'Notas'],
                rows: [
                  for (final e in entries)
                    [
                      parseDate(e.data['date']) == null ? '' : fmtDate(parseDate(e.data['date'])!),
                      e.data['title'],
                      procedureModes[e.data['mode']] ?? entryKinds[e.data['kind']] ?? '',
                      e.data['competency'],
                      e.data['evaluation'],
                      e.data['notes'],
                    ]
                ],
              ),
              ExportTable(
                title: 'Objetivos',
                headers: ['Objetivo', 'Progreso', 'Meta', 'Fecha límite'],
                rows: [
                  for (final g in goals)
                    [g.data['title'], g.data['progress'], g.data['target'], parseDate(g.data['due']) == null ? '' : fmtDate(parseDate(g.data['due'])!)]
                ],
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => editEntry(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Evidencia')),
      body: PageBody(children: [
        ResponsiveGrid(minItemWidth: 170, children: [
          for (final m in procedureModes.entries)
            StatCard(label: m.value, value: '${counts[m.key]}', icon: Icons.verified_rounded, color: modeColor(m.key), onTap: () => setState(() => _mode = _mode == m.key ? null : m.key)),
        ]),
        const SizedBox(height: 8),
        const DisclaimerBanner('Cada registro distingue claramente si fue simulado, preclínico o clínico supervisado.'),
        SectionTitle('Objetivos', trailing: TextButton.icon(onPressed: () => editGoal(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Objetivo'))),
        if (goals.isEmpty) const Text('Define objetivos medibles (p. ej. "10 procedimientos guiados de endodoncia este semestre").'),
        for (final g in goals)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () => editGoal(context, ref, existing: g),
              title: Text('${g.data['title']}'),
              subtitle: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: LinearProgressIndicator(
                  value: (toDouble(g.data['progress']) / toDouble(g.data['target']).clamp(1, 1e9)).clamp(0, 1),
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(6),
                ),
              ),
              trailing: Text('${toInt(g.data['progress'])}/${toInt(g.data['target'])}'),
            ),
          ),
        SectionTitle(_mode == null ? 'Evidencias (${filtered.length})' : '${procedureModes[_mode]} (${filtered.length})',
            trailing: _mode == null ? null : TextButton(onPressed: () => setState(() => _mode = null), child: const Text('Ver todo'))),
        if (filtered.isEmpty)
          const EmptyState(icon: Icons.workspace_premium_outlined, title: 'Sin evidencias', message: 'Los procedimientos guiados completados se agregan automáticamente.'),
        for (final e in filtered)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              onTap: () => editEntry(context, ref, existing: e),
              leading: e.data['evidence'] != null
                  ? ClipRRect(borderRadius: BorderRadius.circular(8), child: BlobImage(e.data['evidence'] as String?, width: 44, height: 44))
                  : CircleAvatar(backgroundColor: modeColor(e.data['mode'] as String?).withValues(alpha: 0.15), child: Icon(Icons.workspace_premium_rounded, color: modeColor(e.data['mode'] as String?))),
              title: Text('${e.data['title']}'),
              subtitle: Text([
                if (parseDate(e.data['date']) != null) fmtDate(parseDate(e.data['date'])!),
                '${e.data['competency'] ?? ''}',
                if ('${e.data['evaluation'] ?? ''}'.isNotEmpty) 'Evaluación: ${e.data['evaluation']}',
              ].where((x) => x.isNotEmpty).join(' · ')),
              trailing: Pill(procedureModes[e.data['mode']] ?? entryKinds[e.data['kind']] ?? 'Registro', color: modeColor(e.data['mode'] as String?)),
            ),
          ),
      ]),
    );
  }
}

Future<void> editEntry(BuildContext context, WidgetRef ref, {Doc? existing}) async {
  final title = TextEditingController(text: '${existing?.data['title'] ?? ''}');
  final comp = TextEditingController(text: '${existing?.data['competency'] ?? ''}');
  final eval = TextEditingController(text: '${existing?.data['evaluation'] ?? ''}');
  final notes = TextEditingController(text: '${existing?.data['notes'] ?? ''}');
  var mode = existing?.data['mode'] as String? ?? 'preclinical';
  var kind = existing?.data['kind'] as String? ?? 'practice';
  var date = parseDate(existing?.data['date']) ?? DateTime.now();
  var evidence = existing?.data['evidence'] as String?;
  await showFormSheet(context, title: existing == null ? 'Nueva evidencia' : 'Evidencia', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Wrap(spacing: 6, children: [
          for (final k in entryKinds.entries) ChoiceChip(label: Text(k.value), selected: kind == k.key, onSelected: (_) => set(() => kind = k.key)),
        ]),
        const SizedBox(height: 12),
        TextField(controller: title, decoration: const InputDecoration(labelText: 'Título')),
        const SizedBox(height: 12),
        if (kind == 'practice' || kind == 'evaluation') ...[
          SegmentedButton<String>(
            segments: [for (final m in procedureModes.entries) ButtonSegment(value: m.key, label: Text(m.value))],
            selected: {mode},
            onSelectionChanged: (s) => set(() => mode = s.first),
          ),
          const SizedBox(height: 12),
        ],
        TextField(controller: comp, decoration: const InputDecoration(labelText: 'Competencia / área')),
        const SizedBox(height: 12),
        DateField(label: 'Fecha', value: date, onChanged: (d) => set(() => date = d ?? date)),
        const SizedBox(height: 12),
        TextField(controller: eval, decoration: const InputDecoration(labelText: 'Evaluación / calificación del docente')),
        const SizedBox(height: 12),
        TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Notas')),
        const SizedBox(height: 12),
        Row(children: [
          ClipRRect(borderRadius: BorderRadius.circular(8), child: BlobImage(evidence, width: 64, height: 64)),
          const SizedBox(width: 12),
          OutlinedButton.icon(
            onPressed: () async {
              final b = await pickImageBlob(c, ref);
              if (b != null) set(() => evidence = b);
            },
            icon: const Icon(Icons.attach_file_rounded),
            label: const Text('Evidencia (foto/escaneo)'),
          ),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          if (existing != null)
            TextButton(
                onPressed: () async {
                  await ref.read(storeProvider).delete(existing.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Eliminar')),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              if (title.text.trim().isEmpty) return toast(c, 'Escribe un título');
              await ref.read(storeProvider).put(T.portfolio, {
                ...?existing?.data,
                'kind': kind,
                'title': title.text.trim(),
                'mode': (kind == 'practice' || kind == 'evaluation') ? mode : null,
                'competency': comp.text.trim(),
                'date': date.toUtc().toIso8601String(),
                'evaluation': eval.text.trim(),
                'notes': notes.text.trim(),
                'evidence': evidence,
              }, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]);
    });
  });
}

Future<void> editGoal(BuildContext context, WidgetRef ref, {Doc? existing}) async {
  final title = TextEditingController(text: '${existing?.data['title'] ?? ''}');
  final target = TextEditingController(text: '${existing?.data['target'] ?? 10}');
  final progress = TextEditingController(text: '${existing?.data['progress'] ?? 0}');
  var due = parseDate(existing?.data['due']);
  await showFormSheet(context, title: 'Objetivo', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: title, decoration: const InputDecoration(labelText: 'Objetivo')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: progress, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Progreso'))),
          const SizedBox(width: 12),
          Expanded(child: TextField(controller: target, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Meta'))),
        ]),
        const SizedBox(height: 12),
        DateField(label: 'Fecha límite', value: due, onChanged: (d) => set(() => due = d)),
        const SizedBox(height: 16),
        Row(children: [
          if (existing != null)
            TextButton(
                onPressed: () async {
                  await ref.read(storeProvider).delete(existing.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Eliminar')),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              if (title.text.trim().isEmpty) return toast(c, 'Escribe el objetivo');
              await ref.read(storeProvider).put(T.goal, {
                'title': title.text.trim(),
                'target': toInt(target.text).clamp(1, 1 << 30),
                'progress': toInt(progress.text),
                'due': due?.toUtc().toIso8601String(),
              }, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]);
    });
  });
}
