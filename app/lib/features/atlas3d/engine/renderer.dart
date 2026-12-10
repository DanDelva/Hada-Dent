import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:material_ui/material_ui.dart';

import 'materials.dart';
import 'mesh.dart';

/// Una pieza de la escena: malla + material + capa a la que pertenece.
class ScenePart {
  const ScenePart(this.layer, this.mesh, this.color, {this.surface = const Surface(), this.colors, this.closed = true});
  final String layer;
  final Mesh mesh;
  final Color color;

  /// Material: brillo, translucidez y halo (ver [Surface]).
  final Surface surface;

  /// Color por vértice (r, g, b en [0, 1], alineado con mesh.positions); si es
  /// nulo se usa [color] en toda la pieza.
  final Float32List? colors;

  /// Superficie cerrada: si es opaca y no está cortada, se omiten sus caras traseras.
  final bool closed;
}

/// Etiqueta anclada a un punto 3D de una capa.
class SceneLabel {
  const SceneLabel(this.layer, this.text, this.x, this.y, this.z, {this.minor = false});

  /// Etiqueta secundaria (cúspides, conductos, ápices): se oculta primero si
  /// no hay espacio para todas.
  final bool minor;
  final String layer;
  final String text;
  final double x, y, z;
}

/// Capa que el usuario puede mostrar, ocultar o volver transparente.
class LayerDef {
  const LayerDef(this.id, this.name, this.color, {this.visible = true, this.opacity = 1});
  final String id;
  final String name;
  final Color color;
  final bool visible;
  final double opacity;
}

class Scene3D {
  const Scene3D({
    required this.parts,
    this.labels = const [],
    required this.layers,
    this.frameExclude = const {'bone', 'gingiva', 'pdl'},
    this.frameBox,
  });

  /// Caja fija para encuadrar [minX, minY, minZ, maxX, maxY, maxZ] (misma vista en todos los pasos).
  final List<double>? frameBox;

  /// Capas que no cuentan para encuadrar la cámara (tejidos de alrededor).
  final Set<String> frameExclude;
  final List<ScenePart> parts;
  final List<SceneLabel> labels;
  final List<LayerDef> layers;

  /// Centro y radio de la escena (para encuadrar la cámara).
  (double, double, double, double) frame() {
    final b = [double.infinity, double.infinity, double.infinity, -double.infinity, -double.infinity, -double.infinity];
    if (frameBox != null) b.setAll(0, frameBox!);
    final focus = parts.where((p) => !frameExclude.contains(p.layer) && p.mesh.triangleCount > 0).toList();
    for (final p in frameBox != null ? const <ScenePart>[] : (focus.isEmpty ? parts : focus)) {
      if (p.mesh.triangleCount == 0) continue;
      final m = p.mesh.bounds();
      for (var k = 0; k < 3; k++) {
        b[k] = math.min(b[k], m[k]);
        b[k + 3] = math.max(b[k + 3], m[k + 3]);
      }
    }
    if (b[0] == double.infinity) return (0, 0, 0, 10);
    final cx = (b[0] + b[3]) / 2, cy = (b[1] + b[4]) / 2, cz = (b[2] + b[5]) / 2;
    final r = 0.5 * math.sqrt(math.pow(b[3] - b[0], 2) + math.pow(b[4] - b[1], 2) + math.pow(b[5] - b[2], 2));
    return (cx, cy, cz, math.max(r, 1));
  }

  /// Caja envolvente de una capa (null si no tiene geometría).
  List<double>? layerBounds(String layer) {
    List<double>? b;
    for (final p in parts) {
      if (p.layer != layer || p.mesh.triangleCount == 0) continue;
      final m = p.mesh.bounds();
      if (b == null) {
        b = m;
      } else {
        for (var k = 0; k < 3; k++) {
          b[k] = math.min(b[k], m[k]);
          b[k + 3] = math.max(b[k + 3], m[k + 3]);
        }
      }
    }
    return b;
  }

  /// Centro y radio para encuadrar una capa (modo explorar).
  (double, double, double, double)? layerFrame(String layer) {
    final b = layerBounds(layer);
    if (b == null) return null;
    final r = 0.5 * math.sqrt(math.pow(b[3] - b[0], 2) + math.pow(b[4] - b[1], 2) + math.pow(b[5] - b[2], 2));
    return ((b[0] + b[3]) / 2, (b[1] + b[4]) / 2, (b[2] + b[5]) / 2, math.max(r * 0.92, 1.2));
  }
}

/// Triángulos dibujados en el último cuadro, para saber qué parte se tocó.
class PickBuffer {
  Float32List pos = Float32List(0); // 6 por triángulo (coordenadas de pantalla)
  List<String> layer = const [];
  Float32List opacity = Float32List(0);
  int count = 0;

  /// Etiquetas dibujadas (tocar una etiqueta elige su capa).
  List<(Rect, String)> labels = const [];

  /// Capa bajo [p]: la más cercana de las que se ven sólidas; si solo hay
  /// capas translúcidas (p. ej. hueso o encía), la más cercana de ellas. Las
  /// casi transparentes no se eligen.
  String? hit(Offset p) {
    for (final (r, l) in labels.reversed) {
      if (r.inflate(4).contains(p)) return l;
    }
    String? translucent;
    for (var i = count - 1; i >= 0; i--) {
      final op = opacity[i];
      if (op < 0.2 || (translucent != null && op < 0.6)) continue;
      final o = i * 6;
      final ax = pos[o], ay = pos[o + 1], bx = pos[o + 2], by = pos[o + 3], cx = pos[o + 4], cy = pos[o + 5];
      final d1 = (p.dx - bx) * (ay - by) - (ax - bx) * (p.dy - by);
      final d2 = (p.dx - cx) * (by - cy) - (bx - cx) * (p.dy - cy);
      final d3 = (p.dx - ax) * (cy - ay) - (cx - ax) * (p.dy - ay);
      final neg = d1 < 0 || d2 < 0 || d3 < 0, pos3 = d1 > 0 || d2 > 0 || d3 > 0;
      if (neg && pos3) continue;
      if (op >= 0.6) return layer[i];
      translucent ??= layer[i];
    }
    return translucent;
  }
}

/// Plano de corte alineado a un eje: conserva el lado [keepPositive].
class CutPlane {
  const CutPlane(this.axis, this.offset, {this.keepPositive = false});
  final int axis; // 0 = x (mesiodistal), 1 = y (vestíbulo-lingual), 2 = z (eje largo)
  final double offset;
  final bool keepPositive;

  double side(double x, double y, double z) {
    final v = axis == 0 ? x : (axis == 1 ? y : z);
    return keepPositive ? v - offset : offset - v;
  }
}

/// Estado de visualización de una capa.
class LayerState {
  const LayerState({required this.visible, required this.opacity});
  final bool visible;
  final double opacity;
  LayerState copyWith({bool? visible, double? opacity}) => LayerState(visible: visible ?? this.visible, opacity: opacity ?? this.opacity);
}

/// Geometría lista para dibujar (tras aplicar el plano de corte).
class _Prepared {
  _Prepared(this.part, this.pos, this.nrm, this.col, this.cut);
  final ScenePart part;
  final Float32List pos; // 9 por triángulo (sin índices)
  final Float32List nrm; // 9 por triángulo
  final Float32List col; // 9 por triángulo (r, g, b por vértice)
  final bool cut;
  int get tris => pos.length ~/ 9;
}

List<_Prepared> _prepare(Scene3D scene, CutPlane? cut) {
  final out = <_Prepared>[];
  for (final part in scene.parts) {
    final m = part.mesh;
    final vc = part.colors;
    final base = [part.color.r, part.color.g, part.color.b];
    final pos = <double>[], nrm = <double>[], col = <double>[];
    var wasCut = false;
    List<double> vert(int v) => [
      m.positions[v],
      m.positions[v + 1],
      m.positions[v + 2],
      m.normals[v],
      m.normals[v + 1],
      m.normals[v + 2],
      if (vc != null) ...[vc[v], vc[v + 1], vc[v + 2]] else ...base,
    ];
    void emit(List<double> p) {
      pos.addAll(p.sublist(0, 3));
      nrm.addAll(p.sublist(3, 6));
      col.addAll(p.sublist(6, 9));
    }

    for (var t = 0; t < m.indices.length; t += 3) {
      final poly = [vert(m.indices[t] * 3), vert(m.indices[t + 1] * 3), vert(m.indices[t + 2] * 3)];
      if (cut == null) {
        poly.forEach(emit);
        continue;
      }
      // Sutherland–Hodgman sobre el triángulo.
      final d = [for (final p in poly) cut.side(p[0], p[1], p[2])];
      if (d.every((x) => x >= 0)) {
        poly.forEach(emit);
        continue;
      }
      wasCut = true;
      if (d.every((x) => x < 0)) continue;
      final res = <List<double>>[];
      for (var i = 0; i < 3; i++) {
        final a = poly[i], b = poly[(i + 1) % 3];
        final da = d[i], db = d[(i + 1) % 3];
        if (da >= 0) res.add(a);
        if ((da >= 0) != (db >= 0)) {
          final f = da / (da - db);
          res.add([for (var k = 0; k < 9; k++) a[k] + (b[k] - a[k]) * f]);
        }
      }
      for (var i = 1; i + 1 < res.length; i++) {
        emit(res[0]);
        emit(res[i]);
        emit(res[i + 1]);
      }
    }
    out.add(_Prepared(part, Float32List.fromList(pos), Float32List.fromList(nrm), Float32List.fromList(col), wasCut));
  }
  return out;
}

/// Cámara orbital: giro alrededor del eje largo (yaw) e inclinación (pitch).
class OrbitCamera extends ChangeNotifier {
  OrbitCamera({double yaw = 0.35, double pitch = 0.18}) : _yaw = yaw, _pitch = pitch, _homeYaw = yaw, _homePitch = pitch;
  double _yaw, _pitch, _zoom = 1;
  final double _homeYaw, _homePitch;
  bool autoRotate = false;

  double get yaw => _yaw;
  double get pitch => _pitch;
  double get zoom => _zoom;

  void orbit(double dYaw, double dPitch) {
    _yaw += dYaw;
    _pitch = (_pitch + dPitch).clamp(-math.pi / 2, math.pi / 2);
    notifyListeners();
  }

  void setZoom(double z) {
    _zoom = z.clamp(0.4, 6.0);
    notifyListeners();
  }

  /// Vistas anatómicas: ángulos en radianes.
  void setView(double yaw, double pitch) {
    _yaw = yaw;
    _pitch = pitch;
    notifyListeners();
  }

  void reset() {
    _yaw = _homeYaw;
    _pitch = _homePitch;
    _zoom = 1;
    notifyListeners();
  }

  void toggleAutoRotate() {
    autoRotate = !autoRotate;
    notifyListeners();
  }
}

/// Visor 3D interactivo: arrastrar para girar, pellizcar para acercar,
/// doble toque para volver a la vista inicial y toque para elegir una parte.
///
/// Con [focus] (modo explorar) la cámara se acerca con una animación a esa
/// capa, el resto se vuelve casi transparente y una franja de luz la recorre.
class Viewer3D extends StatefulWidget {
  const Viewer3D({
    super.key,
    required this.scene,
    required this.layers,
    required this.camera,
    this.cut,
    this.showLabels = true,
    this.background,
    this.labelPadding = EdgeInsets.zero,
    this.focus,
    this.onPick,
  });

  /// Margen que las etiquetas dejan libre (p. ej. botones sobre el visor).
  final EdgeInsets labelPadding;

  final Scene3D scene;
  final Map<String, LayerState> layers;
  final OrbitCamera camera;
  final CutPlane? cut;
  final bool showLabels;
  final Color? background;

  /// Capa enfocada (modo explorar) o null.
  final String? focus;

  /// Se llama con la capa tocada (o null si el toque no cae sobre el modelo).
  final ValueChanged<String?>? onPick;

  @override
  State<Viewer3D> createState() => _Viewer3DState();
}

class _Viewer3DState extends State<Viewer3D> with TickerProviderStateMixin {
  late List<_Prepared> _prepared;
  late (double, double, double, double) _frame;
  late final Ticker _ticker;
  final _pick = PickBuffer();
  double _startZoom = 1;
  Duration _last = Duration.zero;

  // Modo explorar.
  late final AnimationController _ghost = AnimationController(vsync: this, duration: const Duration(milliseconds: 750));
  late final AnimationController _move = AnimationController(vsync: this, duration: const Duration(milliseconds: 950));
  late final AnimationController _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 1700));
  String? _focus, _prevFocus;
  late (double, double, double, double) _from, _to;
  double _swoopDone = 0;
  bool _swoop = false;

  @override
  void initState() {
    super.initState();
    _rebuild();
    _from = _to = _targetFrame(widget.focus);
    _focus = widget.focus;
    if (_focus != null) {
      _ghost.value = 1;
      _move.value = 1;
    }
    _move.addListener(_onMove);
    _ticker = createTicker((d) {
      if (widget.camera.autoRotate) {
        final dt = (d - _last).inMicroseconds / 1e6;
        widget.camera.orbit(0.6 * dt.clamp(0, 0.1), 0);
      }
      _last = d;
    })..start();
  }

  (double, double, double, double) _targetFrame(String? layer) => (layer == null ? null : widget.scene.layerFrame(layer)) ?? _frame;

  (double, double, double, double) get _currentFrame {
    final t = Curves.easeInOutCubic.transform(_move.value);
    double l(double a, double b) => a + (b - a) * t;
    return (l(_from.$1, _to.$1), l(_from.$2, _to.$2), l(_from.$3, _to.$3), l(_from.$4, _to.$4));
  }

  /// Giro suave de la cámara mientras se acerca (efecto de "presentación").
  void _onMove() {
    if (!_swoop) return;
    final e = Curves.easeInOutCubic.transform(_move.value);
    // Al arrancar (dentro de didUpdateWidget) el avance es 0: no se avisa a la
    // cámara para no reconstruir otros widgets durante la construcción.
    if (e == _swoopDone) return;
    widget.camera.orbit(0.55 * (e - _swoopDone), 0);
    _swoopDone = e;
  }

  void _setFocus(String? f) {
    if (f == _focus) return;
    _from = _currentFrame;
    _prevFocus = _focus;
    _focus = f;
    _to = _targetFrame(f);
    _swoop = f != null;
    _swoopDone = 0;
    _move.forward(from: 0);
    if (f != null) {
      _ghost.forward();
      _scan.forward(from: 0);
    } else {
      _ghost.reverse();
    }
  }

  @override
  void didUpdateWidget(covariant Viewer3D old) {
    super.didUpdateWidget(old);
    final sceneChanged = !identical(old.scene, widget.scene);
    if (sceneChanged ||
        old.cut?.axis != widget.cut?.axis ||
        old.cut?.offset != widget.cut?.offset ||
        old.cut?.keepPositive != widget.cut?.keepPositive) {
      _rebuild();
    }
    if (sceneChanged) {
      // Nueva escena: se encuadra directamente (sin animar desde la anterior).
      _from = _to = _targetFrame(widget.focus);
      _focus = widget.focus;
      _prevFocus = null;
    } else if (widget.focus != _focus) {
      _setFocus(widget.focus);
    }
  }

  void _rebuild() {
    _prepared = _prepare(widget.scene, widget.cut);
    _frame = widget.scene.frame();
  }

  @override
  void dispose() {
    _ticker.dispose();
    _ghost.dispose();
    _move.dispose();
    _scan.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return GestureDetector(
      onScaleStart: (_) => _startZoom = widget.camera.zoom,
      onScaleUpdate: (d) {
        if (d.pointerCount > 1) {
          widget.camera.setZoom(_startZoom * d.scale);
        } else {
          widget.camera.orbit(d.focalPointDelta.dx * 0.01, d.focalPointDelta.dy * 0.01);
        }
      },
      onTapUp: widget.onPick == null ? null : (d) => widget.onPick!(_pick.hit(d.localPosition)),
      onDoubleTap: widget.camera.reset,
      child: Semantics(
        label: 'Modelo 3D interactivo. Arrastra para girar, pellizca para acercar y toca una parte para verla a detalle.',
        child: AnimatedBuilder(
          animation: Listenable.merge([_ghost, _move, _scan]),
          builder: (context, _) => CustomPaint(
            painter: _ScenePainter(
              prepared: _prepared,
              labels: widget.showLabels ? widget.scene.labels : const [],
              layers: widget.layers,
              camera: widget.camera,
              frame: _currentFrame,
              cut: widget.cut,
              dark: dark,
              labelPadding: widget.labelPadding,
              focus: _focus,
              prevFocus: _prevFocus,
              ghost: Curves.easeInOut.transform(_ghost.value),
              cross: Curves.easeInOutCubic.transform(_move.value),
              scan: _focus != null && _scan.isAnimating ? _scan.value : null,
              focusBounds: _focus == null ? null : widget.scene.layerBounds(_focus!),
              pick: _pick,
              layerColors: {for (final l in widget.scene.layers) l.id: l.color},
              labelStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Colors.white, height: 1.15),
            ),
            size: Size.infinite,
          ),
        ),
      ),
    );
  }
}

class _ScenePainter extends CustomPainter {
  _ScenePainter({
    required this.prepared,
    required this.labels,
    required this.layers,
    required this.camera,
    required this.frame,
    required this.cut,
    required this.dark,
    required this.labelStyle,
    required this.labelPadding,
    required this.focus,
    required this.prevFocus,
    required this.ghost,
    required this.cross,
    required this.scan,
    required this.focusBounds,
    required this.pick,
    required this.layerColors,
  }) : super(repaint: camera);

  /// Color de cada capa (para el acento de las etiquetas).
  final Map<String, Color> layerColors;

  final EdgeInsets labelPadding;

  final List<_Prepared> prepared;
  final List<SceneLabel> labels;
  final Map<String, LayerState> layers;
  final OrbitCamera camera;
  final (double, double, double, double) frame;
  final CutPlane? cut;
  final bool dark;
  final TextStyle labelStyle;
  final String? focus, prevFocus;
  final double ghost, cross;
  final double? scan;
  final List<double>? focusBounds;
  final PickBuffer pick;

  // Iluminación de estudio en espacio de vista (x derecha, y arriba, z hacia el
  // observador): luz principal cálida arriba a la izquierda, relleno frío a la
  // derecha y una luz frontal suave (como la lámpara del sillón dental).
  static const _lx = -0.38, _ly = 0.58, _lz = 0.72;
  static const _fx = 0.62, _fy = -0.12, _fz = 0.55;
  static const _key = (1.0, 0.96, 0.9), _fill = (0.62, 0.7, 0.85);
  static const _accent = (0.35, 0.72, 1.0);

  /// Cuánto se resalta una capa en el modo explorar (0 a 1).
  double _weight(String layer) => (layer == focus ? cross : 0.0) + (layer == prevFocus ? 1 - cross : 0.0);

  /// Opacidad efectiva: las capas no enfocadas se vuelven casi transparentes y
  /// la enfocada se muestra completa aunque estuviera oculta.
  double _opacity(String layer) {
    final st = layers[layer];
    final base = st == null || !st.visible ? 0.0 : st.opacity;
    final ghosted = base * (1 - 0.93 * ghost);
    final w = _weight(layer);
    return ghosted + (1 - ghosted) * w;
  }

  /// Entorno de estudio reflejado (cielo claro, suelo oscuro y dos ventanas de luz).
  static double _env(double x, double y, double z) {
    var e = 0.08 + 0.5 * smoothstep(-0.3, 0.9, y);
    e += 1.3 * smoothstep(0.78, 0.95, x * -0.45 + y * 0.62 + z * 0.64);
    e += 0.7 * smoothstep(0.85, 0.97, x * 0.85 + y * 0.05 + z * 0.52);
    return e;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final (cx0, cy0, cz0, radius) = frame;
    final cyw = math.cos(camera.yaw), syw = math.sin(camera.yaw);
    final cp = math.cos(camera.pitch), sp = math.sin(camera.pitch);
    final scale = math.min(size.width, size.height) * 0.46 / radius * camera.zoom;
    final dist = radius * 4.5;
    final ox = size.width / 2, oy = size.height / 2;
    final ll = math.sqrt(_lx * _lx + _ly * _ly + _lz * _lz);
    final lx = _lx / ll, ly = _ly / ll, lz = _lz / ll;
    // Vector medio para el brillo especular (observador en +z).
    final hl = math.sqrt(lx * lx + ly * ly + (lz + 1) * (lz + 1));
    final hx = lx / hl, hy = ly / hl, hz = (lz + 1) / hl;
    final fl = math.sqrt(_fx * _fx + _fy * _fy + _fz * _fz);
    final fx = _fx / fl, fy = _fy / fl, fz = _fz / fl;

    // Sombra de contacto suave bajo el modelo.
    final shadowR = radius * scale;
    canvas.drawOval(
      Rect.fromCenter(center: Offset(ox, oy + shadowR * 0.95), width: shadowR * 1.5, height: shadowR * 0.28),
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35 * (1 - 0.7 * ghost))
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowR * 0.12),
    );

    // Opacidad efectiva por pieza y cantidad de triángulos visibles.
    final opac = Float64List(prepared.length);
    final wts = Float64List(prepared.length);
    var total = 0;
    for (var i = 0; i < prepared.length; i++) {
      final p = prepared[i];
      opac[i] = _opacity(p.part.layer);
      wts[i] = _weight(p.part.layer);
      if (opac[i] > 0.01) total += p.tris;
    }
    if (total == 0) {
      pick.count = 0;
      return;
    }

    // Franja de luz que recorre la capa enfocada (de oclusal a apical).
    double? scanZ, scanW;
    if (scan != null && focusBounds != null) {
      final b = focusBounds!;
      final e = Curves.easeInOut.transform(scan!);
      scanZ = b[5] + (b[2] - b[5]) * e;
      scanW = math.max(0.4, (b[5] - b[2]) * 0.07);
    }

    // Proyección de todos los vértices visibles.
    final sx = Float32List(total * 3), sy = Float32List(total * 3), vz = Float32List(total * 3);
    final nx = Float32List(total * 3), ny = Float32List(total * 3), nz = Float32List(total * 3);
    final wz = Float32List(total * 3);
    final owner = Int32List(total);
    final src = Int32List(total);
    final depth = Float64List(total);
    var t = 0;
    for (var pi = 0; pi < prepared.length; pi++) {
      final p = prepared[pi];
      if (opac[pi] <= 0.01) continue;
      final pos = p.pos, nrm = p.nrm;
      for (var k = 0; k < p.tris; k++) {
        var dz = 0.0;
        for (var j = 0; j < 3; j++) {
          final i = k * 9 + j * 3;
          final x = pos[i] - cx0, y = pos[i + 1] - cy0, z = pos[i + 2] - cz0;
          // Giro alrededor del eje z (yaw) y luego inclinación (pitch). La vista
          // inicial mira la cara +y (vestibular): x de pantalla = -x del modelo,
          // para que la transformación sea una rotación (sin espejo).
          final x1 = -(x * cyw - y * syw);
          final y1 = x * syw + y * cyw;
          final vY = y1 * -sp + z * cp; // arriba
          final vZ = y1 * cp + z * sp; // hacia el observador
          final f = dist / (dist - vZ);
          final o = t * 3 + j;
          sx[o] = ox + x1 * f * scale;
          sy[o] = oy - vY * f * scale;
          vz[o] = vZ;
          wz[o] = pos[i + 2];
          dz += vZ;
          final a = nrm[i], b = nrm[i + 1], c = nrm[i + 2];
          final na = -(a * cyw - b * syw);
          final nb = a * syw + b * cyw;
          nx[o] = na;
          ny[o] = nb * -sp + c * cp;
          nz[o] = nb * cp + c * sp;
        }
        owner[t] = pi;
        src[t] = k;
        depth[t] = dz;
        t++;
      }
    }

    // Orden del más lejano al más cercano (algoritmo del pintor).
    final order = List<int>.generate(total, (i) => i)..sort((a, b) => depth[a].compareTo(depth[b]));

    final outPos = Float32List(total * 6);
    final outCol = Int32List(total * 3);
    final outLayer = List<String>.filled(total, '');
    final outOpacity = Float32List(total);
    var n = 0;
    for (final tri in order) {
      final pi = owner[tri];
      final p = prepared[pi];
      final op = opac[pi];
      final w = wts[pi];
      final o = tri * 3;
      final area = (sx[o + 1] - sx[o]) * (sy[o + 2] - sy[o]) - (sy[o + 1] - sy[o]) * (sx[o + 2] - sx[o]);
      final back = area > 0; // en pantalla y crece hacia abajo
      final opaque = op >= 0.999;
      if (back && opaque && p.part.closed && !p.cut && cut == null) continue;
      final sf = p.part.surface;
      final col = p.col;
      final alpha = (op * 255).round().clamp(0, 255);
      for (var j = 0; j < 3; j++) {
        var a = nx[o + j], b = ny[o + j], c = nz[o + j];
        final ci = src[tri] * 9 + j * 3;
        final br = col[ci], bg = col[ci + 1], bb = col[ci + 2];
        double r, g, bl;
        if (back) {
          // Cara interior (superficie de corte o pared de cavidad): tono plano,
          // un poco más oscuro y saturado, como un corte histológico.
          a = -a;
          b = -b;
          c = -c;
          final sh = 0.6 + 0.22 * math.max(0, a * lx + b * ly + c * lz);
          r = br * sh;
          g = bg * sh;
          bl = bb * sh;
        } else {
          final wr = sf.wrap;
          final dKey = math.max(0.0, (a * lx + b * ly + c * lz + wr) / (1 + wr));
          final dFill = math.max(0.0, (a * fx + b * fy + c * fz + wr) / (1 + wr));
          final front = math.max(0.0, c);
          final amb = 0.18 + 0.06 * b + sf.ambient;
          // En los metales casi toda la luz es reflejo: poca difusa.
          final dm = sf.metal ? 1 - 0.55 * sf.reflect : 1.0;
          final lr = (amb + 0.5 * dKey * _key.$1 + 0.24 * dFill * _fill.$1 + 0.3 * front) * dm;
          final lg = (amb + 0.5 * dKey * _key.$2 + 0.24 * dFill * _fill.$2 + 0.3 * front) * dm;
          final lb = (amb + 0.5 * dKey * _key.$3 + 0.24 * dFill * _fill.$3 + 0.3 * front) * dm;
          final nh = math.max(0.0, a * hx + b * hy + c * hz);
          var spec = sf.gloss * math.pow(nh, sf.shininess).toDouble() + sf.sheen * math.pow(nh, 6).toDouble();
          final rim = sf.rim * math.pow(1 - front, 3).toDouble();
          r = br * lr + rim * sf.rimColor.$1;
          g = bg * lg + rim * sf.rimColor.$2;
          bl = bb * lb + rim * sf.rimColor.$3;
          // Reflejo del entorno (Fresnel de Schlick; F0 alto por estilo).
          if (sf.reflect > 0) {
            final env = _env(2 * c * a, 2 * c * b, 2 * c * c - 1);
            final fr = sf.metal ? 1.0 : 0.2 + 0.8 * math.pow(1 - front, 4).toDouble();
            spec += sf.reflect * fr * env * (sf.metal ? 0.6 : 0.32);
          }
          if (sf.metal) {
            r += spec * (0.35 + 0.65 * br);
            g += spec * (0.35 + 0.65 * bg);
            bl += spec * (0.35 + 0.65 * bb);
          } else {
            spec *= 0.95;
            r += spec;
            g += spec;
            bl += spec;
          }
          // Modo explorar: contorno luminoso de la capa elegida.
          if (w > 0) {
            final glow = w * (0.1 + 0.3 * (1 - (scan ?? 1))) * math.pow(1 - front, 2).toDouble();
            r += glow * _accent.$1;
            g += glow * _accent.$2;
            bl += glow * _accent.$3;
          }
        }
        if (w > 0 && scanZ != null) {
          final d = (wz[o + j] - scanZ) / scanW!;
          final band = 0.75 * w * math.exp(-d * d);
          r += band * _accent.$1;
          g += band * _accent.$2;
          bl += band * _accent.$3;
        }
        outCol[n * 3 + j] = (alpha << 24) | (_tone(r) << 16) | (_tone(g) << 8) | _tone(bl);
        outPos[n * 6 + j * 2] = sx[o + j];
        outPos[n * 6 + j * 2 + 1] = sy[o + j];
      }
      outLayer[n] = p.part.layer;
      outOpacity[n] = op;
      n++;
    }
    pick
      ..pos = outPos
      ..layer = outLayer
      ..opacity = outOpacity
      ..count = n;
    if (n > 0) {
      final vertices = ui.Vertices.raw(
        VertexMode.triangles,
        Float32List.sublistView(outPos, 0, n * 6),
        colors: Int32List.sublistView(outCol, 0, n * 3),
      );
      canvas.drawVertices(vertices, BlendMode.dst, Paint());
      vertices.dispose();
    }

    if (labels.isNotEmpty) _paintLabels(canvas, size, cx0, cy0, cz0, cyw, syw, cp, sp, scale, dist, ox, oy);
  }

  void _paintLabels(
    Canvas canvas,
    Size size,
    double cx0,
    double cy0,
    double cz0,
    double cyw,
    double syw,
    double cp,
    double sp,
    double scale,
    double dist,
    double ox,
    double oy,
  ) {
    final radius = frame.$4;
    final minorStyle = labelStyle.copyWith(fontWeight: FontWeight.w500, color: Colors.white.withValues(alpha: 0.82));
    // Etiquetas visibles: capa activa, del lado conservado por el corte y no en
    // la cara de atrás. En el modo explorar, solo las de la capa elegida.
    final items = <_LabelItem>[];
    // Las secundarias se muestran al explorar su tejido o si el visor es ancho.
    final roomy = size.width >= 640;
    for (final l in labels) {
      if (ghost > 0.5 && l.layer != focus) continue;
      if (l.minor && !roomy && !(ghost > 0.5 && l.layer == focus)) continue;
      if (_opacity(l.layer) <= 0.05) continue;
      if (cut != null && cut!.side(l.x, l.y, l.z) < 0) continue;
      final x = l.x - cx0, y = l.y - cy0, z = l.z - cz0;
      final x1 = -(x * cyw - y * syw);
      final y1 = x * syw + y * cyw;
      final vY = y1 * -sp + z * cp;
      final vZ = y1 * cp + z * sp;
      if (cut == null && vZ < -0.3 * radius) continue;
      final f = dist / (dist - vZ);
      final p = Offset(ox + x1 * f * scale, oy - vY * f * scale);
      if (p.dx < 0 || p.dx > size.width || p.dy < 0 || p.dy > size.height) continue;
      final tp = TextPainter(
        text: TextSpan(text: l.text, style: l.minor ? minorStyle : labelStyle),
        textDirection: TextDirection.ltr,
        maxLines: 2,
      )..layout(maxWidth: math.min(150, size.width * 0.32));
      items.add(_LabelItem(l, p, tp, vZ, layerColors[l.layer] ?? Colors.white));
    }
    final rects = <(Rect, String)>[];
    final top0 = labelPadding.top + 4, bottom0 = size.height - labelPadding.bottom - 4;
    const gap = 5.0;
    // Dos columnas (izquierda y derecha), ordenadas por altura y sin superponerse.
    for (final left in [true, false]) {
      final col = items.where((e) => (e.p.dx < ox) == left).toList();
      // Si no caben todas, se quitan primero las secundarias más lejanas.
      double total() => col.fold(0.0, (a, e) => a + e.h + gap);
      while (col.isNotEmpty && total() > bottom0 - top0) {
        final minors = col.where((e) => e.label.minor).toList();
        final pool = minors.isNotEmpty ? minors : List.of(col);
        pool.sort((a, b) => a.depth.compareTo(b.depth));
        col.remove(pool.first);
      }
      col.sort((a, b) => a.p.dy.compareTo(b.p.dy));
      final tops = <double>[];
      var y = top0;
      for (final e in col) {
        final top = math.max(y, e.p.dy - e.h / 2);
        tops.add(top);
        y = top + e.h + gap;
      }
      // Si se sale por abajo, se sube el bloque.
      var overflow = y - gap - bottom0;
      for (var i = col.length - 1; i >= 0 && overflow > 0; i--) {
        final minTop = i == 0 ? top0 : tops[i - 1] + col[i - 1].h + gap;
        final shift = math.min(overflow, tops[i] - minTop);
        if (shift <= 0) continue;
        for (var j = i; j < col.length; j++) {
          tops[j] -= shift;
        }
        overflow -= shift;
      }
      // Primero todas las líneas (debajo) y luego las etiquetas (encima).
      final placed = <(_LabelItem, Rect)>[
        for (var i = 0; i < col.length; i++)
          (
            col[i],
            Rect.fromLTWH(
              left ? labelPadding.left + 6 : size.width - labelPadding.right - col[i].w - 6,
              tops[i],
              col[i].w,
              col[i].h,
            ),
          ),
      ];
      for (final (e, r) in placed) {
        _leader(canvas, e, r, left);
      }
      for (final (e, r) in placed) {
        _pill(canvas, e, r);
        rects.add((r, e.label.layer));
      }
    }
    pick.labels = rects;
  }

  /// Línea con codo: del punto anclado va en diagonal hasta la altura de la
  /// etiqueta y entra en ella en horizontal.
  void _leader(Canvas canvas, _LabelItem e, Rect r, bool left) {
    final edge = Offset(left ? r.right : r.left, r.center.dy);
    final knee = Offset(edge.dx + (left ? 14 : -14), edge.dy);
    final path = Path()
      ..moveTo(e.p.dx, e.p.dy)
      ..lineTo(knee.dx, knee.dy)
      ..lineTo(edge.dx, edge.dy);
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeJoin = StrokeJoin.round
        ..color = Colors.black.withValues(alpha: 0.35),
    );
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = e.label.minor ? 1 : 1.3
        ..strokeJoin = StrokeJoin.round
        ..color = Color.lerp(e.color, Colors.white, 0.55)!.withValues(alpha: 0.9),
    );
    // Punto de anclaje: halo del color del tejido, aro blanco y centro.
    canvas.drawCircle(e.p, 7, Paint()..color = e.color.withValues(alpha: 0.28));
    canvas.drawCircle(e.p, 3.8, Paint()..color = Colors.white);
    canvas.drawCircle(e.p, 2.5, Paint()..color = Color.lerp(e.color, Colors.black, 0.15)!);
    canvas.drawCircle(edge, 1.8, Paint()..color = Colors.white.withValues(alpha: 0.9));
  }

  /// Etiqueta: cápsula oscura translúcida con borde de luz y acento de color.
  void _pill(Canvas canvas, _LabelItem e, Rect r) {
    final rr = RRect.fromRectAndRadius(r, Radius.circular(math.min(10, r.height / 2)));
    canvas.drawRRect(rr.shift(const Offset(0, 1.5)), Paint()..color = Colors.black.withValues(alpha: 0.25));
    canvas.drawRRect(rr, Paint()..color = const Color(0xFF0B1220).withValues(alpha: e.label.minor ? 0.72 : 0.84));
    canvas.drawRRect(
      rr,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white.withValues(alpha: 0.16),
    );
    final dotC = Offset(r.left + _LabelItem.padL + 3.5, r.center.dy);
    canvas.drawCircle(dotC, 3.5, Paint()..color = e.color);
    canvas.drawCircle(
      dotC,
      3.5,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = Colors.white.withValues(alpha: 0.5),
    );
    e.tp.paint(canvas, Offset(r.left + _LabelItem.padL + 7 + _LabelItem.dotGap, r.top + _LabelItem.padV));
  }

  /// Compresión suave de luces altas (evita blancos "quemados").
  static int _tone(double v) => (255 * (v < 0.85 ? v : 0.85 + 0.15 * (1 - math.exp(-(v - 0.85) / 0.15)))).round().clamp(0, 255);

  @override
  bool shouldRepaint(covariant _ScenePainter old) => true;
}

/// Etiqueta lista para colocar (posición proyectada, texto medido y color).
class _LabelItem {
  _LabelItem(this.label, this.p, this.tp, this.depth, this.color);
  static const padL = 8.0, padR = 10.0, padV = 4.5, dotGap = 6.0;
  final SceneLabel label;
  final Offset p;
  final TextPainter tp;
  final double depth;
  final Color color;
  double get w => padL + 7 + dotGap + tp.width + padR;
  double get h => tp.height + padV * 2;
}
