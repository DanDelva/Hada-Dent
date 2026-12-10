import 'dart:async';

import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/util/notifications.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';

enum FocusMode { pomodoro, study, practice }

const ergonomicsTips = <(String, String)>[
  ('Postura neutra', 'Espalda apoyada y recta, hombros relajados, antebrazos aproximadamente paralelos al piso y codos cerca del cuerpo.'),
  ('Posición del operador', 'Ajusta la altura del sillón para trabajar con la boca del paciente cerca de la altura de tus codos; evita inclinar el cuello más de lo necesario.'),
  ('Visión directa e indirecta', 'Usa el espejo para la visión indirecta en lugar de torcer el cuello o el tronco.'),
  ('Micropausas', 'Cada 20–30 minutos relaja manos, cuello y hombros durante unos segundos, entre pacientes o etapas, nunca en un paso crítico.'),
  ('Estiramiento de cuello', 'Inclina lentamente la cabeza hacia cada hombro y mantén unos segundos, sin rebotes.'),
  ('Manos y muñecas', 'Abre y cierra las manos; extiende suavemente los dedos y las muñecas.'),
  ('Hombros', 'Eleva los hombros hacia las orejas, sostén y relaja. Rota hacia atrás.'),
  ('Vista', 'Regla 20-20-20 al estudiar en pantalla: cada 20 minutos mira algo lejano durante unos 20 segundos.'),
];

class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({super.key});
  @override
  ConsumerState<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends ConsumerState<FocusScreen> {
  FocusMode _mode = FocusMode.pomodoro;
  DateTime? _startedAt;
  DateTime? _pausedAt;
  Duration _pausedTotal = Duration.zero;
  bool _onBreak = false;
  int _cycles = 0;
  Timer? _ticker;
  int _lastPostureMin = 0;
  String? _banner;

  int get _elapsed {
    if (_startedAt == null) return 0;
    final end = _pausedAt ?? DateTime.now();
    return (end.difference(_startedAt!) - _pausedTotal).inSeconds;
  }

  bool get _running => _startedAt != null && _pausedAt == null;

  int _targetSec(AppSettings s) => _mode != FocusMode.pomodoro ? 0 : (_onBreak ? s.pomodoroBreak : s.pomodoroWork) * 60;

  void _start() {
    setState(() {
      _startedAt = DateTime.now();
      _pausedAt = null;
      _pausedTotal = Duration.zero;
      _lastPostureMin = 0;
      _banner = null;
    });
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    if (!_running) return;
    final s = ref.read(settingsProvider);
    final target = _targetSec(s);
    if (target > 0 && _elapsed >= target) {
      _completePhase();
      return;
    }
    // Recordatorio postural (no en modo práctica clínica: sin interrupciones).
    final mins = _elapsed ~/ 60;
    if (_mode == FocusMode.study && s.postureReminderMin > 0 && mins > 0 && mins % s.postureReminderMin == 0 && mins != _lastPostureMin) {
      _lastPostureMin = mins;
      _banner = 'Recordatorio postural: revisa tu postura y relaja hombros y cuello.';
      LocalNotifications.instance.show(9001, 'HaDa Dent · postura', 'Revisa tu postura y haz una micropausa.');
    }
    setState(() {});
  }

  Future<void> _save({required bool completed}) async {
    final secs = _elapsed;
    if (secs < 30 || _onBreak) return;
    final store = ref.read(storeProvider);
    await store.put(T.focusSession, {
      'kind': _mode.name,
      'startedAt': _startedAt!.toUtc().toIso8601String(),
      'durationSec': secs,
      'completed': completed,
    });
    if (completed && _mode == FocusMode.pomodoro) await awardXp(store, 'focus', 10, note: 'Pomodoro');
  }

  Future<void> _completePhase() async {
    final s = ref.read(settingsProvider);
    await _save(completed: true);
    if (!_onBreak) _cycles++;
    final wasBreak = _onBreak;
    _onBreak = !_onBreak;
    LocalNotifications.instance.show(9000, wasBreak ? 'Fin del descanso' : '¡Pomodoro completado!',
        wasBreak ? 'Volvamos al estudio.' : 'Toma un descanso de ${s.pomodoroBreak} min.');
    _banner = wasBreak ? 'Descanso terminado.' : 'Pomodoro completado. Descanso de ${s.pomodoroBreak} min: estírate y aleja la vista de la pantalla.';
    _start();
  }

  Future<void> _stop() async {
    await _save(completed: _mode != FocusMode.pomodoro);
    _ticker?.cancel();
    setState(() {
      _startedAt = null;
      _pausedAt = null;
      _onBreak = false;
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    final sessions = ref.watch(docsProvider(T.focusSession)).value ?? [];
    final target = _targetSec(s);
    final shown = target > 0 ? (target - _elapsed).clamp(0, target) : _elapsed;
    final today = DateTime.now();
    final days = [for (var i = 6; i >= 0; i--) DateTime(today.year, today.month, today.day).subtract(Duration(days: i))];
    final perDay = {for (final d in days) d: 0.0};
    for (final f in sessions) {
      final d = f.createdAt.toLocal();
      final k = DateTime(d.year, d.month, d.day);
      if (perDay.containsKey(k)) perDay[k] = perDay[k]! + toDouble(f.data['durationSec']) / 60;
    }
    final totalMin = sessions.fold<double>(0, (a, f) => a + toDouble(f.data['durationSec']) / 60);

    return Scaffold(
      appBar: AppBar(title: const Text('Enfoque y ergonomía')),
      body: PageBody(children: [
        SegmentedButton<FocusMode>(
          segments: const [
            ButtonSegment(value: FocusMode.pomodoro, label: Text('Pomodoro'), icon: Icon(Icons.timer_rounded)),
            ButtonSegment(value: FocusMode.study, label: Text('Estudio'), icon: Icon(Icons.menu_book_rounded)),
            ButtonSegment(value: FocusMode.practice, label: Text('Práctica'), icon: Icon(Icons.medical_services_rounded)),
          ],
          selected: {_mode},
          onSelectionChanged: _startedAt != null ? null : (v) => setState(() => _mode = v.first),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(children: [
              Text(
                _mode == FocusMode.pomodoro ? (_onBreak ? 'Descanso' : 'Concentración') : (_mode == FocusMode.practice ? 'Práctica (sin interrupciones)' : 'Estudio'),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              Text(fmtDuration(shown),
                  style: Theme.of(context).textTheme.displayLarge?.copyWith(fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()])),
              if (target > 0) ...[
                const SizedBox(height: 8),
                LinearProgressIndicator(value: target == 0 ? 0 : _elapsed / target, minHeight: 6, borderRadius: BorderRadius.circular(6)),
              ],
              const SizedBox(height: 16),
              Wrap(spacing: 8, children: [
                if (_startedAt == null)
                  FilledButton.icon(onPressed: _start, icon: const Icon(Icons.play_arrow_rounded), label: const Text('Iniciar'))
                else ...[
                  FilledButton.tonalIcon(
                    onPressed: () => setState(() {
                      if (_running) {
                        _pausedAt = DateTime.now();
                      } else {
                        _pausedTotal += DateTime.now().difference(_pausedAt!);
                        _pausedAt = null;
                      }
                    }),
                    icon: Icon(_running ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    label: Text(_running ? 'Pausar' : 'Reanudar'),
                  ),
                  OutlinedButton.icon(onPressed: _stop, icon: const Icon(Icons.stop_rounded), label: const Text('Terminar')),
                ],
              ]),
              if (_mode == FocusMode.pomodoro) Padding(padding: const EdgeInsets.only(top: 8), child: Text('Ciclos completados hoy en esta sesión: $_cycles')),
              if (_mode == FocusMode.practice)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('En modo práctica no se muestran recordatorios para evitar interrupciones durante procedimientos.', textAlign: TextAlign.center),
                ),
            ]),
          ),
        ),
        if (_banner != null) ...[const SizedBox(height: 8), DisclaimerBanner(_banner!)],
        const SectionTitle('Configuración'),
        Row(children: [
          Expanded(child: _Stepper('Concentración', s.pomodoroWork, 5, 90, (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(pomodoroWork: v)))),
          Expanded(child: _Stepper('Descanso', s.pomodoroBreak, 1, 30, (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(pomodoroBreak: v)))),
          Expanded(child: _Stepper('Postura cada', s.postureReminderMin, 0, 120, (v) => ref.read(settingsProvider.notifier).update((x) => x.copyWith(postureReminderMin: v)))),
        ]),
        const SectionTitle('Últimos 7 días (minutos)'),
        Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 16, 16, 8),
            child: SizedBox(
              height: 170,
              child: BarChart(BarChartData(
                borderData: FlBorderData(show: false),
                gridData: const FlGridData(drawVerticalLine: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(),
                  rightTitles: const AxisTitles(),
                  leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 32)),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, m) => SideTitleWidget(meta: m, child: Text(['L', 'M', 'X', 'J', 'V', 'S', 'D'][days[v.toInt()].weekday - 1])),
                    ),
                  ),
                ),
                barGroups: [
                  for (var i = 0; i < days.length; i++)
                    BarChartGroupData(x: i, barRods: [BarChartRodData(toY: perDay[days[i]]!, color: HadaColors.teal, width: 18, borderRadius: BorderRadius.circular(6))]),
                ],
              )),
            ),
          ),
        ),
        Text('Total acumulado: ${totalMin.round()} min en ${sessions.length} sesiones'),
        const SectionTitle('Ergonomía (educativo)'),
        for (final (t, d) in ergonomicsTips)
          Card(margin: const EdgeInsets.only(bottom: 8), child: ListTile(leading: const Icon(Icons.accessibility_new_rounded, color: HadaColors.teal), title: Text(t), subtitle: Text(d))),
      ]),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper(this.label, this.value, this.min, this.max, this.onChanged);
  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;
  @override
  Widget build(BuildContext context) => Column(children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall, maxLines: 1, overflow: TextOverflow.ellipsis),
        // En pantallas angostas el control se reduce en lugar de desbordarse.
        FittedBox(fit: BoxFit.scaleDown, child: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(tooltip: 'Menos', onPressed: value <= min ? null : () => onChanged(value - 1), icon: const Icon(Icons.remove_rounded)),
          Text(value == 0 ? 'off' : '$value min'),
          IconButton(tooltip: 'Más', onPressed: value >= max ? null : () => onChanged(value + 1), icon: const Icon(Icons.add_rounded)),
        ])),
      ]);
}
