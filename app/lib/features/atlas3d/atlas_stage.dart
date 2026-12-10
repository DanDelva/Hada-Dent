import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'engine/renderer.dart';

/// Vista predefinida de la cámara.
class ViewPreset {
  const ViewPreset(this.label, this.yaw, this.pitch);
  final String label;
  final double yaw, pitch;
}

/// Vistas anatómicas de una pieza: [upper] (corona hacia abajo) y [mesialSign]
/// (+1 si mesial está hacia +x en la escena).
List<ViewPreset> toothViewPresets({required bool upper, required double mesialSign}) => [
      const ViewPreset('Vestibular', 0, 0),
      ViewPreset(upper ? 'Palatina' : 'Lingual', math.pi, 0),
      ViewPreset('Mesial', mesialSign * math.pi / 2, 0),
      ViewPreset('Distal', -mesialSign * math.pi / 2, 0),
      ViewPreset('Oclusal', 0, upper ? -1.45 : 1.45),
      ViewPreset('Apical', 0, upper ? 1.45 : -1.45),
      ViewPreset('3/4', 0.6, upper ? -0.35 : 0.35),
    ];

const genericViewPresets = [
  ViewPreset('Frente', 0, 0),
  ViewPreset('Atrás', math.pi, 0),
  ViewPreset('Izquierda', -math.pi / 2, 0),
  ViewPreset('Derecha', math.pi / 2, 0),
  ViewPreset('Arriba', 0, 1.45),
  ViewPreset('Abajo', 0, -1.45),
  ViewPreset('3/4', 0.6, 0.35),
];

const _cutNames = ['Vestibulolingual', 'Mesiodistal', 'Horizontal'];

/// Escenario del atlas: visor 3D con controles de vista, capas y corte, más
/// el contenido de la pantalla ([header] y [footer]) en un panel desplazable.
///
/// En pantallas angostas el visor queda arriba (fijo, para que los gestos no
/// compitan con el desplazamiento) y el panel abajo; en anchas, lado a lado.
class AtlasStage extends StatefulWidget {
  const AtlasStage({
    super.key,
    required this.scene,
    this.header = const [],
    this.footer = const [],
    this.overlay,
    this.presets = genericViewPresets,
    this.suggestedCut,
    this.suggestedView,
    this.keepCut = false,
    this.cutNames = _cutNames,
  });

  final Scene3D scene;
  final List<Widget> header;
  final List<Widget> footer;

  /// Widget sobre la parte inferior del visor (p. ej. navegación de pasos).
  final Widget? overlay;
  final List<ViewPreset> presets;
  final CutPlane? suggestedCut;
  final (double, double)? suggestedView;

  /// Conservar el corte del usuario al cambiar de escena.
  final bool keepCut;
  final List<String> cutNames;

  @override
  State<AtlasStage> createState() => _AtlasStageState();
}

class _AtlasStageState extends State<AtlasStage> {
  late final OrbitCamera _camera;
  final _layers = <String, LayerState>{};
  int? _cutAxis;
  double _offset = 0;
  double _dragOffset = 0;
  bool _flip = false;
  bool _labels = true;

  @override
  void initState() {
    super.initState();
    final v = widget.suggestedView;
    _camera = OrbitCamera(yaw: v?.$1 ?? 0.35, pitch: v?.$2 ?? 0.18);
    _syncLayers();
    _applyCut(widget.suggestedCut);
  }

  @override
  void didUpdateWidget(covariant AtlasStage old) {
    super.didUpdateWidget(old);
    if (!identical(old.scene, widget.scene)) {
      _syncLayers();
      if (!widget.keepCut) _applyCut(widget.suggestedCut);
      final v = widget.suggestedView;
      if (v != null && v != old.suggestedView) _camera.setView(v.$1, v.$2);
    }
  }

  void _applyCut(CutPlane? c) {
    _cutAxis = c?.axis;
    _offset = _dragOffset = c?.offset ?? 0;
    _flip = c?.keepPositive ?? false;
  }

  void _syncLayers() {
    final ids = {for (final l in widget.scene.layers) l.id};
    _layers.removeWhere((k, _) => !ids.contains(k));
    for (final l in widget.scene.layers) {
      _layers.putIfAbsent(l.id, () => LayerState(visible: l.visible, opacity: l.opacity));
    }
  }

  @override
  void dispose() {
    _camera.dispose();
    super.dispose();
  }

  CutPlane? get _cut => _cutAxis == null ? null : CutPlane(_cutAxis!, _offset, keepPositive: _flip);

  (double, double) _range() {
    final (cx, cy, cz, r) = widget.scene.frame();
    final c = [cx, cy, cz][_cutAxis ?? 0];
    return (c - r, c + r);
  }

  void _setLayer(String id, LayerState s) => setState(() => _layers[id] = s);

  Widget _viewer(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget roundButton(IconData icon, String tip, VoidCallback onTap, {bool on = false}) => Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: IconButton.filledTonal(
            tooltip: tip,
            isSelected: on,
            style: IconButton.styleFrom(backgroundColor: Colors.white.withValues(alpha: on ? 0.9 : 0.16)),
            icon: Icon(icon, color: on ? scheme.primary : Colors.white, size: 20),
            onPressed: onTap,
          ),
        );
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.3),
            radius: 1.1,
            colors: [Color(0xFF26354D), Color(0xFF0E1625)],
          ),
        ),
        child: Stack(children: [
          Positioned.fill(
            child: Viewer3D(
              scene: widget.scene,
              layers: Map.unmodifiable(_layers),
              camera: _camera,
              cut: _cut,
              showLabels: _labels,
              labelPadding: EdgeInsets.only(top: 44, right: 52, bottom: widget.overlay != null ? 56 : 0),
            ),
          ),
          Positioned(
            right: 8,
            top: 8,
            child: ListenableBuilder(
              listenable: _camera,
              builder: (context, _) => Column(children: [
                roundButton(Icons.label_rounded, _labels ? 'Ocultar etiquetas' : 'Mostrar etiquetas', () => setState(() => _labels = !_labels),
                    on: _labels),
                roundButton(Icons.threesixty_rounded, 'Girar automáticamente', _camera.toggleAutoRotate, on: _camera.autoRotate),
                roundButton(Icons.zoom_in_rounded, 'Acercar', () => _camera.setZoom(_camera.zoom * 1.25)),
                roundButton(Icons.zoom_out_rounded, 'Alejar', () => _camera.setZoom(_camera.zoom / 1.25)),
                roundButton(Icons.center_focus_strong_rounded, 'Vista inicial', _camera.reset),
              ]),
            ),
          ),
          Positioned(
            left: 8,
            right: 56,
            top: 8,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                for (final p in widget.presets)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Material(
                      color: Colors.black.withValues(alpha: 0.35),
                      shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () => _camera.setView(p.yaw, p.pitch),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                          child: Text(p.label, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w600)),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          ),
          if (widget.overlay != null) Positioned(left: 8, right: 8, bottom: 8, child: widget.overlay!),
        ]),
      ),
    );
  }

  List<Widget> _controls(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final (lo, hi) = _range();
    final layers = widget.scene.layers;
    return [
      const SizedBox(height: 12),
      Text('Capas', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final l in layers)
          FilterChip(
            avatar: CircleAvatar(backgroundColor: l.color, radius: 7),
            label: Text(l.name),
            selected: _layers[l.id]?.visible ?? true,
            onSelected: (v) => _setLayer(l.id, _layers[l.id]!.copyWith(visible: v)),
          ),
      ]),
      ExpansionTile(
        tilePadding: EdgeInsets.zero,
        title: const Text('Transparencia de cada capa'),
        children: [
          for (final l in layers)
            if (_layers[l.id]?.visible ?? false)
              Row(children: [
                SizedBox(width: 130, child: Text(l.name, style: t.bodySmall)),
                Expanded(
                  child: Slider(
                    value: _layers[l.id]!.opacity,
                    min: 0.05,
                    max: 1,
                    label: '${(_layers[l.id]!.opacity * 100).round()} %',
                    divisions: 19,
                    onChanged: (v) => _setLayer(l.id, _layers[l.id]!.copyWith(opacity: v)),
                  ),
                ),
              ]),
        ],
      ),
      Text('Corte', style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: [
            const ButtonSegment(value: -1, label: Text('Sin corte')),
            for (var i = 0; i < widget.cutNames.length; i++) ButtonSegment(value: i, label: Text(widget.cutNames[i])),
          ],
          selected: {_cutAxis ?? -1},
          onSelectionChanged: (s) => setState(() {
            final v = s.first;
            _cutAxis = v < 0 ? null : v;
            if (_cutAxis != null) {
              final (a, b) = _range();
              _offset = _dragOffset = (a + b) / 2;
            }
          }),
        ),
      ),
      if (_cutAxis != null)
        Row(children: [
          Expanded(
            child: Slider(
              value: _dragOffset.clamp(lo, hi),
              min: lo,
              max: hi,
              // El recorte se recalcula al soltar para que el gesto sea fluido.
              onChanged: (v) => setState(() => _dragOffset = v),
              onChangeEnd: (v) => setState(() => _offset = v),
            ),
          ),
          IconButton(
            tooltip: 'Ver la otra mitad',
            icon: const Icon(Icons.flip_rounded),
            onPressed: () => setState(() => _flip = !_flip),
          ),
        ]),
      Text('Arrastra para girar, pellizca para acercar y toca dos veces para volver a la vista inicial.', style: t.bodySmall),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      final panel = ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        children: [...widget.header, ..._controls(context), ...widget.footer],
      );
      if (wide) {
        return Row(children: [
          Expanded(child: Padding(padding: const EdgeInsets.fromLTRB(16, 8, 0, 16), child: _viewer(context))),
          SizedBox(width: 420, child: panel),
        ]);
      }
      final h = math.max(260.0, math.min(c.maxHeight * 0.5, 520.0));
      return Column(children: [
        SizedBox(height: h, child: Padding(padding: const EdgeInsets.fromLTRB(12, 4, 12, 0), child: _viewer(context))),
        Expanded(child: panel),
      ]);
    });
  }
}
