import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';
import 'bank.dart';

class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, this.topic, this.exam = false});
  final String? topic;
  final bool exam;
  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  late final List<Question> _qs;
  final Map<int, int> _answers = {};
  int _i = 0;
  bool _done = false;
  int _elapsed = 0;
  Timer? _timer;
  int get _limit => widget.exam ? _qs.length * 60 : 0;

  @override
  void initState() {
    super.initState();
    final pool = widget.topic == null ? [...questionBank] : questionBank.where((q) => q.topic == widget.topic).toList();
    pool.shuffle(Random());
    _qs = widget.exam ? pool.take(15).toList() : pool;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_done) return;
      setState(() => _elapsed++);
      if (_limit > 0 && _elapsed >= _limit) _finish();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_done) return;
    _timer?.cancel();
    final score = [for (var i = 0; i < _qs.length; i++) if (_answers[i] == _qs[i].answer) 1].length;
    setState(() => _done = true);
    final store = ref.read(storeProvider);
    await store.put(T.quizAttempt, {
      'title': widget.exam ? 'Examen simulado' : (widget.topic ?? 'Cuestionario'),
      'score': score,
      'total': _qs.length,
      'durationSec': _elapsed,
      'answers': {for (final e in _answers.entries) _qs[e.key].id: e.value},
    });
    await awardXp(store, 'quiz', 5 + score * 2, note: 'Cuestionario $score/${_qs.length}');
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.exam ? 'Examen simulado' : (widget.topic ?? 'Cuestionario');
    if (_qs.isEmpty) return Scaffold(appBar: AppBar(title: Text(title)), body: const EmptyState(icon: Icons.quiz_outlined, title: 'Sin preguntas'));
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(_limit > 0 ? 'Restante ${fmtDuration((_limit - _elapsed).clamp(0, _limit))}' : fmtDuration(_elapsed)),
            ),
          ),
        ],
      ),
      body: _done ? _results() : _question(),
    );
  }

  Widget _question() {
    final q = _qs[_i];
    final selected = _answers[_i];
    // En modo examen no hay retroalimentación hasta el final.
    final showFeedback = !widget.exam && selected != null;
    return PageBody(children: [
      LinearProgressIndicator(value: (_i + 1) / _qs.length, minHeight: 6, borderRadius: BorderRadius.circular(6)),
      const SizedBox(height: 8),
      Text('Pregunta ${_i + 1} de ${_qs.length} · ${q.topic}', style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
      Text(q.prompt, style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 16),
      for (var o = 0; o < q.options.length; o++)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            color: showFeedback
                ? (o == q.answer
                    ? HadaColors.green.withValues(alpha: 0.15)
                    : o == selected
                        ? HadaColors.red.withValues(alpha: 0.15)
                        : null)
                : (o == selected ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12) : null),
            child: ListTile(
              leading: CircleAvatar(radius: 14, child: Text(String.fromCharCode(65 + o))),
              title: Text(q.options[o]),
              onTap: showFeedback ? null : () => setState(() => _answers[_i] = o),
            ),
          ),
        ),
      if (showFeedback) ...[
        DisclaimerBanner('${selected == q.answer ? '¡Correcto! ' : 'Incorrecto. '}${q.explanation}${q.source.isEmpty ? '' : ' (Fuente: ${q.source})'}'),
        const SizedBox(height: 12),
      ],
      Row(children: [
        if (_i > 0) OutlinedButton(onPressed: () => setState(() => _i--), child: const Text('Anterior')),
        const Spacer(),
        if (_i < _qs.length - 1)
          FilledButton(onPressed: selected == null ? null : () => setState(() => _i++), child: const Text('Siguiente'))
        else
          FilledButton(onPressed: _answers.length < _qs.length ? null : _finish, child: const Text('Terminar')),
      ]),
    ]);
  }

  Widget _results() {
    final score = [for (var i = 0; i < _qs.length; i++) if (_answers[i] == _qs[i].answer) 1].length;
    final pct = (score / _qs.length * 100).round();
    final wrongTopics = <String, int>{};
    for (var i = 0; i < _qs.length; i++) {
      if (_answers[i] != _qs[i].answer) wrongTopics[_qs[i].topic] = (wrongTopics[_qs[i].topic] ?? 0) + 1;
    }
    return PageBody(children: [
      const SizedBox(height: 12),
      Center(child: Text('$pct%', style: Theme.of(context).textTheme.displayMedium?.copyWith(fontWeight: FontWeight.w800))),
      Center(child: Text('$score de ${_qs.length} correctas · ${fmtDuration(_elapsed)}')),
      if (wrongTopics.isNotEmpty) ...[
        const SectionTitle('Temas a reforzar'),
        for (final e in wrongTopics.entries) Text('• ${e.key}: ${e.value} errores'),
      ],
      const SectionTitle('Revisión'),
      for (var i = 0; i < _qs.length; i++)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: Icon(_answers[i] == _qs[i].answer ? Icons.check_circle_rounded : Icons.cancel_rounded,
                color: _answers[i] == _qs[i].answer ? HadaColors.green : HadaColors.red),
            title: Text(_qs[i].prompt),
            subtitle: Text('Respuesta: ${_qs[i].options[_qs[i].answer]}\n${_qs[i].explanation}'),
            isThreeLine: true,
          ),
        ),
    ]);
  }
}
