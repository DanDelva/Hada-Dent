import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';
import 'templates.dart';

class ChecklistsScreen extends ConsumerWidget {
  const ChecklistsScreen({super.key});

  Future<void> _start(BuildContext context, WidgetRef ref, ChecklistTemplate t) async {
    final label = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t.title),
        content: TextField(controller: label, decoration: const InputDecoration(labelText: 'Práctica / referencia (opcional)')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Iniciar')),
        ],
      ),
    );
    if (ok != true) return;
    final doc = await ref.read(storeProvider).put(T.checklistRun, {
      'templateId': t.id,
      'title': t.title,
      'label': label.text.trim(),
      'state': <String, dynamic>{},
      'notes': '',
      'completedAt': null,
    });
    if (context.mounted) context.push('/clinic/checklists/${doc.id}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final runs = ref.watch(docsProvider(T.checklistRun)).value ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Checklist clínico')),
      body: PageBody(children: [
        const Text('Listas de verificación para antes, durante y después de cada práctica. Funcionan sin conexión.'),
        const SectionTitle('Iniciar checklist'),
        ResponsiveGrid(minItemWidth: 240, children: [
          for (final t in checklistTemplates)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => _start(context, ref, t),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Pill(t.stage.toUpperCase(), color: switch (t.stage) {
                      'antes' => HadaColors.blue,
                      'durante' => HadaColors.violet,
                      'después' => HadaColors.green,
                      _ => HadaColors.teal,
                    }),
                    const SizedBox(height: 8),
                    Text(t.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${t.allItems.length} verificaciones', style: Theme.of(context).textTheme.bodySmall),
                  ]),
                ),
              ),
            ),
        ]),
        const SectionTitle('Historial'),
        if (runs.isEmpty) const Text('Aún no has completado checklists.'),
        for (final r in runs.take(40))
          Builder(builder: (context) {
            final t = templateById('${r.data['templateId']}');
            final state = ((r.data['state'] as Map?) ?? {}).cast<String, dynamic>();
            final total = t?.allItems.length ?? 0;
            final done = state.values.where((v) => v == true).length;
            final completed = r.data['completedAt'] != null;
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: () => context.push('/clinic/checklists/${r.id}'),
                  leading: SignalDot(completed ? (done == total ? Signal.green : Signal.amber) : Signal.neutral, size: 12),
                  title: Text('${r.data['title']}${'${r.data['label']}'.isEmpty ? '' : ' · ${r.data['label']}'}'),
                  subtitle: Text('${fmtDateTime(r.createdAt)} · $done/$total${completed ? ' · completado' : ' · en curso'}'),
                ),
              ),
            );
          }),
      ]),
    );
  }
}

class ChecklistRunScreen extends ConsumerWidget {
  const ChecklistRunScreen({super.key, required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(docProvider(id)).value;
    if (doc == null) {
      return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.checklist_rounded, title: 'Checklist no disponible'));
    }
    final t = templateById('${doc.data['templateId']}');
    if (t == null) return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.error_outline, title: 'Plantilla desconocida'));
    final state = ((doc.data['state'] as Map?) ?? {}).cast<String, dynamic>();
    final completed = doc.data['completedAt'] != null;
    final total = t.allItems.length;
    final done = t.allItems.where((k) => state[k] == true).length;
    final store = ref.read(storeProvider);
    return Scaffold(
      appBar: AppBar(title: Text(t.title)),
      body: PageBody(children: [
        LinearProgressIndicator(value: total == 0 ? 0 : done / total, minHeight: 8, borderRadius: BorderRadius.circular(8)),
        const SizedBox(height: 6),
        Text('$done de $total verificaciones'),
        for (final s in t.sections.entries) ...[
          SectionTitle(s.key),
          Card(
            child: Column(children: [
              for (final item in s.value)
                CheckboxListTile(
                  value: state['${s.key}::$item'] == true,
                  title: Text(item),
                  onChanged: completed
                      ? null
                      : (v) => store.put(T.checklistRun, {
                            ...doc.data,
                            'state': {...state, '${s.key}::$item': v == true},
                          }, id: id),
                ),
            ]),
          ),
        ],
        const SectionTitle('Observaciones e incidencias'),
        TextFormField(
          initialValue: '${doc.data['notes'] ?? ''}',
          maxLines: 3,
          readOnly: completed,
          onChanged: (v) => store.put(T.checklistRun, {...doc.data, 'notes': v}, id: id),
        ),
        const SizedBox(height: 16),
        if (!completed)
          FilledButton.icon(
            onPressed: () async {
              if (done < total &&
                  !await confirm(context, 'Faltan ${total - done} verificaciones',
                      message: '¿Completar de todos modos? Quedará registrado como incompleto.', ok: 'Completar')) {
                return;
              }
              await store.put(T.checklistRun, {...doc.data, 'completedAt': DateTime.now().toUtc().toIso8601String()}, id: id);
              if (done == total) await awardXp(store, 'checklist', 10, note: t.title);
              if (context.mounted) toast(context, 'Checklist registrado');
            },
            icon: const Icon(Icons.verified_rounded),
            label: const Text('Completar checklist'),
          )
        else
          Text('Completado ${fmtDateTime(parseDate(doc.data['completedAt'])!)}', style: const TextStyle(color: HadaColors.green)),
      ]),
    );
  }
}
