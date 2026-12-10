import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/content/teeth.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import 'protocols.dart';

class EndoScreen extends ConsumerStatefulWidget {
  const EndoScreen({super.key});
  @override
  ConsumerState<EndoScreen> createState() => _EndoScreenState();
}

class _EndoScreenState extends ConsumerState<EndoScreen> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(docsProvider(T.procedureSession)).value ?? [];
    final q = _q.toLowerCase();
    final matches = q.isEmpty
        ? endoProtocols
        : endoProtocols.where((p) =>
            p.title.toLowerCase().contains(q) ||
            p.explanation.toLowerCase().contains(q) ||
            p.steps.any((s) => s.title.toLowerCase().contains(q) || s.detail.toLowerCase().contains(q)) ||
            p.instruments.any((i) => i.toLowerCase().contains(q)) ||
            p.materials.any((i) => i.toLowerCase().contains(q))).toList();
    final inProgress = sessions.where((s) => s.data['finishedAt'] == null).toList();
    final done = sessions.where((s) => s.data['finishedAt'] != null).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('ENDOLIMPRO')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => startProcedure(context, ref),
        icon: const Icon(Icons.play_arrow_rounded),
        label: const Text('Procedimiento guiado'),
      ),
      body: PageBody(children: [
        const DisclaimerBanner('Protocolos educativos estandarizados. Son borradores pendientes de revisión docente y '
            'no sustituyen la supervisión clínica ni el protocolo de tu institución.'),
        const SizedBox(height: 12),
        TextField(
          decoration: const InputDecoration(prefixIcon: Icon(Icons.manage_search_rounded), hintText: 'Consulta rápida: paso, instrumento, material…'),
          onChanged: (v) => setState(() => _q = v),
        ),
        if (inProgress.isNotEmpty) ...[
          const SectionTitle('En curso'),
          for (final s in inProgress) _SessionTile(s.id, s.data),
        ],
        SectionTitle('Protocolos (${matches.length})'),
        ResponsiveGrid(children: [
          for (var i = 0; i < matches.length; i++)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.push('/learn/endo/protocol/${matches[i].id}'),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      CircleAvatar(radius: 14, child: Text('${endoProtocols.indexOf(matches[i]) + 1}')),
                      const SizedBox(width: 8),
                      Flexible(child: Pill(matches[i].phase)),
                    ]),
                    const SizedBox(height: 10),
                    Text(matches[i].title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(height: 4),
                    Text(matches[i].objective, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                    const SizedBox(height: 8),
                    Text('${matches[i].steps.length} pasos · ${matches[i].steps.where((s) => s.critical).length} críticos',
                        style: Theme.of(context).textTheme.labelSmall),
                  ]),
                ),
              ),
            ),
        ]),
        if (done.isNotEmpty) ...[
          const SectionTitle('Registro de procedimientos'),
          for (final s in done.take(20)) _SessionTile(s.id, s.data),
        ],
      ]),
    );
  }
}

class _SessionTile extends StatelessWidget {
  const _SessionTile(this.id, this.data);
  final String id;
  final Map<String, dynamic> data;
  @override
  Widget build(BuildContext context) {
    final p = protocolById('${data['protocolId']}');
    final total = p?.steps.length ?? 1;
    final current = toInt(data['currentStep']);
    final finished = data['finishedAt'] != null;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: () => context.push('/learn/endo/session/$id'),
          leading: CircularProgressIndicator(value: finished ? 1 : current / total, backgroundColor: HadaColors.slate),
          title: Text(p?.title ?? 'Protocolo'),
          subtitle: Text([
            if (data['fdi'] != null) 'Pieza ${data['fdi']}',
            procedureModes[data['mode']] ?? '',
            finished ? 'Completado ${fmtDate(parseDate(data['finishedAt'])!)}' : 'Paso ${current + 1} de $total',
          ].join(' · ')),
          trailing: const Icon(Icons.chevron_right_rounded),
        ),
      ),
    );
  }
}

Future<void> startProcedure(BuildContext context, WidgetRef ref, {String? protocolId}) async {
  var pid = protocolId ?? endoProtocols.first.id;
  var mode = 'simulated';
  final fdi = TextEditingController();
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: 'Nuevo procedimiento guiado', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Form(
        key: key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(
            initialValue: pid,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Protocolo'),
            items: [for (final p in endoProtocols) DropdownMenuItem(value: p.id, child: Text(p.title, overflow: TextOverflow.ellipsis))],
            onChanged: (v) => pid = v ?? pid,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: fdi,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'Pieza (FDI, opcional)', hintText: 'p. ej. 36'),
            validator: (v) => (v ?? '').isEmpty || isValidFdi(int.tryParse(v!) ?? 0) ? null : 'Número FDI no válido',
          ),
          const SizedBox(height: 12),
          const Text('Tipo de práctica'),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: [for (final m in procedureModes.entries) ButtonSegment(value: m.key, label: Text(m.value))],
            selected: {mode},
            onSelectionChanged: (s) => set(() => mode = s.first),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              if (!key.currentState!.validate()) return;
              final doc = await ref.read(storeProvider).put(T.procedureSession, {
                'protocolId': pid,
                'fdi': int.tryParse(fdi.text),
                'mode': mode,
                'currentStep': 0,
                'checks': <String, dynamic>{},
                'notes': <String, dynamic>{},
                'startedAt': DateTime.now().toUtc().toIso8601String(),
                'elapsedSec': 0,
                'finishedAt': null,
              });
              if (c.mounted) Navigator.pop(c);
              if (context.mounted) context.push('/learn/endo/session/${doc.id}');
            },
            child: const Text('Comenzar'),
          ),
        ]),
      );
    });
  });
}

class ProtocolScreen extends ConsumerWidget {
  const ProtocolScreen({super.key, required this.protocolId});
  final String protocolId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = protocolById(protocolId);
    if (p == null) {
      return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.search_off_rounded, title: 'Protocolo no encontrado'));
    }
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(p.phase)),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => startProcedure(context, ref, protocolId: p.id),
        icon: const Icon(Icons.play_arrow_rounded),
        label: const Text('Iniciar guiado'),
      ),
      body: PageBody(children: [
        Text(p.title, style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 6),
        Pill(p.reviewStatus, color: HadaColors.amber),
        const SectionTitle('Objetivo'),
        Text(p.objective),
        const SectionTitle('Explicación'),
        Text(p.explanation),
        ResponsiveGrid(children: [
          _ListCard('Instrumental', Icons.handyman_rounded, p.instruments),
          _ListCard('Materiales', Icons.inventory_2_rounded, p.materials),
        ]),
        const SectionTitle('Pasos'),
        for (var i = 0; i < p.steps.length; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              leading: CircleAvatar(
                backgroundColor: p.steps[i].critical ? HadaColors.red.withValues(alpha: 0.15) : null,
                child: Text('${i + 1}'),
              ),
              title: Text(p.steps[i].title),
              subtitle: p.steps[i].critical ? const Text('Paso crítico', style: TextStyle(color: HadaColors.red)) : null,
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.steps[i].detail),
                for (final c in p.steps[i].checklist) Text('☐ $c'),
              ],
            ),
          ),
        const SizedBox(height: 4),
        ResponsiveGrid(children: [
          _ListCard('Errores frecuentes', Icons.warning_amber_rounded, p.commonErrors, color: HadaColors.red),
          _ListCard('Bioseguridad', Icons.health_and_safety_rounded, p.biosafety, color: HadaColors.green),
        ]),
        const SectionTitle('Referencias'),
        for (final r in p.references) Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('• $r', style: t.bodySmall)),
      ]),
    );
  }
}

class _ListCard extends StatelessWidget {
  const _ListCard(this.title, this.icon, this.items, {this.color = HadaColors.blue});
  final String title;
  final IconData icon;
  final List<String> items;
  final Color color;
  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [Icon(icon, color: color, size: 20), const SizedBox(width: 8), Text(title, style: const TextStyle(fontWeight: FontWeight.w700))]),
            const SizedBox(height: 8),
            for (final i in items) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $i')),
          ]),
        ),
      );
}
