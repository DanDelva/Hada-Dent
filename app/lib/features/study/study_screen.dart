import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/ai/ai_service.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import 'bank.dart';

const noteKinds = {'summary': 'Resumen', 'map': 'Mapa conceptual', 'open': 'Pregunta abierta'};

class StudyScreen extends ConsumerWidget {
  const StudyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(docsProvider(T.flashcard)).value ?? [];
    final attempts = (ref.watch(docsProvider(T.quizAttempt)).value ?? [])..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final now = DateTime.now();
    final decks = <String, (int total, int due)>{};
    for (final c in cards) {
      final d = '${c.data['deck']}';
      final due = (parseDate(c.data['due']) ?? now).isBefore(now.add(const Duration(minutes: 1)));
      final cur = decks[d] ?? (0, 0);
      decks[d] = (cur.$1 + 1, cur.$2 + (due ? 1 : 0));
    }
    final totalDue = decks.values.fold<int>(0, (a, b) => a + b.$2);
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Estudio'),
          bottom: const TabBar(tabs: [Tab(text: 'Tarjetas'), Tab(text: 'Cuestionarios'), Tab(text: 'Notas')]),
        ),
        body: TabBarView(children: [
          PageBody(children: [
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.bolt_rounded, color: HadaColors.amber),
                title: Text('$totalDue tarjetas para repasar hoy'),
                subtitle: const Text('Repetición espaciada (SM-2)'),
                trailing: FilledButton(onPressed: totalDue == 0 ? null : () => context.push('/learn/study/flashcards'), child: const Text('Repasar')),
              ),
            ),
            SectionTitle('Mazos', trailing: Wrap(spacing: 4, children: [
              TextButton.icon(onPressed: () => editFlashcard(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Tarjeta')),
              TextButton.icon(onPressed: () => generateFlashcardsAi(context, ref), icon: const Icon(Icons.auto_awesome), label: const Text('Con IA')),
            ])),
            for (final d in decks.entries)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: const Icon(Icons.style_rounded),
                  title: Text(d.key),
                  subtitle: Text('${d.value.$1} tarjetas · ${d.value.$2} pendientes'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push(Uri(path: '/learn/study/flashcards', queryParameters: {'deck': d.key}).toString()),
                ),
              ),
          ]),
          PageBody(children: [
            const SizedBox(height: 8),
            Card(
              child: ListTile(
                leading: const Icon(Icons.assignment_turned_in_rounded, color: HadaColors.red),
                title: const Text('Examen simulado'),
                subtitle: Text('15 preguntas aleatorias del banco (${questionBank.length}), con tiempo'),
                trailing: FilledButton(onPressed: () => context.push('/learn/study/quiz?exam=1'), child: const Text('Iniciar')),
              ),
            ),
            const SectionTitle('Por tema'),
            ResponsiveGrid(minItemWidth: 220, children: [
              for (final t in questionTopics)
                Card(
                  child: ListTile(
                    title: Text(t),
                    subtitle: Text('${questionBank.where((q) => q.topic == t).length} preguntas'),
                    trailing: const Icon(Icons.play_circle_outline_rounded),
                    onTap: () => context.push(Uri(path: '/learn/study/quiz', queryParameters: {'topic': t}).toString()),
                  ),
                ),
            ]),
            const SectionTitle('Historial de resultados'),
            if (attempts.isEmpty) const Text('Aún no tienes cuestionarios resueltos.'),
            if (attempts.length >= 2)
              Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
                  child: SizedBox(
                    height: 180,
                    child: LineChart(LineChartData(
                      minY: 0,
                      maxY: 100,
                      borderData: FlBorderData(show: false),
                      titlesData: const FlTitlesData(
                        topTitles: AxisTitles(),
                        rightTitles: AxisTitles(),
                        bottomTitles: AxisTitles(),
                        leftTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 32, interval: 25)),
                      ),
                      lineBarsData: [
                        LineChartBarData(
                          isCurved: true,
                          color: HadaColors.blue,
                          barWidth: 3,
                          dotData: const FlDotData(show: true),
                          spots: [
                            for (var i = 0; i < attempts.length; i++)
                              FlSpot(i.toDouble(), toDouble(attempts[i].data['score']) / (toDouble(attempts[i].data['total']).clamp(1, 1e9)) * 100),
                          ],
                        ),
                      ],
                    )),
                  ),
                ),
              ),
            for (final a in attempts.reversed.take(15))
              ListTile(
                leading: const Icon(Icons.fact_check_outlined),
                title: Text('${a.data['title']}'),
                subtitle: Text('${fmtDateTime(a.createdAt)} · ${fmtDuration(toInt(a.data['durationSec']))}'),
                trailing: Text('${a.data['score']}/${a.data['total']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
          ]),
          const _NotesTab(),
        ]),
      ),
    );
  }
}

Future<void> editFlashcard(BuildContext context, WidgetRef ref, {Doc? existing, String? deck}) async {
  final d = TextEditingController(text: '${existing?.data['deck'] ?? deck ?? 'Mis tarjetas'}');
  final f = TextEditingController(text: '${existing?.data['front'] ?? ''}');
  final b = TextEditingController(text: '${existing?.data['back'] ?? ''}');
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: existing == null ? 'Nueva tarjeta' : 'Editar tarjeta', builder: (c) {
    return Form(
      key: key,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextFormField(controller: d, decoration: const InputDecoration(labelText: 'Mazo')),
        const SizedBox(height: 12),
        TextFormField(controller: f, maxLines: 2, decoration: const InputDecoration(labelText: 'Pregunta / anverso'), validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null),
        const SizedBox(height: 12),
        TextFormField(controller: b, maxLines: 3, decoration: const InputDecoration(labelText: 'Respuesta / reverso'), validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null),
        const SizedBox(height: 16),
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
              await ref.read(storeProvider).put(T.flashcard, {
                ...?existing?.data,
                'deck': d.text.trim().isEmpty ? 'Mis tarjetas' : d.text.trim(),
                'front': f.text.trim(),
                'back': b.text.trim(),
                'source': existing?.data['source'] ?? 'user',
                'srs': existing?.data['srs'] ?? const {'ease': 2.5, 'interval': 0, 'reps': 0, 'lapses': 0},
                'due': existing?.data['due'] ?? DateTime.now().toIso8601String(),
              }, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]),
    );
  });
}

/// Genera tarjetas con IA (opcional). El usuario revisa cada tarjeta antes de
/// guardarla: el contenido generado no es evidencia verificada.
Future<void> generateFlashcardsAi(BuildContext context, WidgetRef ref) async {
  final topic = TextEditingController();
  await showFormSheet(context, title: 'Generar tarjetas con IA', builder: (c) => _AiCardsForm(topic: topic));
}

class _AiCardsForm extends ConsumerStatefulWidget {
  const _AiCardsForm({required this.topic});
  final TextEditingController topic;
  @override
  ConsumerState<_AiCardsForm> createState() => _AiCardsFormState();
}

class _AiCardsFormState extends ConsumerState<_AiCardsForm> {
  bool _loading = false;
  String? _error;
  List<Map<String, dynamic>> _cards = [];
  final Set<int> _keep = {};

  Future<void> _gen() async {
    final client = ref.read(aiProvider.notifier).client();
    if (client == null) {
      setState(() => _error = ref.read(aiProvider).message ?? 'IA no disponible');
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final r = await client.generate('flashcards', topic: widget.topic.text.trim());
      ref.read(aiProvider.notifier).report(null);
      final cards = ((r['items'] as List?) ?? []).map((e) => (e as Map).cast<String, dynamic>()).toList();
      setState(() {
        _cards = cards;
        _keep
          ..clear()
          ..addAll(List.generate(cards.length, (i) => i));
      });
    } on AiUnavailable catch (e) {
      ref.read(aiProvider.notifier).report(e);
      setState(() => _error = '${e.message} Puedes crear tarjetas manualmente.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: widget.topic, decoration: const InputDecoration(labelText: 'Tema (p. ej. irrigación en endodoncia)')),
      const SizedBox(height: 12),
      FilledButton.icon(
        onPressed: _loading ? null : _gen,
        icon: _loading ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)) : const Icon(Icons.auto_awesome),
        label: const Text('Generar'),
      ),
      if (_error != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(_error!, style: const TextStyle(color: HadaColors.red))),
      if (_cards.isNotEmpty) ...[
        const SizedBox(height: 8),
        const DisclaimerBanner('Contenido generado por IA: revísalo con tu bibliografía antes de estudiarlo.'),
        for (var i = 0; i < _cards.length; i++)
          CheckboxListTile(
            value: _keep.contains(i),
            onChanged: (v) => setState(() => v == true ? _keep.add(i) : _keep.remove(i)),
            title: Text('${_cards[i]['front']}'),
            subtitle: Text('${_cards[i]['back']}'),
          ),
        FilledButton(
          onPressed: _keep.isEmpty
              ? null
              : () async {
                  final store = ref.read(storeProvider);
                  for (final i in _keep) {
                    await store.put(T.flashcard, {
                      'deck': 'IA · ${widget.topic.text.trim()}',
                      'front': '${_cards[i]['front']}',
                      'back': '${_cards[i]['back']}',
                      'source': 'ai',
                      'srs': const {'ease': 2.5, 'interval': 0, 'reps': 0, 'lapses': 0},
                      'due': DateTime.now().toIso8601String(),
                    });
                  }
                  if (context.mounted) Navigator.pop(context);
                },
          child: Text('Guardar ${_keep.length} tarjetas'),
        ),
      ],
    ]);
  }
}

class _NotesTab extends ConsumerWidget {
  const _NotesTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notes = ref.watch(docsProvider(T.studyNote)).value ?? [];
    return PageBody(children: [
      const SizedBox(height: 8),
      Wrap(spacing: 8, children: [
        for (final k in noteKinds.entries)
          OutlinedButton.icon(onPressed: () => editNote(context, ref, kind: k.key), icon: const Icon(Icons.add_rounded), label: Text(k.value)),
      ]),
      const SizedBox(height: 12),
      if (notes.isEmpty)
        const EmptyState(
          icon: Icons.sticky_note_2_outlined,
          title: 'Sin notas de estudio',
          message: 'Crea resúmenes, mapas conceptuales (una idea por línea; sangría con espacios para jerarquía) y preguntas abiertas para autoevaluarte.',
        ),
      for (final n in notes)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(switch ('${n.data['kind']}') { 'map' => Icons.account_tree_rounded, 'open' => Icons.help_outline_rounded, _ => Icons.notes_rounded }),
            title: Text('${n.data['title']}'),
            subtitle: Text('${noteKinds[n.data['kind']]} · ${fmtDate(n.updatedAt)}'),
            onTap: () => viewNote(context, ref, n),
          ),
        ),
    ]);
  }
}

/// [extra] se agrega al guardar una nota nueva (p. ej. el tablero del
/// Organizador visual). Al editar se conservan los campos que ya tenía.
Future<void> editNote(BuildContext context, WidgetRef ref, {required String kind, Doc? existing, Map<String, dynamic>? extra}) async {
  final title = TextEditingController(text: '${existing?.data['title'] ?? ''}');
  final body = TextEditingController(text: '${existing?.data['body'] ?? ''}');
  final answer = TextEditingController(text: '${existing?.data['answer'] ?? ''}');
  await showFormSheet(context, title: noteKinds[kind]!, builder: (c) {
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      TextField(controller: title, decoration: const InputDecoration(labelText: 'Título')),
      const SizedBox(height: 12),
      TextField(
        controller: body,
        maxLines: 10,
        minLines: 4,
        decoration: InputDecoration(
          labelText: kind == 'open' ? 'Pregunta' : 'Contenido',
          hintText: kind == 'map' ? 'Endodoncia\n  Diagnóstico\n    Pruebas de sensibilidad\n  Tratamiento' : null,
        ),
      ),
      if (kind == 'open') ...[
        const SizedBox(height: 12),
        TextField(controller: answer, maxLines: 5, decoration: const InputDecoration(labelText: 'Respuesta modelo (para autoevaluarte)')),
      ],
      const SizedBox(height: 16),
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
            if (title.text.trim().isEmpty) return toast(c, 'Escribe un título');
            await ref.read(storeProvider).put(T.studyNote,
                {...?existing?.data, 'kind': kind, 'title': title.text.trim(), 'body': body.text, 'answer': answer.text, ...?extra},
                id: existing?.id);
            if (c.mounted) Navigator.pop(c);
          },
          child: const Text('Guardar'),
        ),
      ]),
    ]);
  });
}

/// Convierte un texto con sangría en nodos (nivel, texto).
List<(int, String)> parseOutline(String text) {
  final out = <(int, String)>[];
  for (final raw in text.split('\n')) {
    if (raw.trim().isEmpty) continue;
    final spaces = raw.length - raw.trimLeft().length;
    final level = raw.startsWith('\t') ? raw.length - raw.replaceFirst(RegExp(r'^\t+'), '').length : spaces ~/ 2;
    out.add((level, raw.trim().replaceFirst(RegExp(r'^[-*•]\s*'), '')));
  }
  return out;
}

Future<void> viewNote(BuildContext context, WidgetRef ref, Doc n) async {
  final kind = '${n.data['kind']}';
  var reveal = false;
  await showFormSheet(context, title: '${n.data['title']}', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (kind == 'map')
          for (final (lvl, txt) in parseOutline('${n.data['body']}'))
            Padding(
              padding: EdgeInsets.only(left: 18.0 * lvl, bottom: 6),
              child: Row(children: [
                Icon(lvl == 0 ? Icons.hub_rounded : Icons.subdirectory_arrow_right_rounded, size: 18, color: lvl == 0 ? HadaColors.blue : null),
                const SizedBox(width: 6),
                Expanded(child: Text(txt, style: TextStyle(fontWeight: lvl == 0 ? FontWeight.w800 : FontWeight.w500))),
              ]),
            )
        else
          SelectableText('${n.data['body']}'),
        if (kind == 'open') ...[
          const SizedBox(height: 12),
          if (!reveal)
            OutlinedButton(onPressed: () => set(() => reveal = true), child: const Text('Mostrar respuesta modelo'))
          else
            Card(child: Padding(padding: const EdgeInsets.all(12), child: SelectableText('${n.data['answer']}'))),
        ],
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () {
              Navigator.pop(c);
              editNote(context, ref, kind: kind, existing: n);
            },
            icon: const Icon(Icons.edit_rounded),
            label: const Text('Editar'),
          ),
        ),
      ]);
    });
  });
}
