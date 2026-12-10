import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/export/exporters.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';
import '../endolimpro/protocols.dart';
import '../materials/materials_logic.dart';
import '../organizer/organizer_logic.dart';
import '../simulations/scenarios.dart';

String _d(Object? v) {
  final x = parseDate(v);
  return x == null ? '' : fmtDate(x);
}

typedef ReportBuilder = Future<List<ExportTable>> Function(EntityStore store, AppSettings s);

class ReportDef {
  const ReportDef(this.id, this.title, this.description, this.icon, this.build);
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final ReportBuilder build;
}

/// Definiciones de reportes. Todas se generan con datos locales.
final reportDefs = <ReportDef>[
  ReportDef('academic', 'Académico', 'Materias, pendientes y calificaciones', Icons.school_rounded, (store, s) async {
    final subjects = {for (final d in await store.all(T.subject)) d.id: '${d.data['name']}'};
    final tasks = (await store.all(T.task)).map(TaskItem.new).toList();
    final grades = await store.all(T.grade);
    return [
      ExportTable(title: 'Pendientes', headers: ['Título', 'Tipo', 'Materia', 'Fecha límite', 'Prioridad', 'Estado'], rows: [
        for (final t in sortByUrgency(tasks))
          [t.title, taskKinds[t.kind] ?? t.kind, subjects[t.subjectId] ?? '', t.dueAt == null ? '' : fmtDateTime(t.dueAt!), priorities[t.priority] ?? '', t.done ? 'Hecho' : 'Pendiente']
      ]),
      ExportTable(title: 'Calificaciones', headers: ['Materia', 'Evaluación', 'Calificación', 'Peso %'], rows: [
        for (final g in grades) [subjects[g.data['subjectId']] ?? '', g.data['name'], toDouble(g.data['score']), toDouble(g.data['weight'])]
      ]),
    ];
  }),
  ReportDef('instruments', 'Inventario de instrumental', 'Existencias, estado y préstamos', Icons.construction_rounded, (store, s) async {
    final inst = await store.all(T.instrument);
    final names = {for (final i in inst) i.id: '${i.data['name']}'};
    final loans = await store.all(T.loan);
    return [
      ExportTable(title: 'Instrumental', headers: ['Nombre', 'Categoría', 'Cantidad', 'Precio', 'Estado', 'Condición', 'Adquisición', 'Próx. mantenimiento'], rows: [
        for (final i in inst)
          [i.data['name'], i.data['category'], toInt(i.data['quantity']), toDouble(i.data['price']), i.data['status'], i.data['condition'], _d(i.data['acquiredAt']), _d(i.data['nextMaintenance'])]
      ]),
      ExportTable(title: 'Préstamos', headers: ['Instrumento', 'Responsable', 'Cantidad', 'Prestado', 'Devolver', 'Devuelto'], rows: [
        for (final l in loans) [names[l.data['instrumentId']] ?? '', l.data['borrower'], toInt(l.data['quantity']), _d(l.data['loanedAt']), _d(l.data['dueAt']), _d(l.data['returnedAt'])]
      ]),
    ];
  }),
  ReportDef('materials', 'Materiales y gastos', 'Stock, compras y totales mensuales', Icons.inventory_2_rounded, (store, s) async {
    final mats = (await store.all(T.material)).map(MaterialItem.new).toList();
    final ps = (await store.all(T.purchase)).map(Purchase.new).toList();
    return [
      ExportTable(title: 'Existencias', headers: ['Material', 'Categoría', 'Unidad', 'Stock', 'Mínimo', 'Costo unitario', 'Alerta'], rows: [
        for (final m in mats) [m.name, m.category, m.unit, m.stock, m.minStock, m.unitCost, m.out ? 'Agotado' : (m.low ? 'Bajo' : '')]
      ]),
      ExportTable(title: 'Compras', subtitle: 'Moneda: ${s.currency}', headers: ['Fecha', 'Descripción', 'Categoría', 'Cantidad', 'Monto', 'Tienda'], rows: [
        for (final p in ps..sort((a, b) => b.date.compareTo(a.date))) [fmtDate(p.date), p.description, p.category, p.quantity, p.amount, p.store]
      ]),
      ExportTable(title: 'Gasto mensual', headers: ['Mes', 'Total'], rows: [for (final e in monthlyTotals(ps).entries) [e.key, e.value]]),
    ];
  }),
  ReportDef('endo', 'Procedimientos ENDOLIMPRO', 'Sesiones guiadas y su modalidad', Icons.medical_services_rounded, (store, s) async {
    final ss = await store.all(T.procedureSession);
    return [
      ExportTable(title: 'Procedimientos guiados', headers: ['Inicio', 'Protocolo', 'Diente (FDI)', 'Modalidad', 'Duración', 'Estado'], rows: [
        for (final x in ss)
          [
            _d(x.data['startedAt']),
            protocolById('${x.data['protocolId']}')?.title ?? '',
            x.data['fdi'],
            procedureModes[x.data['mode']] ?? '',
            fmtDuration(toInt(x.data['elapsedSec'])),
            x.data['finishedAt'] == null ? 'En curso' : 'Completado',
          ]
      ]),
    ];
  }),
  ReportDef('evaluation', 'Simulaciones y cuestionarios', 'Puntajes, errores y tiempos', Icons.sports_esports_rounded, (store, s) async {
    final sims = await store.all(T.simulationAttempt);
    final quizzes = await store.all(T.quizAttempt);
    return [
      ExportTable(title: 'Simulaciones', headers: ['Fecha', 'Escenario', 'Nivel', 'Puntaje', 'Máximo', 'Errores', 'Tiempo'], rows: [
        for (final x in sims)
          [
            fmtDate(x.createdAt),
            scenarioById('${x.data['scenarioId']}')?.title ?? x.data['scenarioId'],
            x.data['levelLabel'],
            toInt(x.data['score']),
            toInt(x.data['maxScore']),
            toInt(x.data['errors']),
            fmtDuration(toInt(x.data['durationSec'])),
          ]
      ]),
      ExportTable(title: 'Cuestionarios', headers: ['Fecha', 'Tema', 'Aciertos', 'Total', 'Tiempo'], rows: [
        for (final x in quizzes) [fmtDate(x.createdAt), x.data['title'], toInt(x.data['score']), toInt(x.data['total']), fmtDuration(toInt(x.data['durationSec']))]
      ]),
    ];
  }),
  ReportDef('safety', 'Checklists y bioseguridad', 'Checklists, ciclos de esterilización e incidentes', Icons.health_and_safety_rounded, (store, s) async {
    final runs = await store.all(T.checklistRun);
    final logs = await store.all(T.sterilization);
    final inc = await store.all(T.incident);
    return [
      ExportTable(title: 'Checklists', headers: ['Fecha', 'Checklist', 'Etiqueta', 'Marcados', 'Completado'], rows: [
        for (final r in runs)
          [fmtDate(r.createdAt), r.data['title'], r.data['label'], ((r.data['state'] as Map?) ?? const {}).values.where((v) => v == true).length, _d(r.data['completedAt'])]
      ]),
      ExportTable(title: 'Esterilización', headers: ['Fecha', 'Método', 'Carga', 'Indicador químico', 'Indicador biológico', 'Operador'], rows: [
        for (final l in logs) [_d(l.data['date']), l.data['method'], l.data['load'], l.data['chemical'], l.data['biological'], l.data['operator']]
      ]),
      ExportTable(title: 'Incidentes', headers: ['Fecha', 'Tipo', 'Gravedad', 'Descripción', 'Acciones'], rows: [
        for (final i in inc) [_d(i.data['date']), i.data['kind'], i.data['severity'], i.data['description'], i.data['actions']]
      ]),
    ];
  }),
  ReportDef('clinical', 'Registros clínicos académicos', 'Resumen anónimo (sin datos identificables)', Icons.folder_shared_rounded, (store, s) async {
    final recs = await store.all(T.clinicalRecord);
    final sessions = await store.all(T.recordSession);
    return [
      ExportTable(title: 'Expedientes (anónimos)', headers: ['Código', 'Rango de edad', 'Motivo', 'Supervisor', 'Consentimiento', 'Sesiones'], rows: [
        for (final r in recs)
          [r.data['anonCode'], r.data['ageRange'], r.data['reason'], r.data['supervisor'], r.data['consent'] == true ? 'Sí' : 'No', sessions.where((x) => x.data['recordId'] == r.id).length]
      ]),
    ];
  }),
  ReportDef('focus', 'Estudio enfocado', 'Sesiones Pomodoro, estudio y práctica', Icons.timer_rounded, (store, s) async {
    final f = await store.all(T.focusSession);
    return [
      ExportTable(title: 'Sesiones de enfoque', headers: ['Inicio', 'Modo', 'Minutos', 'Completada'], rows: [
        for (final x in f) [_d(x.data['startedAt']), x.data['kind'], toInt(x.data['durationSec']) ~/ 60, x.data['completed'] == true ? 'Sí' : 'No']
      ]),
    ];
  }),
];

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  String? _busy;

  Future<void> _export(ReportDef r, String fmt) async {
    setState(() => _busy = r.id);
    try {
      final s = ref.read(settingsProvider);
      final tables = await r.build(ref.read(storeProvider), s);
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      final name = 'hada_${r.id}_$stamp.$fmt';
      final author = [s.userName, s.university].where((e) => e.isNotEmpty).join(' · ');
      final bytes = switch (fmt) {
        'pdf' => await toPdf(tables, docTitle: 'Reporte: ${r.title}', author: author.isEmpty ? null : author),
        'xlsx' => toXlsx(tables),
        _ => toCsv(tables.first),
      };
      if (!mounted) return;
      final ok = await saveOrShare(context, bytes, name);
      if (mounted && ok) toast(context, 'Reporte $name generado');
    } catch (e) {
      if (mounted) toast(context, 'No se pudo generar: $e');
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Reportes')),
      body: PageBody(children: [
        const Text('Genera reportes con tus datos locales en PDF, Excel o CSV (el CSV incluye la primera tabla del reporte).'),
        const SizedBox(height: 12),
        for (final r in reportDefs)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              leading: CircleAvatar(backgroundColor: HadaColors.blue.withValues(alpha: 0.12), child: Icon(r.icon, color: HadaColors.blue)),
              title: Text(r.title),
              subtitle: Text(r.description),
              trailing: _busy == r.id
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                  : Wrap(children: [
                      IconButton(tooltip: 'PDF', onPressed: _busy != null ? null : () => _export(r, 'pdf'), icon: const Icon(Icons.picture_as_pdf_rounded)),
                      IconButton(tooltip: 'Excel', onPressed: _busy != null ? null : () => _export(r, 'xlsx'), icon: const Icon(Icons.grid_on_rounded)),
                      IconButton(tooltip: 'CSV', onPressed: _busy != null ? null : () => _export(r, 'csv'), icon: const Icon(Icons.table_rows_rounded)),
                    ]),
            ),
          ),
      ]),
    );
  }
}
