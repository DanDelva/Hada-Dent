import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/glass.dart';
import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';

const rxKinds = {'periapical': 'Periapical', 'bitewing': 'Aleta de mordida', 'panoramic': 'Panorámica', 'occlusal': 'Oclusal', 'cbct': 'Corte CBCT'};

const commonStructures = [
  'Esmalte', 'Dentina', 'Cámara pulpar', 'Conducto radicular', 'Lámina dura', 'Espacio del ligamento periodontal',
  'Hueso alveolar', 'Seno maxilar', 'Conducto mandibular', 'Agujero mentoniano', 'Restauración', 'Caries', 'Radiolucidez periapical',
];

class RadiologyScreen extends ConsumerWidget {
  const RadiologyScreen({super.key});

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    final blob = await pickImageBlob(context, ref);
    if (blob == null || !context.mounted) return;
    final title = TextEditingController();
    var kind = 'periapical';
    String? recordId;
    final records = ref.read(docsProvider(T.clinicalRecord)).value ?? [];
    await showFormSheet(context, title: 'Nueva radiografía', builder: (c) {
      return StatefulBuilder(builder: (c, set) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ClipRRect(borderRadius: BorderRadius.circular(12), child: BlobImage(blob, height: 160, fit: BoxFit.contain)),
          const SizedBox(height: 12),
          TextField(controller: title, decoration: const InputDecoration(labelText: 'Título / caso educativo')),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: kind,
            decoration: const InputDecoration(labelText: 'Tipo'),
            items: [for (final k in rxKinds.entries) DropdownMenuItem(value: k.key, child: Text(k.value))],
            onChanged: (v) => kind = v ?? kind,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: null,
            decoration: const InputDecoration(labelText: 'Vincular a expediente (opcional)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Caso educativo (sin expediente)')),
              for (final r in records) DropdownMenuItem(value: r.id, child: Text('${r.data['anonCode']}')),
            ],
            onChanged: (v) => recordId = v,
          ),
          const SizedBox(height: 8),
          const Text('Usa solo imágenes autorizadas y sin datos identificables del paciente.'),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              final doc = await ref.read(storeProvider).put(T.radiograph, {
                'title': title.text.trim().isEmpty ? 'Radiografía ${fmtDate(DateTime.now())}' : title.text.trim(),
                'kind': kind,
                'blob': blob,
                'recordId': recordId,
                'annotations': <dynamic>[],
                'notes': '',
              });
              if (c.mounted) Navigator.pop(c);
              if (context.mounted) context.push('/clinic/radiology/${doc.id}');
            },
            child: const Text('Guardar'),
          ),
        ]);
      });
    });
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final list = ref.watch(docsProvider(T.radiograph)).value ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Radiología educativa'),
        actions: [
          if (list.length >= 2)
            IconButton(tooltip: 'Comparar', icon: const Icon(Icons.compare_rounded), onPressed: () => _compare(context, list)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(context, ref), icon: const Icon(Icons.add_photo_alternate_rounded), label: const Text('Importar')),
      body: PageBody(children: [
        const DisclaimerBanner('Herramienta educativa. La identificación de estructuras (manual o asistida por IA) no sustituye la '
            'interpretación de un profesional. Formatos: JPG/PNG (los DICOM deben exportarse a imagen).'),
        const SizedBox(height: 12),
        if (list.isEmpty)
          EmptyState(
            icon: Icons.image_search_rounded,
            title: 'Biblioteca vacía',
            message: 'Importa radiografías autorizadas, anota estructuras y conviértelas en cuestionarios de identificación.',
            action: FilledButton.icon(onPressed: () => _add(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Importar')),
          ),
        ResponsiveGrid(minItemWidth: 200, children: [
          for (final r in list)
            Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: () => context.push('/clinic/radiology/${r.id}'),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  AspectRatio(aspectRatio: 4 / 3, child: ColoredBox(color: Colors.black, child: BlobImage(r.data['blob'] as String?, fit: BoxFit.contain))),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${r.data['title']}', style: const TextStyle(fontWeight: FontWeight.w700), maxLines: 1, overflow: TextOverflow.ellipsis),
                      Text('${rxKinds[r.data['kind']]} · ${((r.data['annotations'] as List?) ?? []).length} anotaciones',
                          style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
                ]),
              ),
            ),
        ]),
      ]),
    );
  }

  void _compare(BuildContext context, List<Doc> list) {
    String a = list[0].id, b = list[1].id;
    showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => Dialog.fullscreen(
          child: GlassBackdrop(child: Scaffold(
            appBar: AppBar(title: const Text('Comparar radiografías'), leading: IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(c))),
            body: LayoutBuilder(builder: (context, cons) {
              final horizontal = cons.maxWidth > 700;
              Widget pane(String id, ValueChanged<String> on) => Expanded(
                    child: Column(children: [
                      DropdownButton<String>(
                        value: id,
                        isExpanded: true,
                        items: [for (final r in list) DropdownMenuItem(value: r.id, child: Text('${r.data['title']}'))],
                        onChanged: (v) => set(() => on(v!)),
                      ),
                      Expanded(
                        child: ColoredBox(
                          color: Colors.black,
                          child: InteractiveViewer(
                            maxScale: 8,
                            child: Center(child: BlobImage(list.firstWhere((r) => r.id == id).data['blob'] as String?, fit: BoxFit.contain)),
                          ),
                        ),
                      ),
                    ]),
                  );
              final children = [pane(a, (v) => a = v), const SizedBox(width: 8, height: 8), pane(b, (v) => b = v)];
              return Padding(padding: const EdgeInsets.all(8), child: horizontal ? Row(children: children) : Column(children: children));
            }),
          )),
        ),
      ),
    );
  }
}

class RadiographScreen extends ConsumerStatefulWidget {
  const RadiographScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<RadiographScreen> createState() => _RadiographScreenState();
}

class _RadiographScreenState extends ConsumerState<RadiographScreen> {
  bool _annotate = false;
  bool _quiz = false;
  bool _showLabels = true;
  int _quizIndex = 0;
  int _quizHits = 0;
  String? _quizFeedback;
  double _brightness = 0;
  double _contrast = 1;
  bool _invert = false;
  final _tc = TransformationController();

  List<Map<String, dynamic>> _ann(Doc d) => ((d.data['annotations'] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();

  Future<void> _addAnnotation(Doc doc, Offset rel) async {
    final label = await showDialog<String>(
      context: context,
      builder: (c) {
        final ctl = TextEditingController();
        return AlertDialog(
          title: const Text('Estructura'),
          content: Column(mainAxisSize: MainAxisSize.min, children: [
            Autocomplete<String>(
              optionsBuilder: (v) => commonStructures.where((s) => s.toLowerCase().contains(v.text.toLowerCase())),
              onSelected: (v) => ctl.text = v,
              fieldViewBuilder: (c, t, f, s) {
                t.addListener(() => ctl.text = t.text);
                return TextField(controller: t, focusNode: f, autofocus: true, decoration: const InputDecoration(hintText: 'p. ej. Lámina dura'));
              },
            ),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.pop(c, ctl.text.trim()), child: const Text('Agregar')),
          ],
        );
      },
    );
    if (label == null || label.isEmpty) return;
    await ref.read(storeProvider).put(T.radiograph, {
      ...doc.data,
      'annotations': [..._ann(doc), {'x': rel.dx, 'y': rel.dy, 'label': label}],
    }, id: doc.id);
  }

  void _quizTap(Doc doc, Offset rel) {
    final anns = _ann(doc);
    if (_quizIndex >= anns.length) return;
    final target = anns[_quizIndex];
    final d = sqrt(pow(toDouble(target['x']) - rel.dx, 2) + pow(toDouble(target['y']) - rel.dy, 2));
    final ok = d < 0.07;
    setState(() {
      if (ok) _quizHits++;
      _quizFeedback = ok ? '✔ Correcto: ${target['label']}' : '✘ No. ${target['label']} estaba marcada en otra zona.';
      _quizIndex++;
    });
    if (_quizIndex >= anns.length) {
      awardXp(ref.read(storeProvider), 'radiology_quiz', 5 + _quizHits * 2, note: '${doc.data['title']}');
      ref.read(storeProvider).put(T.quizAttempt, {
        'title': 'Radiología: ${doc.data['title']}',
        'score': _quizHits,
        'total': anns.length,
        'durationSec': 0,
      });
    }
  }

  List<double> get _matrix {
    final c = _contrast, b = _brightness * 255;
    final t = (1 - c) * 128 + b;
    final base = [c, 0.0, 0.0, 0.0, t, 0.0, c, 0.0, 0.0, t, 0.0, 0.0, c, 0.0, t, 0.0, 0.0, 0.0, 1.0, 0.0];
    if (!_invert) return base;
    return [-c, 0, 0, 0, 255 - t, 0, -c, 0, 0, 255 - t, 0, 0, -c, 0, 255 - t, 0, 0, 0, 1, 0];
  }

  @override
  Widget build(BuildContext context) {
    final doc = ref.watch(docProvider(widget.id)).value;
    if (doc == null) return Scaffold(appBar: AppBar(), body: const Center(child: CircularProgressIndicator()));
    final anns = _ann(doc);
    return Scaffold(
      appBar: AppBar(
        title: Text('${doc.data['title']}'),
        actions: [
          IconButton(
            tooltip: 'Eliminar',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () async {
              if (!await confirm(context, '¿Eliminar radiografía?')) return;
              await ref.read(storeProvider).delete(doc.id);
              if (doc.data['blob'] != null) await ref.read(blobStoreProvider).delete('${doc.data['blob']}');
              if (context.mounted) context.pop();
            },
          ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: ColoredBox(
            color: Colors.black,
            child: LayoutBuilder(builder: (context, c) {
              return InteractiveViewer(
                transformationController: _tc,
                maxScale: 10,
                child: SizedBox(
                  width: c.maxWidth,
                  height: c.maxHeight,
                  child: GestureDetector(
                    onTapUp: (d) {
                      final rel = Offset(d.localPosition.dx / c.maxWidth, d.localPosition.dy / c.maxHeight);
                      if (_annotate) _addAnnotation(doc, rel);
                      if (_quiz) _quizTap(doc, rel);
                    },
                    child: Stack(children: [
                      Positioned.fill(
                        child: ColorFiltered(
                          colorFilter: ColorFilter.matrix(_matrix),
                          child: BlobImage(doc.data['blob'] as String?, fit: BoxFit.fill),
                        ),
                      ),
                      if (!_quiz && _showLabels)
                        for (final a in anns)
                          Positioned(
                            left: toDouble(a['x']) * c.maxWidth - 6,
                            top: toDouble(a['y']) * c.maxHeight - 6,
                            child: Row(children: [
                              Container(width: 12, height: 12, decoration: const BoxDecoration(color: HadaColors.amber, shape: BoxShape.circle)),
                              const SizedBox(width: 4),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                color: Colors.black54,
                                child: Text('${a['label']}', style: const TextStyle(color: Colors.white, fontSize: 11)),
                              ),
                            ]),
                          ),
                    ]),
                  ),
                ),
              );
            }),
          ),
        ),
        Material(
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                if (_quiz)
                  Text(
                    _quizIndex < anns.length
                        ? 'Toca: ${anns[_quizIndex]['label']}  (${_quizIndex + 1}/${anns.length})${_quizFeedback == null ? '' : '\n$_quizFeedback'}'
                        : 'Resultado: $_quizHits/${anns.length}. ${_quizFeedback ?? ''}',
                    textAlign: TextAlign.center,
                  ),
                if (_annotate) const Text('Modo anotación: toca la imagen para marcar una estructura.'),
                Row(children: [
                  const Icon(Icons.brightness_6_rounded, size: 18),
                  Expanded(child: Slider(value: _brightness, min: -0.5, max: 0.5, onChanged: (v) => setState(() => _brightness = v))),
                  const Icon(Icons.contrast_rounded, size: 18),
                  Expanded(child: Slider(value: _contrast, min: 0.5, max: 2.5, onChanged: (v) => setState(() => _contrast = v))),
                ]),
                Wrap(spacing: 6, runSpacing: 6, alignment: WrapAlignment.center, children: [
                  FilterChip(label: const Text('Anotar'), selected: _annotate, onSelected: (v) => setState(() {
                        _annotate = v;
                        if (v) _quiz = false;
                      })),
                  FilterChip(label: const Text('Etiquetas'), selected: _showLabels, onSelected: (v) => setState(() => _showLabels = v)),
                  FilterChip(label: const Text('Invertir'), selected: _invert, onSelected: (v) => setState(() => _invert = v)),
                  ActionChip(label: const Text('Restablecer'), onPressed: () => setState(() {
                        _tc.value = Matrix4.identity();
                        _brightness = 0;
                        _contrast = 1;
                        _invert = false;
                      })),
                  ActionChip(
                    avatar: const Icon(Icons.quiz_rounded, size: 18),
                    label: Text(_quiz ? 'Salir del cuestionario' : 'Cuestionario'),
                    onPressed: anns.isEmpty
                        ? () => toast(context, 'Primero anota estructuras para crear el cuestionario')
                        : () => setState(() {
                              _quiz = !_quiz;
                              _annotate = false;
                              _quizIndex = 0;
                              _quizHits = 0;
                              _quizFeedback = null;
                            }),
                  ),
                  if (anns.isNotEmpty && !_quiz)
                    ActionChip(
                      label: const Text('Borrar última anotación'),
                      onPressed: () => ref.read(storeProvider).put(T.radiograph, {...doc.data, 'annotations': anns.sublist(0, anns.length - 1)}, id: doc.id),
                    ),
                ]),
              ]),
            ),
          ),
        ),
      ]),
    );
  }
}
