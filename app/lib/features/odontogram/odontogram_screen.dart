import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/content/teeth.dart';
import '../../core/db/entity_store.dart';
import '../../core/export/exporters.dart';
import '../../core/providers.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';
import 'odontogram_logic.dart';

class OdontogramListScreen extends ConsumerWidget {
  const OdontogramListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(docsProvider(T.odontogram)).value ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Odontogramas')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => createOdontogram(context, ref),
        icon: const Icon(Icons.add_rounded),
        label: const Text('Nuevo'),
      ),
      body: PageBody(children: [
        const DisclaimerBanner('Usa códigos anonimizados para identificar pacientes en actividades académicas.'),
        const SizedBox(height: 8),
        if (list.isEmpty)
          EmptyState(
            icon: Icons.grid_view_rounded,
            title: 'Sin odontogramas',
            message: 'Crea un odontograma de práctica o vincúlalo a un expediente académico.',
            action: FilledButton.icon(onPressed: () => createOdontogram(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Crear')),
          ),
        for (final o in list)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                onTap: () => context.push('/clinic/odontogram/${o.id}'),
                leading: const Icon(Icons.grid_view_rounded, color: HadaColors.blue),
                title: Text('${o.data['label']}'),
                subtitle: Text('${_dentitionLabel('${o.data['dentition']}')} · '
                    '${OdontogramState.fromJson(o.data['teeth']).findings().length} piezas con hallazgos · ${fmtDate(o.updatedAt)}'),
                trailing: const Icon(Icons.chevron_right_rounded),
              ),
            ),
          ),
      ]),
    );
  }
}

String _dentitionLabel(String d) => switch (d) { 'primary' => 'Temporal', 'mixed' => 'Mixta', _ => 'Permanente' };

Future<Doc?> createOdontogram(BuildContext context, WidgetRef ref, {String? recordId, String? label}) async {
  final name = TextEditingController(text: label ?? '');
  var dentition = 'permanent';
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Nuevo odontograma'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Etiqueta (código anonimizado o práctica)')),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: const [
              ButtonSegment(value: 'permanent', label: Text('Permanente')),
              ButtonSegment(value: 'primary', label: Text('Temporal')),
              ButtonSegment(value: 'mixed', label: Text('Mixta')),
            ],
            selected: {dentition},
            onSelectionChanged: (s) => set(() => dentition = s.first),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Crear')),
        ],
      ),
    ),
  );
  if (ok != true) return null;
  final doc = await ref.read(storeProvider).put(T.odontogram, {
    'label': name.text.trim().isEmpty ? 'Odontograma ${fmtDate(DateTime.now())}' : name.text.trim(),
    'dentition': dentition,
    'recordId': recordId,
    'teeth': <String, dynamic>{},
    'history': <dynamic>[],
  });
  if (context.mounted) context.push('/clinic/odontogram/${doc.id}');
  return doc;
}

class OdontogramScreen extends ConsumerStatefulWidget {
  const OdontogramScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<OdontogramScreen> createState() => _OdontogramScreenState();
}

class _OdontogramScreenState extends ConsumerState<OdontogramScreen> {
  String _tool = surfaceConditions.first.id;

  Future<void> _update(Doc doc, OdontogramState next, String change) async {
    final hist = [...((doc.data['history'] as List?) ?? const [])];
    hist.add({'at': DateTime.now().toUtc().toIso8601String(), 'change': change});
    await ref.read(storeProvider).put(T.odontogram, {
      ...doc.data,
      'teeth': next.toJson(),
      'history': hist.length > 300 ? hist.sublist(hist.length - 300) : hist,
    }, id: doc.id);
  }

  @override
  Widget build(BuildContext context) {
    final doc = ref.watch(docProvider(widget.id)).value;
    if (doc == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final state = OdontogramState.fromJson(doc.data['teeth']);
    final dentition = '${doc.data['dentition']}';
    final rows = <List<int>>[
      if (dentition != 'primary') permanentUpperRow,
      if (dentition != 'permanent') primaryUpperRow,
      if (dentition != 'permanent') primaryLowerRow,
      if (dentition != 'primary') permanentLowerRow,
    ];
    final findings = state.findings();
    final history = ((doc.data['history'] as List?) ?? const []).reversed.take(15).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text('${doc.data['label']}'),
        actions: [
          IconButton(
            tooltip: 'Exportar PDF',
            icon: const Icon(Icons.picture_as_pdf_rounded),
            onPressed: () async {
              final bytes = await toPdf([
                ExportTable(
                  title: 'Odontograma: ${doc.data['label']}',
                  subtitle: 'Dentición ${_dentitionLabel(dentition)} · nomenclatura FDI · ${fmtDate(DateTime.now())}',
                  headers: ['Pieza / hallazgos'],
                  rows: [for (final f in findings) [f]],
                ),
              ], docTitle: 'Odontograma');
              if (context.mounted) await saveOrShare(context, bytes, 'odontograma.pdf');
            },
          ),
        ],
      ),
      body: PageBody(children: [
        Text('Herramienta', style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final c in surfaceConditions)
            ChoiceChip(
              avatar: CircleAvatar(backgroundColor: c.color, radius: 6),
              label: Text(c.label),
              selected: _tool == c.id,
              onSelected: (_) => setState(() => _tool = c.id),
            ),
        ]),
        const SizedBox(height: 6),
        Text('Toca una superficie para marcarla (tocar de nuevo la desmarca). Toca el número de la pieza para condiciones de toda la pieza y notas.',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(children: [
                for (var r = 0; r < rows.length; r++) ...[
                  if (r == rows.length ~/ 2) const SizedBox(height: 4, width: 600, child: Divider(thickness: 2)),
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < rows[r].length; i++) ...[
                      if (i == rows[r].length ~/ 2) const SizedBox(width: 10),
                      _ToothCell(
                        fdi: rows[r][i],
                        state: state,
                        onSurface: (s) {
                          final cond = conditionById(_tool)!;
                          final info = teethByFdi[rows[r][i]]!;
                          _update(doc, state.toggleSurface(rows[r][i], s, _tool),
                              '${rows[r][i]} ${surfaceName(s, posterior: info.posterior, upper: info.upper)}: ${cond.label}');
                        },
                        onTooth: () => _toothSheet(doc, state, rows[r][i]),
                      ),
                    ],
                  ]),
                ],
              ]),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 10, runSpacing: 4, children: [
          for (final c in wholeConditions)
            Row(mainAxisSize: MainAxisSize.min, children: [
              Container(width: 10, height: 10, decoration: BoxDecoration(border: Border.all(color: c.color, width: 2))),
              const SizedBox(width: 4),
              Text(c.label, style: Theme.of(context).textTheme.bodySmall),
            ]),
        ]),
        const SectionTitle('Hallazgos'),
        if (findings.isEmpty) const Text('Sin hallazgos registrados.'),
        for (final f in findings) Padding(padding: const EdgeInsets.only(bottom: 4), child: Text('• $f')),
        const SectionTitle('Historial de cambios'),
        if (history.isEmpty) const Text('Sin cambios.'),
        for (final h in history)
          Text('${parseDate((h as Map)['at']) == null ? '' : fmtDateTime(parseDate(h['at'])!)} — ${h['change']}',
              style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }

  Future<void> _toothSheet(Doc doc, OdontogramState state, int fdi) async {
    final info = teethByFdi[fdi]!;
    final notes = TextEditingController(text: state.notesOf(fdi));
    var whole = state.wholeOf(fdi);
    await showFormSheet(context, title: 'Pieza $fdi · ${info.fullName}', builder: (c) {
      return StatefulBuilder(builder: (c, set) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('${info.dentition} · ${info.roots} · ${info.canals}', style: Theme.of(c).textTheme.bodySmall),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ChoiceChip(label: const Text('Sin condición'), selected: whole == null, onSelected: (_) => set(() => whole = null)),
            for (final w in wholeConditions)
              ChoiceChip(
                avatar: CircleAvatar(backgroundColor: w.color, radius: 6),
                label: Text(w.label),
                selected: whole == w.id,
                onSelected: (_) => set(() => whole = w.id),
              ),
          ]),
          const SizedBox(height: 12),
          TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Notas / tratamiento')),
          const SizedBox(height: 12),
          Row(children: [
            TextButton.icon(
              onPressed: () {
                Navigator.pop(c);
                context.push('/learn/anatomy/$fdi');
              },
              icon: const Icon(Icons.biotech_rounded),
              label: const Text('Ver anatomía'),
            ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                var next = state.setWhole(fdi, whole).setNotes(fdi, notes.text.trim());
                await _update(doc, next, '$fdi: ${conditionById(whole)?.label ?? 'sin condición general'}'
                    '${notes.text.trim().isEmpty ? '' : ' · nota actualizada'}');
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Guardar'),
            ),
          ]),
        ]);
      });
    });
  }
}

class _ToothCell extends StatelessWidget {
  const _ToothCell({required this.fdi, required this.state, required this.onSurface, required this.onTooth});
  final int fdi;
  final OdontogramState state;
  final ValueChanged<String> onSurface;
  final VoidCallback onTooth;

  @override
  Widget build(BuildContext context) {
    final info = teethByFdi[fdi]!;
    final whole = conditionById(state.wholeOf(fdi));
    const size = 38.0;
    final label = InkWell(
      onTap: onTooth,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Text('$fdi', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: whole?.color)),
      ),
    );
    final box = GestureDetector(
      onTapUp: (d) => onSurface(surfaceAt(d.localPosition, const Size(size, size), mesialRight: info.right, upper: info.upper)),
      child: CustomPaint(
        size: const Size(size, size),
        painter: _ToothPainter(
          surfaces: state.surfacesOf(fdi),
          whole: whole,
          mesialRight: info.right,
          upper: info.upper,
          line: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.55),
          hasNotes: state.notesOf(fdi).isNotEmpty,
        ),
      ),
    );
    return Semantics(
      label: 'Pieza $fdi ${info.fullName}',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1.5),
        child: Column(children: info.upper ? [label, box] : [box, label]),
      ),
    );
  }
}

class _ToothPainter extends CustomPainter {
  _ToothPainter({
    required this.surfaces,
    required this.whole,
    required this.mesialRight,
    required this.upper,
    required this.line,
    required this.hasNotes,
  });
  final Map<String, String> surfaces;
  final Condition? whole;
  final bool mesialRight;
  final bool upper;
  final Color line;
  final bool hasNotes;

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final inner = w * 0.22;
    final c = Offset(w / 2, h / 2);
    final tl = Offset.zero, tr = Offset(w, 0), br = Offset(w, h), bl = Offset(0, h);
    final itl = c + Offset(-inner, -inner), itr = c + Offset(inner, -inner);
    final ibr = c + Offset(inner, inner), ibl = c + Offset(-inner, inner);
    Path poly(List<Offset> p) => Path()..addPolygon(p, true);
    final top = poly([tl, tr, itr, itl]);
    final bottom = poly([bl, br, ibr, ibl]);
    final left = poly([tl, itl, ibl, bl]);
    final right = poly([tr, br, ibr, itr]);
    final center = Path()..addRect(Rect.fromPoints(itl, ibr));
    final region = {
      'V': upper ? top : bottom,
      'L': upper ? bottom : top,
      'M': mesialRight ? right : left,
      'D': mesialRight ? left : right,
      'O': center,
    };
    for (final e in region.entries) {
      final cond = conditionById(surfaces[e.key]);
      if (cond != null) canvas.drawPath(e.value, Paint()..color = cond.color.withValues(alpha: 0.85));
    }
    final stroke = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final p in region.values) {
      canvas.drawPath(p, stroke);
    }
    final wc = whole;
    if (wc != null) {
      final wp = Paint()
        ..color = wc.color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3;
      switch (wc.id) {
        case 'missing' || 'extraction':
          canvas.drawLine(tl, br, wp);
          canvas.drawLine(tr, bl, wp);
        case 'crown':
          canvas.drawCircle(c, w / 2 - 1.5, wp);
        case 'endo' || 'endo_indicated':
          canvas.drawLine(Offset(w / 2, 2), Offset(w / 2, h - 2), wp);
        default:
          canvas.drawRect(Rect.fromLTWH(1.5, 1.5, w - 3, h - 3), wp);
      }
    }
    if (hasNotes) canvas.drawCircle(Offset(w - 4, 4), 3, Paint()..color = HadaColors.amber);
  }

  @override
  bool shouldRepaint(covariant _ToothPainter old) =>
      old.surfaces.toString() != surfaces.toString() || old.whole != whole || old.line != line || old.hasNotes != hasNotes;
}
