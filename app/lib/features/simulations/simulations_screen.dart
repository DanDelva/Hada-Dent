import 'dart:async';
import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';
import 'scenarios.dart';

class SimulationsScreen extends ConsumerWidget {
  const SimulationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final attempts = ref.watch(docsProvider(T.simulationAttempt)).value ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Simulación preclínica')),
      body: PageBody(children: [
        const Text('Escenarios programados que funcionan sin IA ni conexión. La puntuación premia la exactitud, no la rapidez.'),
        const SizedBox(height: 12),
        ResponsiveGrid(children: [
          for (final s in scenarios)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Pill(s.category),
                  const SizedBox(height: 8),
                  Text(s.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 4),
                  Text(s.description, style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 4),
                  Builder(builder: (context) {
                    final mine = attempts.where((a) => a.data['scenarioId'] == s.id).toList();
                    if (mine.isEmpty) return const SizedBox();
                    final best = mine.map((a) => toDouble(a.data['score']) / toDouble(a.data['maxScore']).clamp(1, 1e9)).reduce(max);
                    return Text('Mejor resultado: ${(best * 100).round()}% · ${mine.length} intentos', style: Theme.of(context).textTheme.labelSmall);
                  }),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final l in SimLevel.values)
                      ActionChip(
                        label: Text(levelLabel(l)),
                        onPressed: () => context.push('/learn/simulations/${s.id}?level=${l.name}'),
                      ),
                  ]),
                ]),
              ),
            ),
        ]),
        const SectionTitle('Historial'),
        if (attempts.isEmpty) const Text('Aún no tienes intentos.'),
        for (final a in attempts.take(25))
          ListTile(
            leading: SignalDot(toDouble(a.data['score']) / toDouble(a.data['maxScore']).clamp(1, 1e9) >= 0.8
                ? Signal.green
                : toDouble(a.data['score']) / toDouble(a.data['maxScore']).clamp(1, 1e9) >= 0.5
                    ? Signal.amber
                    : Signal.red),
            title: Text('${scenarioById('${a.data['scenarioId']}')?.title ?? a.data['scenarioId']} · ${a.data['levelLabel']}'),
            subtitle: Text('${fmtDateTime(a.createdAt)} · ${fmtDuration(toInt(a.data['durationSec']))} · ${a.data['errors']} errores'),
            trailing: Text('${a.data['score']}/${a.data['maxScore']}', style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }
}

class SimulationRunScreen extends ConsumerStatefulWidget {
  const SimulationRunScreen({super.key, required this.scenarioId, required this.levelName});
  final String scenarioId;
  final String levelName;
  @override
  ConsumerState<SimulationRunScreen> createState() => _SimulationRunScreenState();
}

class _ItemResult {
  _ItemResult(this.points, this.max, this.errors, this.feedback, this.topic);
  final int points;
  final int max;
  final int errors;
  final String feedback;
  final String topic;
}

class _SimulationRunScreenState extends ConsumerState<SimulationRunScreen> {
  Scenario? _s;
  late SimLevel _level;
  late List<SimItem> _items;
  int _i = 0;
  final List<_ItemResult> _results = [];
  _ItemResult? _current; // resultado del ítem actual (si ya se comprobó)
  int _elapsed = 0;
  Timer? _timer;
  bool _finished = false;

  // estado por tipo de ítem
  int? _choice;
  List<String> _order = [];
  final List<(double, double)> _taps = [];

  @override
  void initState() {
    super.initState();
    _s = scenarioById(widget.scenarioId);
    _level = SimLevel.values.firstWhere((l) => l.name == widget.levelName, orElse: () => SimLevel.beginner);
    _items = _s?.items(_level) ?? [];
    _prepare();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_finished) return;
      setState(() => _elapsed++);
      final limit = _s == null ? 0 : timeLimitFor(_s!, _level);
      if (limit > 0 && _elapsed >= limit) _finish(timeout: true);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _prepare() {
    _choice = null;
    _taps.clear();
    _current = null;
    if (_i < _items.length && _items[_i] is OrderItem) {
      final steps = [...(_items[_i] as OrderItem).steps];
      final rnd = Random();
      do {
        steps.shuffle(rnd);
      } while (steps.length > 1 && scoreOrder((_items[_i] as OrderItem).steps, steps) == steps.length);
      _order = steps;
    }
  }

  void _check() {
    final item = _items[_i];
    final r = switch (item) {
      McqItem m => _ItemResult(_choice == m.answer ? 1 : 0, 1, _choice == m.answer ? 0 : 1,
          '${_choice == m.answer ? 'Correcto. ' : 'Incorrecto: la respuesta es "${m.options[m.answer]}". '}${m.feedback}', m.topic),
      OrderItem o => () {
          final s = scoreOrder(o.steps, _order);
          return _ItemResult(s, o.steps.length, o.steps.length - s,
              '$s de ${o.steps.length} pasos en posición correcta. ${o.feedback}', o.topic);
        }(),
      CanalMapItem c => () {
          final r = scoreCanalMap(c, _taps, canalHitRadius(_level));
          final pts = (r.hits - r.misses).clamp(0, c.orifices.length);
          return _ItemResult(pts, c.orifices.length, r.misses + r.missed.length,
              '${r.hits}/${c.orifices.length} orificios localizados${r.misses > 0 ? ', ${r.misses} marcas erróneas' : ''}'
              '${r.missed.isEmpty ? '' : '. No localizaste: ${r.missed.join(', ')}'}. ${c.feedback}',
              c.topic);
        }(),
    };
    setState(() => _current = r);
  }

  void _next() {
    _results.add(_current!);
    if (_i >= _items.length - 1) {
      _finish();
    } else {
      setState(() {
        _i++;
        _prepare();
      });
    }
  }

  Future<void> _finish({bool timeout = false}) async {
    if (_finished) return;
    _timer?.cancel();
    if (timeout && _current != null && _results.length == _i) _results.add(_current!);
    final score = _results.fold<int>(0, (a, r) => a + r.points);
    final maxScore = _items.fold<int>(0, (a, it) => a + switch (it) {
          McqItem _ => 1,
          OrderItem o => o.steps.length,
          CanalMapItem c => c.orifices.length,
        });
    final errors = _results.fold<int>(0, (a, r) => a + r.errors) + (_items.length - _results.length);
    final byTopic = <String, int>{};
    for (final r in _results) {
      if (r.errors > 0) byTopic[r.topic] = (byTopic[r.topic] ?? 0) + r.errors;
    }
    setState(() => _finished = true);
    final store = ref.read(storeProvider);
    await store.put(T.simulationAttempt, {
      'scenarioId': _s!.id,
      'level': _level.name,
      'levelLabel': levelLabel(_level),
      'score': score,
      'maxScore': maxScore,
      'errors': errors,
      'durationSec': _elapsed,
      'timeout': timeout,
      'feedback': [for (final r in _results) r.feedback],
      'recommendations': recommendationsFor(byTopic),
    });
    // XP proporcional a la exactitud; sin bonificación por velocidad.
    await awardXp(store, 'simulation', (maxScore == 0 ? 0 : (score / maxScore * 30)).round(), note: _s!.title);
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    if (s == null) return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.error_outline, title: 'Escenario no encontrado'));
    final limit = timeLimitFor(s, _level);
    return Scaffold(
      appBar: AppBar(
        title: Text(s.title),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.only(right: 16),
              child: Text(limit > 0 ? 'Restante ${fmtDuration((limit - _elapsed).clamp(0, limit))}' : fmtDuration(_elapsed)),
            ),
          ),
        ],
      ),
      body: _finished ? _summary() : _itemView(),
    );
  }

  Widget _summary() {
    final score = _results.fold<int>(0, (a, r) => a + r.points);
    final maxScore = _items.fold<int>(0, (a, it) => a + switch (it) {
          McqItem _ => 1,
          OrderItem o => o.steps.length,
          CanalMapItem c => c.orifices.length,
        });
    final byTopic = <String, int>{};
    for (final r in _results) {
      if (r.errors > 0) byTopic[r.topic] = (byTopic[r.topic] ?? 0) + r.errors;
    }
    return PageBody(children: [
      const SizedBox(height: 12),
      Center(child: Text('$score / $maxScore', style: Theme.of(context).textTheme.displaySmall?.copyWith(fontWeight: FontWeight.w800))),
      Center(child: Text('${levelLabel(_level)} · ${fmtDuration(_elapsed)}')),
      const SectionTitle('Objetivos'),
      for (final o in _s!.objectives) Text('• $o'),
      const SectionTitle('Recomendaciones'),
      for (final r in recommendationsFor(byTopic)) Text('• $r'),
      const SectionTitle('Retroalimentación por ítem'),
      for (var i = 0; i < _results.length; i++)
        Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            leading: SignalDot(_results[i].errors == 0 ? Signal.green : (_results[i].points > 0 ? Signal.amber : Signal.red), size: 12),
            title: Text(_items[i].prompt),
            subtitle: Text(_results[i].feedback),
          ),
        ),
      if (_results.length < _items.length) Text('${_items.length - _results.length} ítems sin responder (tiempo agotado).'),
      const SizedBox(height: 12),
      FilledButton(onPressed: () => context.pop(), child: const Text('Volver')),
    ]);
  }

  Widget _itemView() {
    if (_items.isEmpty) return const EmptyState(icon: Icons.inbox_outlined, title: 'Sin ítems');
    final item = _items[_i];
    final exam = _level == SimLevel.exam;
    final checked = _current != null;
    return PageBody(children: [
      LinearProgressIndicator(value: (_i + 1) / _items.length, minHeight: 6, borderRadius: BorderRadius.circular(6)),
      const SizedBox(height: 8),
      Row(children: [Flexible(child: Pill(levelLabel(_level))), const SizedBox(width: 8), const Spacer(), Text('Ítem ${_i + 1} de ${_items.length}')]),
      const SizedBox(height: 12),
      Text(item.prompt, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      switch (item) {
        McqItem m => Column(children: [
            for (var o = 0; o < m.options.length; o++)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                color: checked && !exam
                    ? (o == m.answer ? HadaColors.green.withValues(alpha: 0.15) : (o == _choice ? HadaColors.red.withValues(alpha: 0.15) : null))
                    : (o == _choice ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.12) : null),
                child: ListTile(title: Text(m.options[o]), onTap: checked ? null : () => setState(() => _choice = o)),
              ),
          ]),
        OrderItem _ => SizedBox(
            height: 64.0 * _order.length,
            child: ReorderableListView(
              buildDefaultDragHandles: !checked,
              physics: const NeverScrollableScrollPhysics(),
              onReorderItem: (a, b) => setState(() => _order.insert(b, _order.removeAt(a))),
              children: [
                for (var k = 0; k < _order.length; k++)
                  Card(
                    key: ValueKey(_order[k]),
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      leading: CircleAvatar(radius: 13, child: Text('${k + 1}')),
                      title: Text(_order[k]),
                      trailing: checked ? null : const Icon(Icons.drag_handle_rounded),
                    ),
                  ),
              ],
            ),
          ),
        CanalMapItem c => _CanalMap(
            item: c,
            taps: _taps,
            reveal: checked && !exam,
            hint: _level == SimLevel.beginner ? 'Marca ${c.orifices.length} orificio(s).' : null,
            onTap: checked ? null : (p) => setState(() => _taps.add(p)),
            onUndo: checked || _taps.isEmpty ? null : () => setState(() => _taps.removeLast()),
          ),
      },
      const SizedBox(height: 12),
      if (checked && !exam) DisclaimerBanner(_current!.feedback),
      const SizedBox(height: 12),
      Row(children: [
        const Spacer(),
        if (!checked)
          FilledButton(
            onPressed: switch (item) {
              McqItem _ => _choice == null ? null : _check,
              CanalMapItem _ => _taps.isEmpty ? null : _check,
              OrderItem _ => _check,
            },
            child: Text(exam ? 'Responder' : 'Comprobar'),
          ),
        if (checked) FilledButton(onPressed: _next, child: Text(_i >= _items.length - 1 ? 'Ver resultados' : 'Siguiente')),
      ]),
    ]);
  }
}

class _CanalMap extends StatelessWidget {
  const _CanalMap({required this.item, required this.taps, required this.reveal, this.hint, this.onTap, this.onUndo});
  final CanalMapItem item;
  final List<(double, double)> taps;
  final bool reveal;
  final String? hint;
  final ValueChanged<(double, double)>? onTap;
  final VoidCallback? onUndo;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      if (hint != null) Text(hint!, style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      LayoutBuilder(builder: (context, c) {
        final side = min(c.maxWidth, 340.0);
        return GestureDetector(
          onTapUp: onTap == null ? null : (d) => onTap!((d.localPosition.dx / side, d.localPosition.dy / side)),
          child: CustomPaint(
            size: Size(side, side),
            painter: _ChamberPainter(item: item, taps: taps, reveal: reveal, ink: Theme.of(context).colorScheme.onSurface),
          ),
        );
      }),
      const SizedBox(height: 6),
      Wrap(alignment: WrapAlignment.center, crossAxisAlignment: WrapCrossAlignment.center, spacing: 12, children: [
        Text('Mesial ←   → Distal · arriba: vestibular', style: Theme.of(context).textTheme.labelSmall),
        TextButton.icon(onPressed: onUndo, icon: const Icon(Icons.undo_rounded, size: 18), label: const Text('Deshacer')),
      ]),
    ]);
  }
}

class _ChamberPainter extends CustomPainter {
  _ChamberPainter({required this.item, required this.taps, required this.reveal, required this.ink});
  final CanalMapItem item;
  final List<(double, double)> taps;
  final bool reveal;
  final Color ink;

  @override
  void paint(Canvas canvas, Size s) {
    final crown = Paint()..color = const Color(0xFFF5EFE6);
    final floor = Paint()..color = const Color(0xFFB98E6B);
    final stroke = Paint()
      ..color = ink.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * 0.18));
    canvas.drawRRect(r, crown);
    canvas.drawRRect(r, stroke);
    final w = s.width, h = s.height;
    final path = switch (item.outline) {
      ChamberShape.triangle => Path()
        ..moveTo(w * 0.15, h * 0.18)
        ..lineTo(w * 0.80, h * 0.20)
        ..lineTo(w * 0.52, h * 0.90)
        ..close(),
      ChamberShape.trapezoid => Path()
        ..moveTo(w * 0.14, h * 0.15)
        ..lineTo(w * 0.86, h * 0.30)
        ..lineTo(w * 0.86, h * 0.70)
        ..lineTo(w * 0.14, h * 0.85)
        ..close(),
      ChamberShape.oval => Path()..addOval(Rect.fromLTWH(w * 0.30, h * 0.12, w * 0.40, h * 0.76)),
      ChamberShape.round => Path()..addOval(Rect.fromLTWH(w * 0.28, h * 0.28, w * 0.44, h * 0.44)),
    };
    canvas.drawPath(path, floor);
    canvas.drawPath(path, stroke);
    if (reveal) {
      for (final o in item.orifices) {
        final c = Offset(o.x * w, o.y * h);
        canvas.drawCircle(c, 9, Paint()..color = HadaColors.green);
        final tp = TextPainter(
          text: TextSpan(text: o.label, style: const TextStyle(color: Colors.black, fontSize: 12, fontWeight: FontWeight.w700)),
          textDirection: TextDirection.ltr,
        )..layout();
        tp.paint(canvas, c + const Offset(11, -8));
      }
    }
    for (final t in taps) {
      final c = Offset(t.$1 * w, t.$2 * h);
      canvas.drawCircle(c, 7, Paint()..color = HadaColors.blue);
      canvas.drawCircle(c, 7, Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }
  }

  @override
  bool shouldRepaint(covariant _ChamberPainter old) => true;
}
