import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/export/export_button.dart';
import '../../core/export/exporters.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/widgets/common.dart';
import '../endolimpro/protocols.dart';

/// Guías educativas basadas en principios generales del CDC (2003, 2016).
/// Deben adaptarse al protocolo institucional validado.
const biosafetyGuides = <(String, IconData, List<String>)>[
  ('Precauciones estándar', Icons.shield_rounded, [
    'Tratar a todos los pacientes como potencialmente infecciosos.',
    'Higiene de manos antes y después de cada paciente y al retirar guantes.',
    'Equipo de protección personal según el procedimiento: guantes, cubrebocas, protección ocular y bata.',
    'Manejo seguro de punzocortantes: no reencapuchar con dos manos; desechar en contenedor rígido.',
    'Higiene respiratoria y etiqueta de la tos.',
  ]),
  ('Clasificación de Spaulding', Icons.category_rounded, [
    'Crítico: penetra tejido blando o hueso (p. ej. fresas quirúrgicas, limas endodónticas) → esterilización.',
    'Semicrítico: contacta mucosas sin penetrar (p. ej. espejos, condensadores) → esterilización o, si no es posible, desinfección de alto nivel.',
    'No crítico: contacta piel intacta (p. ej. cono del aparato de rayos X) → desinfección de nivel bajo o intermedio.',
  ]),
  ('Ciclo del instrumental', Icons.autorenew_rounded, [
    'Transporte en contenedor cerrado.',
    'Limpieza (manual, ultrasónica o lavadora) antes de esterilizar; sin limpieza no hay esterilización eficaz.',
    'Inspección, secado y empaquetado con indicador químico; rotular fecha y contenido.',
    'Esterilización con parámetros validados del equipo.',
    'Almacenamiento en área limpia, seca y cerrada.',
  ]),
  ('Monitoreo de la esterilización', Icons.science_rounded, [
    'Mecánico: revisar tiempo, temperatura y presión de cada ciclo.',
    'Químico: indicadores externos e internos en cada paquete.',
    'Biológico: esporas resistentes; el CDC recomienda al menos semanalmente y con cada carga que contenga implantes.',
    'Registrar cada ciclo y actuar ante un resultado positivo según protocolo.',
  ]),
  ('Prevención de contaminación cruzada', Icons.do_not_touch_rounded, [
    'Barreras en superficies de contacto clínico, cambiadas entre pacientes.',
    'Limpieza y desinfección de superficies no cubiertas.',
    'Separar zonas limpias y contaminadas.',
    'Calidad del agua de la unidad dental según indicaciones del fabricante.',
  ]),
  ('Exposición ocupacional', Icons.emergency_rounded, [
    'Lavar inmediatamente el sitio expuesto con agua y jabón; mucosas con agua abundante.',
    'Notificar de inmediato al supervisor y seguir el protocolo institucional de exposición.',
    'Registrar el incidente.',
  ]),
];

class BiosafetyScreen extends ConsumerWidget {
  const BiosafetyScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final logs = ref.watch(docsProvider(T.sterilization)).value ?? [];
    final incidents = ref.watch(docsProvider(T.incident)).value ?? [];
    return DefaultTabController(
      length: 3,
      child: Builder(builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Bioseguridad y esterilización'),
            actions: [
              ExportButton(
                fileBase: 'bioseguridad',
                tables: () => [
                  ExportTable(
                    title: 'Registro de esterilización',
                    headers: ['Fecha', 'Método', 'Carga', 'Indicador químico', 'Indicador biológico', 'Operador', 'Notas'],
                    rows: [
                      for (final l in logs)
                        [
                          fmtDateTime(parseDate(l.data['date']) ?? l.createdAt),
                          l.data['method'],
                          l.data['load'],
                          l.data['chemical'],
                          l.data['biological'],
                          l.data['operator'],
                          l.data['notes'],
                        ]
                    ],
                  ),
                  ExportTable(
                    title: 'Incidencias',
                    headers: ['Fecha', 'Tipo', 'Gravedad', 'Descripción', 'Acciones'],
                    rows: [
                      for (final i in incidents)
                        [fmtDateTime(parseDate(i.data['date']) ?? i.createdAt), i.data['kind'], i.data['severity'], i.data['description'], i.data['actions']]
                    ],
                  ),
                ],
              ),
            ],
            bottom: const TabBar(tabs: [Tab(text: 'Guías'), Tab(text: 'Esterilización'), Tab(text: 'Incidencias')]),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {
              final i = DefaultTabController.of(context).index;
              if (i == 2) {
                editIncident(context, ref);
              } else if (i == 1) {
                editSterilization(context, ref);
              } else {
                context.push('/clinic/checklists');
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Registrar'),
          ),
          body: TabBarView(children: [
            PageBody(children: [
              const DisclaimerBanner('Material educativo basado en principios del CDC. Sigue siempre los protocolos validados de tu institución.'),
              const SizedBox(height: 8),
              for (final g in biosafetyGuides)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ExpansionTile(
                    leading: Icon(g.$2, color: HadaColors.green),
                    title: Text(g.$1, style: const TextStyle(fontWeight: FontWeight.w600)),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    children: [for (final p in g.$3) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $p'))],
                  ),
                ),
              OutlinedButton.icon(
                onPressed: () => context.push('/clinic/checklists'),
                icon: const Icon(Icons.checklist_rounded),
                label: const Text('Ir a checklists (incluye ciclo de esterilización)'),
              ),
              const SectionTitle('Referencias'),
              for (final r in biosafetyReferences) Text('• $r', style: Theme.of(context).textTheme.bodySmall),
              Text('• CDC. Summary of Infection Prevention Practices in Dental Settings: Basic Expectations for Safe Care. 2016.',
                  style: Theme.of(context).textTheme.bodySmall),
            ]),
            PageBody(children: [
              const SizedBox(height: 8),
              if (logs.isEmpty)
                EmptyState(
                  icon: Icons.local_fire_department_outlined,
                  title: 'Sin ciclos registrados',
                  message: 'Registra cada ciclo con sus indicadores para tener trazabilidad del instrumental.',
                  action: FilledButton.icon(onPressed: () => editSterilization(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Ciclo')),
                ),
              for (final l in logs)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: () => editSterilization(context, ref, existing: l),
                    leading: SignalDot(l.data['biological'] == 'Positivo (falla)' || l.data['chemical'] == 'No virado' ? Signal.red : Signal.green, size: 12),
                    title: Text('${l.data['method']} · ${l.data['load']}'),
                    subtitle: Text('${fmtDateTime(parseDate(l.data['date']) ?? l.createdAt)} · químico: ${l.data['chemical']} · biológico: ${l.data['biological']}'),
                  ),
                ),
            ]),
            PageBody(children: [
              const SizedBox(height: 8),
              if (incidents.isEmpty)
                const EmptyState(icon: Icons.report_outlined, title: 'Sin incidencias', message: 'Registra exposiciones, fallas de equipo, pérdidas o daños de instrumental.'),
              for (final i in incidents)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    onTap: () => editIncident(context, ref, existing: i),
                    leading: SignalDot(switch ('${i.data['severity']}') { 'Alta' => Signal.red, 'Media' => Signal.amber, _ => Signal.green }, size: 12),
                    title: Text('${i.data['kind']}'),
                    subtitle: Text('${fmtDateTime(parseDate(i.data['date']) ?? i.createdAt)}\n${i.data['description']}'),
                    isThreeLine: true,
                  ),
                ),
            ]),
          ]),
        );
      }),
    );
  }
}

Future<void> editSterilization(BuildContext context, WidgetRef ref, {Doc? existing}) async {
  var date = parseDate(existing?.data['date']) ?? DateTime.now();
  var method = existing?.data['method'] as String? ?? 'Autoclave (vapor)';
  var chemical = existing?.data['chemical'] as String? ?? 'Virado';
  var biological = existing?.data['biological'] as String? ?? 'No aplica';
  final load = TextEditingController(text: '${existing?.data['load'] ?? ''}');
  final op = TextEditingController(text: '${existing?.data['operator'] ?? ref.read(settingsProvider).userName}');
  final notes = TextEditingController(text: '${existing?.data['notes'] ?? ''}');
  await showFormSheet(context, title: 'Ciclo de esterilización', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      Widget choice(String label, List<String> opts, String v, ValueChanged<String> on) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label),
            const SizedBox(height: 4),
            Wrap(spacing: 6, children: [for (final o in opts) ChoiceChip(label: Text(o), selected: v == o, onSelected: (_) => set(() => on(o)))]),
            const SizedBox(height: 12),
          ]);
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DateField(label: 'Fecha y hora', value: date, withTime: true, onChanged: (d) => set(() => date = d ?? date)),
        const SizedBox(height: 12),
        choice('Método', ['Autoclave (vapor)', 'Calor seco', 'Químico', 'Otro'], method, (v) => method = v),
        TextField(controller: load, decoration: const InputDecoration(labelText: 'Carga / paquetes')),
        const SizedBox(height: 12),
        choice('Indicador químico', ['Virado', 'No virado'], chemical, (v) => chemical = v),
        choice('Indicador biológico', ['No aplica', 'Negativo (correcto)', 'Positivo (falla)', 'Pendiente'], biological, (v) => biological = v),
        TextField(controller: op, decoration: const InputDecoration(labelText: 'Operador')),
        const SizedBox(height: 12),
        TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Notas')),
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
              await ref.read(storeProvider).put(T.sterilization, {
                'date': date.toUtc().toIso8601String(),
                'method': method,
                'load': load.text.trim(),
                'chemical': chemical,
                'biological': biological,
                'operator': op.text.trim(),
                'notes': notes.text.trim(),
              }, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
              if (biological == 'Positivo (falla)' && context.mounted) {
                toast(context, 'Indicador biológico positivo: notifica a tu supervisor y sigue el protocolo institucional.');
              }
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]);
    });
  });
}

Future<void> editIncident(BuildContext context, WidgetRef ref, {Doc? existing}) async {
  var date = parseDate(existing?.data['date']) ?? DateTime.now();
  var kind = existing?.data['kind'] as String? ?? 'Exposición ocupacional';
  var severity = existing?.data['severity'] as String? ?? 'Media';
  final desc = TextEditingController(text: '${existing?.data['description'] ?? ''}');
  final actions = TextEditingController(text: '${existing?.data['actions'] ?? ''}');
  await showFormSheet(context, title: 'Incidencia', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DateField(label: 'Fecha y hora', value: date, withTime: true, onChanged: (d) => set(() => date = d ?? date)),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: kind,
          decoration: const InputDecoration(labelText: 'Tipo'),
          items: [
            for (final k in ['Exposición ocupacional', 'Falla de equipo', 'Falla de esterilización', 'Instrumental dañado', 'Instrumental perdido', 'Otro'])
              DropdownMenuItem(value: k, child: Text(k)),
          ],
          onChanged: (v) => kind = v ?? kind,
        ),
        const SizedBox(height: 12),
        SegmentedButton<String>(
          segments: const [ButtonSegment(value: 'Baja', label: Text('Baja')), ButtonSegment(value: 'Media', label: Text('Media')), ButtonSegment(value: 'Alta', label: Text('Alta'))],
          selected: {severity},
          onSelectionChanged: (s) => set(() => severity = s.first),
        ),
        const SizedBox(height: 12),
        TextField(controller: desc, maxLines: 3, decoration: const InputDecoration(labelText: 'Descripción')),
        const SizedBox(height: 12),
        TextField(controller: actions, maxLines: 2, decoration: const InputDecoration(labelText: 'Acciones realizadas')),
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
              if (desc.text.trim().isEmpty) return toast(c, 'Describe la incidencia');
              await ref.read(storeProvider).put(T.incident, {
                'date': date.toUtc().toIso8601String(),
                'kind': kind,
                'severity': severity,
                'description': desc.text.trim(),
                'actions': actions.text.trim(),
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
