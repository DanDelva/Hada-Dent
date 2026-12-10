import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/content/teeth.dart';
import '../../core/providers.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';
import 'atlas_stage.dart';
import 'engine/materials.dart';
import 'engine/mesh.dart';
import 'engine/model_import.dart';
import 'engine/renderer.dart';
import 'models/procedures.dart';
import 'models/tissue_info.dart';
import 'models/tooth_model.dart';

const atlasDisclaimer =
    'Modelos esquemáticos construidos con medidas promedio (Wheeler) y la configuración de conductos más '
    'frecuente (Vertucci). Sirven para estudiar; la anatomía real varía y cada caso se confirma clínica y '
    'radiográficamente bajo supervisión docente.';

/// Tamaño máximo de un archivo STL/OBJ importado.
const maxModelBytes = 60 * 1024 * 1024;

/// Pantalla principal del Atlas 3D.
class AtlasHubScreen extends ConsumerWidget {
  const AtlasHubScreen({super.key});

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['stl', 'obj', 'glb', 'gltf']);
    if (f == null) return;
    final bytes = await f.xFile.readAsBytes();
    if (!context.mounted) return;
    if (bytes.length > maxModelBytes) return toast(context, 'El archivo supera 60 MB.');
    try {
      final id = await importModel3d(ref, f.name, bytes);
      if (context.mounted) context.push('/learn/atlas3d/model/$id');
    } on ModelImportException catch (e) {
      if (context.mounted) toast(context, e.message);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = Theme.of(context).textTheme;
    final models = ref.watch(docsProvider(T.model3d)).value ?? [];
    return Scaffold(
      appBar: AppBar(title: const Text('Atlas 3D')),
      body: PageBody(
        children: [
          Text('Explora dientes por capas, haz cortes y sigue tratamientos paso a paso.', style: t.bodyMedium),
          const SizedBox(height: 12),
          const DisclaimerBanner(atlasDisclaimer),
          const SectionTitle('Anatomía'),
          const ResponsiveGrid(
            children: [
              ModuleTile(
                title: 'Dientes permanentes en 3D',
                subtitle: '32 piezas FDI: esmalte, dentina, pulpa, conductos, cemento, ligamento, hueso y encía',
                icon: Icons.view_in_ar_rounded,
                route: '/learn/atlas3d/tooth/36',
                color: HadaColors.teal,
              ),
            ],
          ),
          const SectionTitle('Procesos y tratamientos'),
          ResponsiveGrid(
            children: [
              for (final topic in atlasTopics)
                ModuleTile(
                  title: topic.title,
                  subtitle: topic.subtitle,
                  icon: topic.icon,
                  route: '/learn/atlas3d/topic/${topic.id}',
                  color: topic.color,
                ),
            ],
          ),
          SectionTitle(
            'Tus modelos 3D',
            trailing: TextButton.icon(
              onPressed: () => _import(context, ref),
              icon: const Icon(Icons.upload_file_rounded),
              label: const Text('Importar'),
            ),
          ),
          if (models.isEmpty)
            Text(
              'Importa escaneos o modelos (.stl, .obj, .glb o .gltf) de tu computadora o teléfono. Se guardan solo en este '
              'dispositivo y no se sincronizan. Si son de pacientes, usa archivos anonimizados y con consentimiento.',
              style: t.bodySmall,
            ),
          for (final d in models)
            Card(
              child: ListTile(
                leading: const Icon(Icons.view_in_ar_rounded),
                title: Text('${d.data['name']}'),
                subtitle: Text('${d.data['triangles']} triángulos'),
                onTap: () => context.push('/learn/atlas3d/model/${d.id}'),
                trailing: IconButton(
                  tooltip: 'Eliminar',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Eliminar modelo'),
                        content: Text('¿Eliminar «${d.data['name']}» de este dispositivo?'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Eliminar')),
                        ],
                      ),
                    );
                    if (ok != true) return;
                    await ref.read(storeProvider).delete(d.id);
                    if (d.data['blobId'] != null) await ref.read(blobStoreProvider).delete('${d.data['blobId']}');
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Convierte, simplifica y guarda un modelo importado. Devuelve el id del documento.
Future<String> importModel3d(WidgetRef ref, String name, Uint8List bytes) async {
  final stl = await compute(_convert, (name, bytes));
  final blob = await ref.read(blobStoreProvider).save(stl, mime: 'model/stl', name: name);
  final doc = await ref.read(storeProvider).put(T.model3d, {
    'name': name,
    'blobId': blob,
    'triangles': (stl.length - 84) ~/ 50,
    'originalBytes': bytes.length,
  });
  return doc.id;
}

Uint8List _convert((String, Uint8List) a) => encodeStl(parseModel(a.$1, a.$2));

// ------------------------------------------------------------------ dientes

final _sceneCache = <int, Scene3D>{};

Scene3D toothScene(int fdi) {
  final s = _sceneCache[fdi] ??= ToothModel(fdi).anatomyScene();
  if (_sceneCache.length > 8) _sceneCache.remove(_sceneCache.keys.first);
  return s;
}

/// Visor anatómico de las 32 piezas permanentes.
class ToothAtlasScreen extends StatefulWidget {
  const ToothAtlasScreen({super.key, required this.fdi});
  final int fdi;
  @override
  State<ToothAtlasScreen> createState() => _ToothAtlasScreenState();
}

class _ToothAtlasScreenState extends State<ToothAtlasScreen> {
  late int _fdi = _valid(widget.fdi);

  static int _valid(int f) => teethByFdi[f] != null && f < 50 ? f : 36;

  @override
  void didUpdateWidget(covariant ToothAtlasScreen old) {
    super.didUpdateWidget(old);
    if (old.fdi != widget.fdi) _fdi = _valid(widget.fdi);
  }

  @override
  Widget build(BuildContext context) {
    final info = teethByFdi[_fdi]!;
    final t = Theme.of(context).textTheme;
    final scene = toothScene(_fdi);
    Widget row(List<int> teeth) => Row(
      children: [
        for (final f in teeth)
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: ChoiceChip(
              visualDensity: VisualDensity.compact,
              label: Text('$f'),
              selected: f == _fdi,
              onSelected: (_) => setState(() => _fdi = f),
            ),
          ),
      ],
    );
    return Scaffold(
      appBar: AppBar(title: Text('Pieza $_fdi en 3D')),
      body: AtlasStage(
        scene: scene,
        keepCut: true,
        presets: toothViewPresets(upper: info.upper, mesialSign: info.right ? -1 : 1),
        suggestedView: info.upper ? (0.35, -0.18) : null,
        detailFor: (layer) => tissueDetail(layer, tooth: ToothModel(_fdi)),
        header: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [row(permanentUpperRow), const SizedBox(height: 4), row(permanentLowerRow)],
            ),
          ),
          const SizedBox(height: 10),
          Text(info.fullName, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          Text('${info.arch} · cuadrante ${info.quadrant} · FDI $_fdi', style: t.bodySmall),
          const SizedBox(height: 6),
          Text('Raíces: ${info.roots}', style: t.bodyMedium),
          Text('Conductos: ${info.canals}', style: t.bodyMedium),
          if (info.crownMm != null && info.rootMm != null)
            Text('Corona ≈ ${info.crownMm} mm · raíz ≈ ${info.rootMm} mm (promedios de Wheeler)', style: t.bodySmall),
        ],
        footer: [
          const SizedBox(height: 8),
          for (final n in info.notes) Text('• $n', style: t.bodySmall),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: () => context.push('/learn/anatomy/$_fdi'),
              icon: const Icon(Icons.menu_book_rounded),
              label: const Text('Ficha anatómica completa'),
            ),
          ),
          const DisclaimerBanner(atlasDisclaimer),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ procesos

/// Proceso o tratamiento paso a paso.
class TopicScreen extends StatefulWidget {
  const TopicScreen({super.key, required this.topicId});
  final String topicId;
  @override
  State<TopicScreen> createState() => _TopicScreenState();
}

class _TopicScreenState extends State<TopicScreen> {
  late final AtlasTopic? _topic = topicById(widget.topicId);
  late final List<AtlasStep> _steps = _topic?.steps() ?? const [];
  final _scenes = <int, Scene3D>{};
  int _i = 0;

  Scene3D _scene(int i) => _scenes[i] ??= _steps[i].build();

  void _go(int i) => setState(() => _i = i.clamp(0, _steps.length - 1));

  @override
  Widget build(BuildContext context) {
    final topic = _topic;
    if (topic == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(icon: Icons.error_outline, title: 'Tema no encontrado'),
      );
    }
    final t = Theme.of(context).textTheme;
    final step = _steps[_i];
    final info = teethByFdi[topic.fdi]!;
    return Scaffold(
      appBar: AppBar(title: Text(topic.title)),
      body: AtlasStage(
        scene: _scene(_i),
        suggestedCut: step.cut,
        suggestedView: step.view ?? (0.35, 0.18),
        presets: toothViewPresets(upper: info.upper, mesialSign: info.right ? -1 : 1),
        detailFor: (layer) => tissueDetail(layer, tooth: ToothModel(topic.fdi)),
        overlay: Row(
          children: [
            IconButton.filled(
              tooltip: 'Paso anterior',
              onPressed: _i == 0 ? null : () => _go(_i - 1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Expanded(
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black.withValues(alpha: 0.45), borderRadius: BorderRadius.circular(20)),
                  child: Text(
                    'Paso ${_i + 1} de ${_steps.length}',
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
            IconButton.filled(
              tooltip: 'Paso siguiente',
              onPressed: _i == _steps.length - 1 ? null : () => _go(_i + 1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ),
        header: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (var k = 0; k < _steps.length; k++)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text('${k + 1}. ${_steps[k].title}'), selected: k == _i, onSelected: (_) => _go(k)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          Text(step.title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(step.body, style: t.bodyMedium?.copyWith(height: 1.45)),
          if (step.cut != null)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Este paso se muestra con un corte para ver el interior; puedes quitarlo abajo.', style: t.bodySmall),
            ),
        ],
        footer: [
          const SectionTitle('Referencias'),
          for (final r in topic.references)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text('• $r', style: t.bodySmall),
            ),
          const SizedBox(height: 8),
          const DisclaimerBanner(atlasDisclaimer),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ modelos importados

const _modelLayers = [LayerDef('model', 'Modelo', Color(0xFFEDE6D6))];

/// Visor de un modelo STL/OBJ importado.
class ModelViewerScreen extends ConsumerStatefulWidget {
  const ModelViewerScreen({super.key, required this.id});
  final String id;
  @override
  ConsumerState<ModelViewerScreen> createState() => _ModelViewerScreenState();
}

class _ModelViewerScreenState extends ConsumerState<ModelViewerScreen> {
  Future<Scene3D>? _future;
  String _name = 'Modelo 3D';

  Future<Scene3D> _load() async {
    final doc = await ref.read(storeProvider).get(widget.id);
    if (doc == null) throw ModelImportException('El modelo ya no existe.');
    _name = '${doc.data['name']}';
    final blob = await ref.read(blobStoreProvider).get('${doc.data['blobId']}');
    if (blob == null) throw ModelImportException('No se encontró el archivo del modelo.');
    final (mesh, colors) = await compute(_parseStored, blob.bytes);
    return Scene3D(
      parts: [ScenePart('model', mesh, _modelLayers.first.color, surface: Surface.composite, colors: colors)],
      layers: _modelLayers,
      frameExclude: const {},
    );
  }

  @override
  Widget build(BuildContext context) {
    _future ??= _load();
    return FutureBuilder<Scene3D>(
      future: _future,
      builder: (context, snap) {
        final Widget body;
        if (snap.hasError) {
          body = EmptyState(icon: Icons.error_outline, title: 'No se pudo abrir', message: '${snap.error}');
        } else if (!snap.hasData) {
          body = const Center(child: CircularProgressIndicator());
        } else {
          final t = Theme.of(context).textTheme;
          body = AtlasStage(
            scene: snap.data!,
            cutNames: const ['Eje X', 'Eje Y', 'Eje Z'],
            header: [
              Text(_name, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
              Text('${snap.data!.parts.first.mesh.triangleCount} triángulos · guardado solo en este dispositivo', style: t.bodySmall),
            ],
          );
        }
        return Scaffold(
          appBar: AppBar(title: Text(_name)),
          body: body,
        );
      },
    );
  }
}

/// Lee el modelo guardado y calcula su sombreado de pliegues (oclusión ambiental).
(Mesh, Float32List) _parseStored(Uint8List bytes) {
  final mesh = parseModel('modelo.stl', bytes);
  final base = rgbOf(_modelLayers.first.color.toARGB32());
  return (mesh, shadeCavities(mesh, paintVertices(mesh, (x, y, z) => base), strength: 0.5));
}
