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
  const SceneLabel(this.layer, this.text, this.x, this.y, this.z);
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
  LayerState copyWith({bool? visible, double? opacity}) =>
      LayerState(visible: visible ?? this.visible, opacity: opacity ?? this.opacity);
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
          m.positions[v], m.positions[v + 1], m.positions[v + 2],
          m.normals[v], m.normals[v + 1], m.normals[v + 2],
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
/// doble toque para volver a la vista inicial.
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
  });

  /// Margen que las etiquetas dejan libre (p. ej. botones sobre el visor).
  final EdgeInsets labelPadding;

  final Scene3D scene;
  final Map<String, LayerState> layers;
  final OrbitCamera camera;
  final CutPlane? cut;
  final bool showLabels;
  final Color? background;

  @override
  State<Viewer3D> createState() => _Viewer3DState();
}

class _Viewer3DState extends State<Viewer3D> with SingleTickerProviderStateMixin {
  late List<_Prepared> _prepared;
  late (double, double, double, double) _frame;
  late final Ticker _ticker;
  double _startZoom = 1;
  Duration _last = Duration.zero;

  @override
  void initState() {
    super.initState();
    _rebuild();
    _ticker = createTicker((d) {
      if (widget.camera.autoRotate) {
        final dt = (d - _last).inMicroseconds / 1e6;
        widget.camera.orbit(0.6 * dt.clamp(0, 0.1), 0);
      }
      _last = d;
    })
      ..start();
  }

  @override
  void didUpdateWidget(covariant Viewer3D old) {
    super.didUpdateWidget(old);
    if (!identical(old.scene, widget.scene) || old.cut?.axis != widget.cut?.axis || old.cut?.offset != widget.cut?.offset ||
        old.cut?.keepPositive != widget.cut?.keepPositive) {
      _rebuild();
    }
  }

  void _rebuild() {
    _prepared = _prepare(widget.scene, widget.cut);
    _frame = widget.scene.frame();
  }

  @override
  void dispose() {
    _ticker.dispose();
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
      onDoubleTap: widget.camera.reset,
      child: Semantics(
        label: 'Modelo 3D interactivo. Arrastra para girar y pellizca para acercar.',
        child: CustomPaint(
          painter: _ScenePainter(
            prepared: _prepared,
            labels: widget.showLabels ? widget.scene.labels : const [],
            layers: widget.layers,
            camera: widget.camera,
            frame: _frame,
            cut: widget.cut,
            dark: dark,
            labelPadding: widget.labelPadding,
            labelStyle: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
              color: dark ? Colors.white : const Color(0xFF0F172A),
            ),
          ),
          size: Size.infinite,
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
  }) : super(repaint: camera);

  final EdgeInsets labelPadding;

  final List<_Prepared> prepared;
  final List<SceneLabel> labels;
  final Map<String, LayerState> layers;
  final OrbitCamera camera;
  final (double, double, double, double) frame;
  final CutPlane? cut;
  final bool dark;
  final TextStyle labelStyle;

  // Iluminación de estudio en espacio de vista (x derecha, y arriba, z hacia el
  // observador): luz principal cálida arriba a la izquierda, relleno frío a la
  // derecha y una luz frontal suave (como la lámpara del sillón dental).
  static const _lx = -0.38, _ly = 0.58, _lz = 0.72;
  static const _fx = 0.62, _fy = -0.12, _fz = 0.55;
  static const _key = (1.0, 0.96, 0.9), _fill = (0.62, 0.7, 0.85);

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
        ..color = Colors.black.withValues(alpha: 0.35)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, shadowR * 0.12),
    );

    // Cantidad total de triángulos visibles.
    var total = 0;
    for (final p in prepared) {
      final st = layers[p.part.layer];
      if (st == null || !st.visible || st.opacity <= 0.01) continue;
      total += p.tris;
    }
    if (total == 0) return;

    // Proyección de todos los vértices visibles.
    final sx = Float32List(total * 3), sy = Float32List(total * 3), vz = Float32List(total * 3);
    final nx = Float32List(total * 3), ny = Float32List(total * 3), nz = Float32List(total * 3);
    final owner = Int32List(total);
    final src = Int32List(total);
    final depth = Float64List(total);
    var t = 0;
    for (var pi = 0; pi < prepared.length; pi++) {
      final p = prepared[pi];
      final st = layers[p.part.layer];
      if (st == null || !st.visible || st.opacity <= 0.01) continue;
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
    var n = 0;
    for (final tri in order) {
      final p = prepared[owner[tri]];
      final st = layers[p.part.layer]!;
      final o = tri * 3;
      final area = (sx[o + 1] - sx[o]) * (sy[o + 2] - sy[o]) - (sy[o + 1] - sy[o]) * (sx[o + 2] - sx[o]);
      final back = area > 0; // en pantalla y crece hacia abajo
      final opaque = st.opacity >= 0.999;
      if (back && opaque && p.part.closed && !p.cut && cut == null) continue;
      final sf = p.part.surface;
      final col = p.col;
      final alpha = (st.opacity * 255).round().clamp(0, 255);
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
          final w = sf.wrap;
          final dKey = math.max(0.0, (a * lx + b * ly + c * lz + w) / (1 + w));
          final dFill = math.max(0.0, (a * fx + b * fy + c * fz + w) / (1 + w));
          final front = math.max(0.0, c);
          final amb = 0.18 + 0.06 * b + sf.ambient;
          final lr = amb + 0.5 * dKey * _key.$1 + 0.24 * dFill * _fill.$1 + 0.3 * front;
          final lg = amb + 0.5 * dKey * _key.$2 + 0.24 * dFill * _fill.$2 + 0.3 * front;
          final lb = amb + 0.5 * dKey * _key.$3 + 0.24 * dFill * _fill.$3 + 0.3 * front;
          final nh = math.max(0.0, a * hx + b * hy + c * hz);
          var spec = sf.gloss * math.pow(nh, sf.shininess).toDouble() + sf.sheen * math.pow(nh, 6).toDouble();
          final rim = sf.rim * math.pow(1 - front, 3).toDouble();
          r = br * lr + rim * sf.rimColor.$1;
          g = bg * lg + rim * sf.rimColor.$2;
          bl = bb * lb + rim * sf.rimColor.$3;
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
        }
        outCol[n * 3 + j] = (alpha << 24) | (_tone(r) << 16) | (_tone(g) << 8) | _tone(bl);
        outPos[n * 6 + j * 2] = sx[o + j];
        outPos[n * 6 + j * 2 + 1] = sy[o + j];
      }
      n++;
    }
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

  void _paintLabels(Canvas canvas, Size size, double cx0, double cy0, double cz0, double cyw, double syw, double cp,
      double sp, double scale, double dist, double ox, double oy) {
    final radius = frame.$4;
    final dot = Paint()..color = const Color(0xFF60A5FA);
    final bg = Paint()..color = (dark ? const Color(0xFF0F172A) : Colors.white).withValues(alpha: 0.86);
    final line = Paint()
      ..color = const Color(0xFF93C5FD).withValues(alpha: 0.85)
      ..strokeWidth = 1.1;
    // Etiquetas visibles: capa activa, del lado conservado por el corte y no en la cara de atrás.
    final items = <(Offset, TextPainter)>[];
    for (final l in labels) {
      final st = layers[l.layer];
      if (st == null || !st.visible || st.opacity <= 0.05) continue;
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
      final tp = TextPainter(text: TextSpan(text: l.text, style: labelStyle), textDirection: TextDirection.ltr, maxLines: 2)
        ..layout(maxWidth: math.min(140, size.width * 0.3));
      items.add((p, tp));
    }
    // Dos columnas (izquierda y derecha), ordenadas por altura y sin superponerse.
    for (final left in [true, false]) {
      final col = items.where((e) => (e.$1.dx < size.width / 2) == left).toList()..sort((a, b) => a.$1.dy.compareTo(b.$1.dy));
      final tops = <double>[];
      var y = labelPadding.top + 4;
      for (final (p, tp) in col) {
        final h = tp.height + 6;
        final top = math.max(y, p.dy - h / 2);
        tops.add(top);
        y = top + h + 4;
      }
      // Si se sale por abajo, se sube el bloque.
      var overflow = y - (size.height - labelPadding.bottom);
      for (var i = col.length - 1; i >= 0 && overflow > 0; i--) {
        final minTop = i == 0 ? labelPadding.top + 2 : tops[i - 1] + col[i - 1].$2.height + 10;
        final shift = math.min(overflow, tops[i] - minTop);
        if (shift <= 0) break;
        for (var j = i; j < col.length; j++) {
          tops[j] -= shift;
        }
        overflow -= shift;
      }
      for (var i = 0; i < col.length; i++) {
        final (p, tp) = col[i];
        final w = tp.width + 12, h = tp.height + 6;
        final r = Rect.fromLTWH(left ? labelPadding.left + 6 : size.width - labelPadding.right - w - 6, tops[i], w, h);
        final anchor = Offset(left ? r.right : r.left, r.center.dy);
        canvas.drawLine(p, anchor, line);
        canvas.drawCircle(p, 2.6, dot);
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(7)), bg);
        tp.paint(canvas, r.topLeft + const Offset(6, 3));
      }
    }
  }

  /// Compresión suave de luces altas (evita blancos "quemados").
  static int _tone(double v) => (255 * (v < 0.85 ? v : 0.85 + 0.15 * (1 - math.exp(-(v - 0.85) / 0.15)))).round().clamp(0, 255);

  @override
  bool shouldRepaint(covariant _ScenePainter old) =>
      !identical(old.prepared, prepared) || old.layers != layers || old.labels != labels || old.dark != dark || old.cut != cut;
}
