import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';
import 'srs.dart';
import 'study_screen.dart';

class FlashcardsScreen extends ConsumerStatefulWidget {
  const FlashcardsScreen({super.key, this.deck});
  final String? deck;
  @override
  ConsumerState<FlashcardsScreen> createState() => _FlashcardsScreenState();
}

class _FlashcardsScreenState extends ConsumerState<FlashcardsScreen> {
  List<Doc>? _queue;
  int _i = 0;
  bool _flipped = false;
  int _reviewed = 0;
  bool _browse = false;

  Future<void> _load() async {
    final all = await ref.read(storeProvider).all(T.flashcard);
    final now = DateTime.now().add(const Duration(minutes: 1));
    final q = all
        .where((c) => widget.deck == null || c.data['deck'] == widget.deck)
        .where((c) => _browse || (parseDate(c.data['due']) ?? now).isBefore(now))
        .toList()
      ..sort((a, b) => '${a.data['due']}'.compareTo('${b.data['due']}'));
    setState(() {
      _queue = q;
      _i = 0;
      _flipped = false;
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _rate(int quality) async {
    final c = _queue![_i];
    final s = review(SrsState.fromJson(((c.data['srs'] as Map?) ?? {}).cast<String, dynamic>()), quality);
    await ref.read(storeProvider).put(T.flashcard, {
      ...c.data,
      'srs': s.toJson(),
      'due': nextDue(DateTime.now(), s).toIso8601String(),
      'lastReview': DateTime.now().toIso8601String(),
    }, id: c.id);
    _reviewed++;
    if (_reviewed % 10 == 0) await awardXp(ref.read(storeProvider), 'flashcards', 10, note: '10 tarjetas repasadas');
    setState(() {
      _i++;
      _flipped = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final q = _queue;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.deck ?? 'Repaso'),
        actions: [
          IconButton(
            tooltip: _browse ? 'Solo pendientes' : 'Ver todas',
            icon: Icon(_browse ? Icons.filter_alt_rounded : Icons.filter_alt_off_rounded),
            onPressed: () {
              _browse = !_browse;
              _load();
            },
          ),
          IconButton(
            tooltip: 'Nueva tarjeta',
            icon: const Icon(Icons.add_rounded),
            onPressed: () async {
              await editFlashcard(context, ref, deck: widget.deck);
              _load();
            },
          ),
        ],
      ),
      body: q == null
          ? const Center(child: CircularProgressIndicator())
          : _i >= q.length
              ? EmptyState(
                  icon: Icons.celebration_rounded,
                  title: q.isEmpty ? 'No hay tarjetas pendientes' : '¡Repaso completado!',
                  message: q.isEmpty ? 'Vuelve más tarde o revisa todas las tarjetas del mazo.' : 'Repasaste $_reviewed tarjetas.',
                  action: OutlinedButton(
                    onPressed: () {
                      _browse = true;
                      _load();
                    },
                    child: const Text('Ver todas las tarjetas'),
                  ),
                )
              : PageBody(children: [
                  Text('${_i + 1} de ${q.length}', textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  GestureDetector(
                    onTap: () => setState(() => _flipped = !_flipped),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      transitionBuilder: (c, a) => ScaleTransition(scale: Tween(begin: 0.96, end: 1.0).animate(a), child: FadeTransition(opacity: a, child: c)),
                      child: Card(
                        key: ValueKey('${q[_i].id}$_flipped'),
                        child: Container(
                          constraints: const BoxConstraints(minHeight: 260),
                          padding: const EdgeInsets.all(24),
                          alignment: Alignment.center,
                          child: Column(mainAxisSize: MainAxisSize.min, children: [
                            Pill(_flipped ? 'Respuesta' : '${q[_i].data['deck']}', color: _flipped ? HadaColors.green : HadaColors.blue),
                            const SizedBox(height: 16),
                            Text(
                              '${_flipped ? q[_i].data['back'] : q[_i].data['front']}',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            if (!_flipped) ...[const SizedBox(height: 16), Text('Toca para voltear', style: Theme.of(context).textTheme.bodySmall)],
                            if (q[_i].data['source'] == 'ai')
                              const Padding(padding: EdgeInsets.only(top: 12), child: Pill('Generada por IA — verificar', color: HadaColors.amber)),
                          ]),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (_flipped)
                    Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
                      _RateButton('No recordé', HadaColors.red, () => _rate(1)),
                      _RateButton('Difícil', HadaColors.amber, () => _rate(3)),
                      _RateButton('Bien', HadaColors.blue, () => _rate(4)),
                      _RateButton('Fácil', HadaColors.green, () => _rate(5)),
                    ])
                  else
                    Center(child: FilledButton(onPressed: () => setState(() => _flipped = true), child: const Text('Mostrar respuesta'))),
                  const SizedBox(height: 12),
                  Center(
                    child: TextButton.icon(
                      onPressed: () async {
                        await editFlashcard(context, ref, existing: q[_i]);
                        _load();
                      },
                      icon: const Icon(Icons.edit_rounded, size: 18),
                      label: const Text('Editar tarjeta'),
                    ),
                  ),
                ]),
    );
  }
}

class _RateButton extends StatelessWidget {
  const _RateButton(this.label, this.color, this.onTap);
  final String label;
  final Color color;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => FilledButton(
        style: FilledButton.styleFrom(backgroundColor: color.withValues(alpha: 0.15), foregroundColor: color),
        onPressed: onTap,
        child: Text(label),
      );
}
