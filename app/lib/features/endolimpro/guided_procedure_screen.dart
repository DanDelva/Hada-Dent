import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';
import 'protocols.dart';

/// Modo procedimiento guiado: paso a paso, checklist, notas, temporizador,
/// progreso guardado automáticamente y modo oscuro.
class GuidedProcedureScreen extends ConsumerStatefulWidget {
  const GuidedProcedureScreen({super.key, required this.sessionId});
  final String sessionId;
  @override
  ConsumerState<GuidedProcedureScreen> createState() => _GuidedProcedureScreenState();
}

class _GuidedProcedureScreenState extends ConsumerState<GuidedProcedureScreen> {
  Map<String, dynamic>? _data;
  Protocol? _protocol;
  bool _dark = false;
  Timer? _ticker;
  int _elapsed = 0;
  int? _stepTimerLeft;
  final _note = TextEditingController();
  late final EntityStore _store;

  @override
  void initState() {
    super.initState();
    _store = ref.read(storeProvider);
    _load();
  }

  Future<void> _load() async {
    final doc = await _store.get(widget.sessionId);
    if (doc == null) {
      setState(() => _data = {});
      return;
    }
    setState(() {
      _data = Map<String, dynamic>.from(doc.data);
      _protocol = protocolById('${doc.data['protocolId']}');
      _elapsed = toInt(doc.data['elapsedSec']);
      _note.text = '${_notes['$_step'] ?? ''}';
    });
    if (_data!['finishedAt'] == null) {
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        setState(() {
          _elapsed++;
          if (_stepTimerLeft != null && _stepTimerLeft! > 0) _stepTimerLeft = _stepTimerLeft! - 1;
        });
        if (_elapsed % 15 == 0) _save();
      });
    }
  }

  int get _step => toInt(_data?['currentStep']);
  Map<String, dynamic> get _checks => ((_data?['checks'] as Map?) ?? {}).cast<String, dynamic>();
  Map<String, dynamic> get _notes => ((_data?['notes'] as Map?) ?? {}).cast<String, dynamic>();

  List<bool> _stepChecks(int i, int n) {
    final l = ((_checks['$i'] as List?) ?? const []).map((e) => e == true).toList();
    while (l.length < n) {
      l.add(false);
    }
    return l;
  }

  Future<void> _save() async {
    if (_data == null || _data!.isEmpty) return;
    _data!['elapsedSec'] = _elapsed;
    _data!['notes'] = {..._notes, '$_step': _note.text};
    await _store.put(T.procedureSession, _data!, id: widget.sessionId);
  }

  Future<void> _go(int delta) async {
    final p = _protocol!;
    final next = (_step + delta).clamp(0, p.steps.length - 1);
    _data!['notes'] = {..._notes, '$_step': _note.text};
    setState(() {
      _data!['currentStep'] = next;
      _note.text = '${_notes['$next'] ?? ''}';
      _stepTimerLeft = null;
    });
    await _save();
  }

  Future<void> _finish() async {
    final p = _protocol!;
    final pendingCritical = <String>[];
    for (var i = 0; i < p.steps.length; i++) {
      final s = p.steps[i];
      if (s.critical && s.checklist.isNotEmpty && _stepChecks(i, s.checklist.length).contains(false)) pendingCritical.add(s.title);
    }
    if (pendingCritical.isNotEmpty &&
        !await confirm(context, 'Hay verificaciones críticas sin marcar',
            message: 'Pasos: ${pendingCritical.join(', ')}.\n¿Finalizar de todos modos? Quedará registrado.', ok: 'Finalizar')) {
      return;
    }
    _ticker?.cancel();
    _data!['finishedAt'] = DateTime.now().toUtc().toIso8601String();
    _data!['pendingCritical'] = pendingCritical;
    await _save();
    final store = ref.read(storeProvider);
    // XP por completar con verificaciones, nunca por rapidez.
    await awardXp(store, 'procedure', pendingCritical.isEmpty ? 40 : 15, note: p.title);
    await store.put(T.portfolio, {
      'title': p.title,
      'competency': p.phase,
      'mode': _data!['mode'],
      'date': DateTime.now().toUtc().toIso8601String(),
      'notes': 'Procedimiento guiado ENDOLIMPRO${_data!['fdi'] == null ? '' : ' · pieza ${_data!['fdi']}'} · '
          'duración ${fmtDuration(_elapsed)}${pendingCritical.isEmpty ? '' : ' · verificaciones críticas pendientes'}',
      'sourceId': widget.sessionId,
      'evaluation': '',
    });
    if (mounted) {
      setState(() {});
      toast(context, 'Procedimiento registrado en tu portafolio');
    }
  }

  @override
  void dispose() {
    _ticker?.cancel();
    if (_data != null && _data!.isNotEmpty && _data!['finishedAt'] == null) _save();
    super.dispose();
  }

  void _quickRef() {
    final p = _protocol!;
    showFormSheet(context, title: 'Consulta rápida', builder: (c) {
      Widget block(String t, List<String> l) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
            for (final i in l) Text('• $i'),
            const SizedBox(height: 12),
          ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        block('Instrumental', p.instruments),
        block('Materiales', p.materials),
        block('Errores frecuentes', p.commonErrors),
        block('Bioseguridad', p.biosafety),
        block('Referencias', p.references),
      ]);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = _dark ? buildTheme(Brightness.dark) : Theme.of(context);
    return Theme(data: theme, child: Builder(builder: _build));
  }

  Widget _build(BuildContext context) {
    if (_data == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final p = _protocol;
    if (p == null || _data!.isEmpty) {
      return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.search_off_rounded, title: 'Sesión no encontrada'));
    }
    final step = p.steps[_step];
    final checks = _stepChecks(_step, step.checklist.length);
    final finished = _data!['finishedAt'] != null;
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(p.title, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(tooltip: 'Consulta rápida', icon: const Icon(Icons.menu_book_rounded), onPressed: _quickRef),
          IconButton(
            tooltip: _dark ? 'Modo claro' : 'Modo oscuro',
            icon: Icon(_dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
            onPressed: () => setState(() => _dark = !_dark),
          ),
        ],
      ),
      body: PageBody(children: [
        Row(children: [
          Pill(procedureModes[_data!['mode']] ?? ''),
          if (_data!['fdi'] != null) ...[const SizedBox(width: 6), Pill('Pieza ${_data!['fdi']}', color: HadaColors.violet)],
          const Spacer(),
          const Icon(Icons.timer_outlined, size: 18),
          const SizedBox(width: 4),
          Text(fmtDuration(_elapsed), style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()])),
        ]),
        const SizedBox(height: 12),
        LinearProgressIndicator(value: finished ? 1 : (_step + 1) / p.steps.length, minHeight: 8, borderRadius: BorderRadius.circular(8)),
        const SizedBox(height: 6),
        Text(finished ? 'Procedimiento completado' : 'Paso ${_step + 1} de ${p.steps.length}', style: t.bodySmall),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (step.critical)
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Pill('PASO CRÍTICO — verifica con tu docente', color: HadaColors.red),
                ),
              Text(step.title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 10),
              Text(step.detail, style: t.bodyLarge),
              if (step.timerSec != null) ...[
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () => setState(() => _stepTimerLeft = step.timerSec),
                  icon: const Icon(Icons.hourglass_bottom_rounded),
                  label: Text(_stepTimerLeft == null
                      ? 'Temporizador de referencia (${fmtDuration(step.timerSec!)})'
                      : _stepTimerLeft == 0
                          ? 'Tiempo cumplido — reiniciar'
                          : 'Restante ${fmtDuration(_stepTimerLeft!)}'),
                ),
              ],
            ]),
          ),
        ),
        if (step.checklist.isNotEmpty) ...[
          const SectionTitle('Verificación'),
          Card(
            child: Column(children: [
              for (var i = 0; i < step.checklist.length; i++)
                CheckboxListTile(
                  value: checks[i],
                  title: Text(step.checklist[i]),
                  onChanged: finished
                      ? null
                      : (v) {
                          final l = [...checks]..[i] = v == true;
                          setState(() => _data!['checks'] = {..._checks, '$_step': l});
                          _save();
                        },
                ),
            ]),
          ),
        ],
        const SectionTitle('Notas del paso'),
        TextField(
          controller: _note,
          maxLines: 3,
          readOnly: finished,
          decoration: const InputDecoration(hintText: 'Observaciones, medidas, dudas para el docente…'),
          onChanged: (_) {},
          onEditingComplete: _save,
        ),
        const SizedBox(height: 20),
        Row(children: [
          OutlinedButton.icon(
            onPressed: _step == 0 ? null : () => _go(-1),
            icon: const Icon(Icons.arrow_back_rounded),
            label: const Text('Anterior'),
          ),
          const Spacer(),
          if (_step < p.steps.length - 1)
            FilledButton.icon(onPressed: () => _go(1), icon: const Icon(Icons.arrow_forward_rounded), label: const Text('Siguiente'))
          else if (!finished)
            FilledButton.icon(onPressed: _finish, icon: const Icon(Icons.flag_rounded), label: const Text('Finalizar'))
          else
            const Pill('Registrado', color: HadaColors.green),
        ]),
        const SizedBox(height: 16),
        const DisclaimerBanner('Guía educativa: sigue siempre las indicaciones de tu docente y el protocolo institucional.'),
      ]),
    );
  }
}
