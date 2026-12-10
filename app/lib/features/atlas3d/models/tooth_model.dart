import 'dart:math' as math;
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../../core/content/teeth.dart';
import '../engine/mesh.dart';
import '../engine/renderer.dart';
import 'tissue_paint.dart';

/// Modelo dental paramétrico por capas.
///
/// Dimensiones: promedios de la tabla de medidas de Wheeler (longitud de
/// corona y raíz; diámetros mesiodistal y vestíbulo-lingual de corona y
/// cuello). Número y disposición de raíces y conductos: la configuración más
/// frecuente descrita en Wheeler y Vertucci (1984). Es un modelo **esquemático**
/// construido a partir de esas medidas, no un escaneo: la anatomía real varía.
class ToothDims {
  const ToothDims(this.md, this.mdc, this.bl, this.blc);
  final double md, mdc, bl, blc; // corona MD, cuello MD, corona VL, cuello VL (mm)
}

/// Diámetros de corona y cuello (mm), Wheeler's Dental Anatomy (tabla de medidas).
const _upperDims = <int, ToothDims>{
  1: ToothDims(8.5, 7.0, 7.0, 6.0),
  2: ToothDims(6.5, 5.0, 6.0, 5.0),
  3: ToothDims(7.5, 5.5, 8.0, 7.0),
  4: ToothDims(7.0, 5.0, 9.0, 8.0),
  5: ToothDims(7.0, 5.0, 9.0, 8.0),
  6: ToothDims(10.0, 8.0, 11.0, 10.0),
  7: ToothDims(9.0, 7.0, 11.0, 10.0),
  8: ToothDims(8.5, 6.5, 10.0, 9.5),
};
const _lowerDims = <int, ToothDims>{
  1: ToothDims(5.0, 3.5, 6.0, 5.3),
  2: ToothDims(5.5, 4.0, 6.5, 5.8),
  3: ToothDims(7.0, 5.5, 7.5, 7.0),
  4: ToothDims(7.0, 5.0, 7.5, 6.5),
  5: ToothDims(7.0, 5.0, 8.0, 7.0),
  6: ToothDims(11.0, 9.0, 10.5, 9.0),
  7: ToothDims(10.5, 8.0, 10.0, 9.0),
  8: ToothDims(10.0, 7.5, 9.5, 9.0),
};

/// Colores de los tejidos y materiales.
abstract final class TissueColors {
  static const enamel = Color(0xFFF4F1E8);
  static const dentin = Color(0xFFE9CF98);
  static const pulp = Color(0xFFD9475A);
  static const cementum = Color(0xFFDCC48E);
  static const pdl = Color(0xFFE8838F);
  static const bone = Color(0xFFD8C9AE);
  static const gingiva = Color(0xFFE59A9F);
  static const canalEmpty = Color(0xFF3A2A28);
  static const gutta = Color(0xFFE0743F);
  static const irrigant = Color(0xFF5DADE2);
  static const caries = Color(0xFF7A4B2A);
  static const whiteSpot = Color(0xFFFFFFFF);
  static const composite = Color(0xFFF0E6CC);
  static const adhesive = Color(0xFFB9D7F2);
  static const ceramic = Color(0xFFF7F4EC);
  static const acrylic = Color(0xFFF2D6C9);
  static const titanium = Color(0xFF9AA3AD);
  static const file = Color(0xFFC0C6CC);
  static const necrotic = Color(0xFF6E6258);
  static const inflamed = Color(0xFFB0182B);
  static const calculus = Color(0xFFB59A5C);
  static const lesion = Color(0xFF3B2A22);
}

class Cusp {
  const Cusp(this.name, this.u, this.v, this.w, [this.s = 0.32]);
  final String name;
  final double u, v, w, s; // posición normalizada (u: +mesial, v: +vestibular), altura relativa, ancho
}

class RootDef {
  const RootDef(this.name, this.x0, this.y0, this.x1, this.y1, this.len, this.md, this.bl, this.canals);
  final String name;
  final double x0, y0, x1, y1; // centro en el inicio y en el ápice
  final double len; // desde la unión amelocementaria hasta el ápice
  final double md, bl; // semiejes en el inicio
  final List<(String, double, double)> canals; // nombre, desplazamiento x, y dentro de la raíz
}

/// Geometría de una pieza en su marco anatómico local (x +mesial, y +vestibular, z +oclusal).
class ToothModel {
  ToothModel(this.fdi, {this.detail = 1.0}) : info = teethByFdi[fdi]! {
    if (fdi ~/ 10 > 4) throw ArgumentError('Solo dentición permanente');
    final p = fdi % 10;
    dims = info.upper ? _upperDims[p]! : _lowerDims[p]!;
    crownLen = info.crownMm ?? 8;
    rootLen = info.rootMm ?? 13;
    _setup(p);
  }

  final int fdi;
  final ToothInfo info;
  final double detail;
  late final ToothDims dims;
  late final double crownLen, rootLen;

  /// Forma de la corona: exponente de la superelipse (n), altura del contorno
  /// máximo MD (tc) y VL (tb), convergencia oclusal (kmd, kbl), espesor de
  /// esmalte axial y oclusal, y profundidad de la fosa central.
  late final ({double n, double tc, double kmd, double tb, double kbl, double eAx, double eOcc, double fossa}) shape;
  double get n => shape.n;
  double get tc => shape.tc;
  double get kmd => shape.kmd;
  double get tb => shape.tb;
  double get kbl => shape.kbl;
  double get eAx => shape.eAx;
  double get eOcc => shape.eOcc;
  double get fossa => shape.fossa;
  late final List<Cusp> cusps;
  late final List<RootDef> roots;
  late final double trunk; // tronco radicular (0 = una sola raíz)

  ToothClass get cls => info.cls;
  bool get multiRoot => roots.length > 1;
  int get _seg => (40 * detail).round().clamp(14, 64);

  void _setup(int p) {
    final up = info.upper;
    final d = dims;
    switch (cls) {
      case ToothClass.incisor:
        shape = (n: 2.3, tc: 0.82, kmd: 0.06, tb: 0.2, kbl: 0.84, eAx: 0.9, eOcc: 1.0, fossa: 0.0);
        cusps = const [];
      case ToothClass.canine:
        shape = (n: 2.2, tc: 0.7, kmd: 0.32, tb: 0.22, kbl: 0.62, eAx: 1.1, eOcc: 1.6, fossa: 0.0);
        cusps = const [];
      case ToothClass.premolar:
        shape = (n: 2.3, tc: 0.68, kmd: 0.16, tb: 0.28, kbl: 0.42, eAx: 1.3, eOcc: 1.9, fossa: 2.2);
        cusps = up
            ? [const Cusp('Cúspide vestibular', 0, 0.42, 1), Cusp('Cúspide palatina', 0, -0.42, p == 5 ? 0.95 : 0.85)]
            : (p == 4
                  ? const [Cusp('Cúspide vestibular', 0, 0.36, 1), Cusp('Cúspide lingual', 0, -0.48, 0.42, 0.26)]
                  : const [
                      Cusp('Cúspide vestibular', 0, 0.4, 1),
                      Cusp('Cúspide mesiolingual', 0.32, -0.45, 0.78, 0.28),
                      Cusp('Cúspide distolingual', -0.32, -0.45, 0.66, 0.26),
                    ]);
      case ToothClass.molar:
        shape = (n: 2.8, tc: 0.66, kmd: 0.12, tb: 0.3, kbl: 0.32, eAx: 1.5, eOcc: 2.2, fossa: 2.4);
        cusps = up
            ? [
                const Cusp('Cúspide mesiovestibular', 0.42, 0.42, 1.0),
                const Cusp('Cúspide distovestibular', -0.45, 0.42, 0.9, 0.3),
                const Cusp('Cúspide mesiopalatina', 0.36, -0.4, 1.0, 0.37),
                if (p != 8) Cusp('Cúspide distopalatina', -0.48, -0.46, p == 6 ? 0.66 : 0.5, 0.26),
              ]
            : [
                const Cusp('Cúspide mesiovestibular', 0.5, 0.42, 0.86),
                Cusp('Cúspide distovestibular', p == 6 ? 0.0 : -0.42, 0.46, 0.8),
                if (p == 6) const Cusp('Cúspide distal', -0.58, 0.3, 0.66, 0.26),
                const Cusp('Cúspide mesiolingual', 0.45, -0.42, 1.0),
                const Cusp('Cúspide distolingual', -0.32, -0.42, 0.95),
              ];
    }
    // Raíces y conductos (configuración más frecuente).
    final ra = d.mdc / 2, rb = d.blc / 2;
    switch ((up, p)) {
      case (true, 4):
        trunk = 6.0;
        roots = [
          RootDef('Raíz vestibular', 0, rb * 0.48, 0, rb * 0.62, rootLen, ra * 0.82, rb * 0.42, const [('Conducto vestibular', 0, 0)]),
          RootDef('Raíz palatina', 0, -rb * 0.48, 0, -rb * 0.62, rootLen, ra * 0.8, rb * 0.42, const [('Conducto palatino', 0, 0)]),
        ];
      case (true, 6 || 7 || 8):
        final spread = p == 6 ? 1.0 : (p == 7 ? 0.65 : 0.35);
        final short = p == 8 ? 1.5 : 0.0;
        trunk = 4.0;
        roots = [
          RootDef(
            'Raíz mesiovestibular',
            ra * 0.48,
            rb * 0.42,
            ra * (0.48 + 0.12 * spread),
            rb * (0.42 + 0.22 * spread),
            rootLen - 1 - short,
            ra * 0.42,
            rb * 0.5,
            [const ('MV1', 0, 0.9), if (p == 6) const ('MV2', 0, -0.9)],
          ),
          RootDef(
            'Raíz distovestibular',
            -ra * 0.5,
            rb * 0.42,
            -ra * (0.5 + 0.18 * spread),
            rb * (0.42 + 0.2 * spread),
            rootLen - 1.5 - short,
            ra * 0.36,
            rb * 0.4,
            const [('DV', 0, 0)],
          ),
          RootDef('Raíz palatina', 0, -rb * 0.45, 0, -rb * (0.45 + 0.4 * spread), rootLen - short, ra * 0.46, rb * 0.42, const [
            ('Palatino', 0, 0),
          ]),
        ];
      case (false, 6 || 7 || 8):
        final spread = p == 6 ? 1.0 : (p == 7 ? 0.6 : 0.3);
        trunk = p == 6 ? 3.5 : 4.0;
        roots = [
          RootDef('Raíz mesial', ra * 0.5, 0, ra * (0.5 - 0.1 + 0.1 * spread) - 0.6, 0, rootLen, ra * 0.42, rb * 0.86, const [
            ('MV', 0, 1.3),
            ('ML', 0, -1.3),
          ]),
          RootDef('Raíz distal', -ra * 0.52, 0, -ra * (0.52 + 0.22 * spread), 0, rootLen - 0.8, ra * 0.4, rb * 0.78, const [
            ('Distal', 0, 0),
          ]),
        ];
      default:
        trunk = 0;
        final curve = switch (cls) {
          ToothClass.incisor => up && p == 2 ? -1.0 : -0.3,
          ToothClass.canine => -0.5,
          _ => -0.4,
        };
        roots = [
          RootDef('Raíz', 0, 0, curve, 0, rootLen, ra, rb, const [('Conducto', 0, 0)]),
        ];
    }
  }

  // ---------------------------------------------------------------- corona

  double _ease(double x) => math.sin(x.clamp(0.0, 1.0) * math.pi / 2);

  /// Semiejes de la corona a una fracción t de su altura (0 = cuello, 1 = borde oclusal).
  (double, double) crownWidths(double t) {
    final d = dims;
    final a = t < tc ? d.mdc / 2 + (d.md - d.mdc) / 2 * _ease(t / tc) : d.md / 2 * (1 - kmd * math.pow((t - tc) / (1 - tc), 1.3));
    final b = t < tb ? d.blc / 2 + (d.bl - d.blc) / 2 * _ease(t / tb) : d.bl / 2 * (1 - kbl * math.pow((t - tb) / (1 - tb), 1.25));
    return (a, b);
  }

  /// Altura oclusal/incisal (z, mm) en coordenadas normalizadas del contorno superior.
  double crownHeight(double u, double v) {
    switch (cls) {
      case ToothClass.incisor:
        return crownLen - 0.9 * math.pow(u.abs(), 4) - 0.3 * math.max(0, -v);
      case ToothClass.canine:
        return crownLen - 2.6 * math.pow(u.abs(), 1.3) - 0.5 * v * v;
      case ToothClass.premolar:
      case ToothClass.molar:
        var g = 0.0;
        for (final c in cusps) {
          final du = u - c.u, dv = v - c.v;
          g = math.max(g, c.w * math.exp(-(du * du + dv * dv) / (2 * c.s * c.s)));
        }
        // Rebordes marginales y crestas: el contorno de la cara oclusal queda
        // por encima de la fosa central.
        final rr = math.pow(math.pow(u.abs(), n) + math.pow(v.abs(), n), 1 / n).toDouble();
        final rim = 0.55 * ((rr - 0.5) / 0.4).clamp(0.0, 1.0);
        return crownLen - fossa + fossa * math.max(g, rim * (1 - 0.25 * rr));
    }
  }

  /// Relieve oclusal normalizado (1 en cúspides y rebordes, 0 en surcos y fosas).
  double occlusalRelief(double u, double v) {
    if (cls == ToothClass.incisor || cls == ToothClass.canine) return 1;
    var g = 0.0;
    for (final c in cusps) {
      final du = u - c.u, dv = v - c.v;
      g = math.max(g, c.w * math.exp(-(du * du + dv * dv) / (2 * c.s * c.s)));
    }
    final rr = math.pow(math.pow(u.abs(), n) + math.pow(v.abs(), n), 1 / n).toDouble();
    final rim = 0.55 * ((rr - 0.5) / 0.4).clamp(0.0, 1.0);
    return math.max(g, rim * (1 - 0.25 * rr));
  }

  /// Caché de colores por vértice (clave: malla y material).
  final paintCache = <Object, Float32List>{};

  /// Corona (esmalte) o su núcleo de dentina ([inset] > 0).
  /// Corona con reducción [inset] axial y [occlusalInset] oclusal; [margin] es
  /// la fracción de la reducción axial que queda en el cuello (línea de terminación).
  Mesh crownMesh({double inset = 0, double occlusalInset = 0, double margin = 0.1}) =>
      _crown(inset: inset, occlusalInset: occlusalInset, margin: margin);

  Mesh _crown({double inset = 0, double occlusalInset = 0, double scale = 1, double margin = 0.1}) {
    final seg = _seg;
    final sideRings = (14 * detail).round().clamp(5, 20);
    final capRings = (9 * detail).round().clamp(4, 14);
    final (ta, tb1) = crownWidths(1);
    final mb = MeshBuilder();
    final rings = <List<int>>[];
    final edge = <(double, double, double)>[]; // (x, y, zEdge) del contorno superior
    for (var k = 0; k < seg; k++) {
      final th = 2 * math.pi * k / seg;
      final (ux, uy) = superellipse(th, 1, 1, n);
      edge.add((ux, uy, crownHeight(ux, uy) - occlusalInset));
    }
    double inS(double t) => inset * (margin + (1 - margin) * _ease(t / 0.5));
    for (var r = 0; r <= sideRings; r++) {
      final t = r / sideRings;
      final ring = <int>[];
      for (var k = 0; k < seg; k++) {
        final (ux, uy, ze) = edge[k];
        final z = t * ze;
        // Para el núcleo, el ancho se toma del esmalte a la misma altura absoluta.
        final te = inset != 0 ? (z / (ze + occlusalInset)).clamp(0.0, 1.0) : t;
        final (a, b) = crownWidths(te);
        final ins = inS(te);
        ring.add(mb.vertex(ux * math.max(a - ins, 0.3) * scale, uy * math.max(b - ins, 0.3) * scale, z));
      }
      rings.add(ring);
    }
    final topA = math.max(ta - inS(1), 0.3) * scale, topB = math.max(tb1 - inS(1), 0.3) * scale;
    for (var j = 1; j < capRings; j++) {
      final s = 1 - j / capRings;
      final ring = <int>[];
      for (var k = 0; k < seg; k++) {
        final (ux, uy, _) = edge[k];
        ring.add(mb.vertex(ux * s * topA, uy * s * topB, crownHeight(ux * s, uy * s) - occlusalInset));
      }
      rings.add(ring);
    }
    mb.loft(rings);
    mb.fan(rings.last, mb.vertex(0, 0, crownHeight(0, 0) - occlusalInset), up: true);
    return mb.build();
  }

  bool insideCrown(double x, double y, double z, {double inset = 0, double occlusalInset = 0}) {
    if (z < 0 || z > crownLen + 0.2) return false;
    final t = (z / crownLen).clamp(0.0, 1.0);
    var (a, b) = crownWidths(t);
    a -= inset;
    b -= inset;
    if (!insideSuperellipse(x, y, a, b, n)) return false;
    final (ta, tb1) = crownWidths(1);
    final u = (x / ta).clamp(-1.0, 1.0), v = (y / tb1).clamp(-1.0, 1.0);
    return z <= crownHeight(u, v) - occlusalInset;
  }

  // ---------------------------------------------------------------- raíces

  /// Estrechamiento de la raíz hacia el ápice, con ápice romo.
  double _taper(double s) => (1 - 0.58 * math.pow(s, 1.7)) * math.sqrt(math.max(0, 1 - math.pow(s, 9)));

  /// Centro y semiejes de una raíz a la altura relativa s (0 = inicio, 1 = ápice).
  (double z, double cx, double cy, double a, double b) rootAt(RootDef r, double s, {double grow = 0}) {
    final z0 = multiRoot ? -trunk + 1.5 : 0.0;
    final z = z0 + (-(r.len + grow) - z0) * s;
    final e = math.pow(s, 1.3).toDouble();
    final cx = r.x0 + (r.x1 - r.x0) * e, cy = r.y0 + (r.y1 - r.y0) * e;
    final tp = _taper(s);
    return (z, cx, cy, math.max((r.md + grow) * tp, 0.02), math.max((r.bl + grow) * tp, 0.02));
  }

  Mesh _roots({double grow = 0, double shrink = 1, double zTop = 0}) {
    final out = <Mesh>[];
    final rings = (22 * detail).round().clamp(8, 30);
    final seg = (_seg * 0.8).round();
    if (multiRoot) {
      // Tronco radicular: pared y techo de la furca por separado (sin
      // promediar normales en la arista) y con triángulos pequeños.
      double wa(double s) => (dims.mdc / 2 * (1 - 0.06 * s) + grow) * shrink;
      double wb(double s) => (dims.blc / 2 * (1 - 0.06 * s) + grow) * shrink;
      out.add(loftAlong(
        8,
        (s) => (zTop + (-trunk - zTop) * s, 0, 0, wa(s), wb(s)),
        segments: seg,
        n: n,
        capStart: false,
        capEnd: false,
      ));
      out.add(disk(-trunk, wa(1), wb(1), n, segments: seg, rings: 7, up: false));
    }
    for (final r in roots) {
      // Una sola raíz: comienza en zTop (p. ej. el ligamento empieza bajo la cresta).
      final s0 = multiRoot ? 0.0 : (-zTop / (r.len + grow)).clamp(0.0, 0.5);
      out.add(
        loftAlong(
          rings,
          (s) {
            final (z, cx, cy, a, b) = rootAt(r, s0 + (1 - s0) * s, grow: grow);
            return (s == 0 && !multiRoot ? zTop : z, cx, cy, a * shrink, b * shrink);
          },
          segments: seg,
          n: multiRoot ? 2.2 : n,
          capStart: false,
        ),
      );
    }
    return Mesh.merge(out);
  }

  bool insideRoot(double x, double y, double z, {double grow = 0}) {
    if (z > 0) return false;
    if (multiRoot && z >= -trunk) {
      return insideSuperellipse(x, y, dims.mdc / 2 + grow, dims.blc / 2 + grow, n);
    }
    for (final r in roots) {
      final z0 = multiRoot ? -trunk + 1.5 : 0.0;
      final s = (z0 - z) / (z0 + r.len + grow);
      if (s < 0 || s > 1) continue;
      final (_, cx, cy, a, b) = rootAt(r, s, grow: grow);
      if (insideSuperellipse(x - cx, y - cy, a, b, 2.2)) return true;
    }
    return false;
  }

  /// ¿El punto está dentro del diente (corona o raíz)?
  bool inside(double x, double y, double z) => insideCrown(x, y, z) || insideRoot(x, y, z);

  /// ¿El punto está dentro del núcleo de dentina?
  bool insideDentin(double x, double y, double z) => insideCrown(x, y, z, inset: eAx, occlusalInset: eOcc) || insideRoot(x, y, z);

  // ---------------------------------------------------------------- pulpa

  double get pulpFloor => multiRoot ? -trunk * 0.35 : -1.5;
  double get pulpRoof =>
      crownLen *
      switch (cls) {
        ToothClass.incisor || ToothClass.canine => 0.42,
        ToothClass.premolar => 0.3,
        // En molares el techo de la cámara queda cerca de la unión amelocementaria.
        ToothClass.molar => 0.17,
      };

  (double, double) get _pulpWidths => switch (cls) {
    ToothClass.incisor => (dims.mdc * 0.26, dims.blc * 0.15),
    ToothClass.canine => (dims.mdc * 0.2, dims.blc * 0.2),
    ToothClass.premolar => (dims.mdc * 0.17, dims.blc * 0.3),
    ToothClass.molar => (dims.mdc * 0.28, dims.blc * 0.25),
  };

  double _pulpHorns(double u, double v) {
    switch (cls) {
      case ToothClass.incisor:
        return 1.3 * math.max(0, math.pow(u.abs(), 2) - 0.1);
      case ToothClass.canine:
        return 1.4 * math.exp(-(u * u + v * v) / 0.18);
      case _:
        var g = 0.0;
        for (final c in cusps) {
          final du = u - c.u, dv = v - c.v;
          g = math.max(g, c.w * math.exp(-(du * du + dv * dv) / (2 * 0.22 * 0.22)));
        }
        return 1.5 * g;
    }
  }

  /// Cámara pulpar con cuernos bajo las cúspides.
  Mesh pulpChamber({double scale = 1}) {
    final (pa, pb) = _pulpWidths;
    final seg = (_seg * 0.7).round();
    final mb = MeshBuilder();
    final rings = <List<int>>[];
    final floor = pulpFloor, roof = pulpRoof;
    const side = 8, cap = 6;
    for (var r = 0; r <= side; r++) {
      final t = r / side;
      final z = floor + (roof - floor) * t;
      // Una raíz: la cámara se estrecha hacia el conducto.
      final narrow = multiRoot ? 1.0 : (0.35 + 0.65 * _ease(t * 1.6));
      final ring = <int>[];
      for (var k = 0; k < seg; k++) {
        final th = 2 * math.pi * k / seg;
        final (x, y) = superellipse(th, pa * narrow * scale, pb * narrow * scale, multiRoot ? 2.6 : 2.2);
        ring.add(mb.vertex(x, y, z));
      }
      rings.add(ring);
    }
    for (var j = 1; j < cap; j++) {
      final s = 1 - j / cap;
      final ring = <int>[];
      for (var k = 0; k < seg; k++) {
        final th = 2 * math.pi * k / seg;
        final (ux, uy) = superellipse(th, 1, 1, multiRoot ? 2.6 : 2.2);
        ring.add(
          mb.vertex(ux * s * pa * scale, uy * s * pb * scale, roof + 0.4 * (1 - s * s) + _pulpHorns(ux * s * 1.4, uy * s * 1.4) * scale),
        );
      }
      rings.add(ring);
    }
    mb.loft(rings);
    mb.fan(rings.last, mb.vertex(0, 0, roof + 0.4 + _pulpHorns(0, 0)), up: true);
    mb.fan(rings.first, mb.vertex(0, 0, floor), up: false);
    return mb.build();
  }

  bool insidePulpChamber(double x, double y, double z) {
    final (pa, pb) = _pulpWidths;
    if (z < pulpFloor || z > pulpRoof + 2.2) return false;
    if (!insideSuperellipse(x, y, pa, pb, 2.4)) return false;
    return z <= pulpRoof + 0.4 + _pulpHorns(x / pa, y / pb);
  }

  /// Trayectorias de los conductos (orificio → 0,6 mm antes del ápice).
  List<(String, List<(double, double, double)>)> canalPaths() {
    final out = <(String, List<(double, double, double)>)>[];
    for (final r in roots) {
      for (final (name, dx, dy) in r.canals) {
        final pts = <(double, double, double)>[];
        const steps = 18;
        final sEnd = 1 - 0.6 / r.len;
        // Una raíz: el conducto nace dentro de la cámara, que se estrecha hacia apical.
        final s0 = multiRoot ? 0.0 : -(pulpFloor + 0.5) / r.len;
        for (var i = 0; i <= steps; i++) {
          final s = i / steps;
          final (z, cx, cy, _, _) = rootAt(r, s0 + (sEnd - s0) * s);
          final f = 1 - 0.55 * s;
          if (multiRoot && i == 0) {
            pts.add((r.x0 + dx, r.y0 + dy, pulpFloor + 0.3));
          } else {
            pts.add((cx + dx * f, cy + dy * f, z));
          }
        }
        out.add((name, pts));
      }
    }
    return out;
  }

  double canalRadius(String name, double s) {
    final big = name == 'Palatino' || name == 'Distal' || name.startsWith('Conducto');
    final r0 = big ? 0.55 : 0.42;
    return r0 * (1 - 0.72 * s) + 0.08;
  }

  Mesh canals({double widen = 1}) =>
      Mesh.merge([for (final (name, path) in canalPaths()) tube(path, (s) => canalRadius(name, s) * widen, segments: 10)]);

  // ---------------------------------------------------------------- periodonto

  double get maxRootLen => roots.map((r) => r.len).reduce(math.max);

  /// Semiancho mesiodistal del bloque de hueso (caras cortadas a mitad del
  /// espacio con los dientes vecinos).
  double get boneHalfMd => dims.md / 2 + 0.6;

  /// Contorno externo del proceso alveolar a [depth] mm bajo la cresta: la
  /// cortical es delgada en la cresta y el proceso se ensancha hacia apical.
  (double, double) boneWidths(double depth) => (boneHalfMd, dims.blc / 2 + 0.9 + 1.4 * smoothstepD(0, 9, depth));

  /// Altura del festoneado (mm) en las caras proximales: la cresta ósea y la
  /// encía suben entre los dientes siguiendo la curvatura de la unión
  /// amelocementaria (mayor en anteriores que en molares).
  double get scallopHeight => switch (cls) {
    ToothClass.incisor => 2.6,
    ToothClass.canine => 2.2,
    ToothClass.premolar => 1.6,
    ToothClass.molar => 1.1,
  };

  /// 0 en vestibular/lingual y 1 en las caras proximales.
  double proximal(double x) => smoothstepD(0.3, 0.95, (x / boneHalfMd).abs());

  /// Altura de la cresta ósea en (x, y).
  double crestAt(double x, double y, double crest) => crest + 0.85 * scallopHeight * proximal(x);

  /// Proceso alveolar como bloque: caras mesial y distal planas (cortadas),
  /// corticales vestibular y lingual redondeadas, cresta festoneada y alvéolo
  /// abierto donde pasa la raíz.
  Mesh bone({double crest = -1.8, Volume? minus}) {
    final bottom = -(maxRootLen + 3.5);
    final base = loftAlong(
      24,
      (s) {
        final z = crest + (bottom - crest) * s;
        final (a, b) = boneWidths(crest - z);
        return (z, 0, 0, a, b);
      },
      segments: (_seg * 1.4).round(),
      n: 9,
      ny: 2.3,
      capRings: 8,
    );
    // Festoneado: se elevan la tapa y la parte alta de las caras proximales.
    final pos = Float32List.fromList(base.positions);
    for (var i = 0; i < pos.length; i += 3) {
      final z = pos[i + 2];
      final w = smoothstepD(crest - 4, crest, z);
      pos[i + 2] = z + (crestAt(pos[i], pos[i + 1], crest) - crest) * w;
    }
    var m = Mesh(pos, base.indices);
    // Alvéolo: la tapa superior del hueso se abre donde pasa la raíz.
    final socketZ = math.min(crest, -0.05);
    m = m.carve((x, y, z) => z < crestAt(x, y, crest) - 0.05 || !insideRoot(x, y, socketZ, grow: 0.2));
    if (minus != null) m = m.carve((x, y, z) => !minus.contains(x, y, z));
    return m;
  }

  /// Encía: margen festoneado que sigue el cuello (con papilas proximales),
  /// borde en filo de cuchillo y cobertura del proceso alveolar.
  Mesh gingiva({double margin = 1.0, double crest = -1.8, double swell = 0, double recession = 0}) {
    final top = margin - recession;
    final seg = (_seg * 1.2).round();
    final pap = scallopHeight * (1 - 0.5 * (recession / 3).clamp(0.0, 1.0));
    // Puntos de cada nivel: 3 = sobre el hueso (dz bajo la cresta), 2 = sobre
    // la cresta, 1 = encía marginal externa, 0 = margen en filo.
    List<(double, double, double)> level(int kind, double dz) {
      final pts = <(double, double, double)>[];
      for (var k = 0; k < seg; k++) {
        final th = 2 * math.pi * k / seg;
        final (ux, uy) = superellipse(th, 1, 1, n);
        // Factor proximal según el ángulo (1 en mesial y distal).
        final pf = smoothstepD(0.45, 0.97, ux.abs());
        final zm = top + pap * pf; // margen gingival en este punto
        if (kind <= 1) {
          final z = kind == 0 ? zm : zm - 0.45 - 0.5 * pf;
          final t = (math.max(z, 0) / crownLen).clamp(0.0, 1.0);
          final (ca, cb) = z >= 0 ? crownWidths(t) : (dims.mdc / 2, dims.blc / 2);
          final off = kind == 0 ? 0.06 : 0.75 + swell;
          // Sin pasar el corte mesial/distal del bloque (evita pliegues).
          final gx = (ux * (ca + off)).clamp(-boneHalfMd - 0.25, boneHalfMd + 0.25);
          pts.add((gx, uy * (cb + off), z));
        } else {
          final (a, b) = boneWidths(math.max(-dz, 0));
          // En mesial y distal la encía cubre el corte del bloque con poco grosor.
          final (bx, by) = superellipse2(th, a + 0.3, b + 0.9 + swell, 9, 2.3);
          final zc = crestAt(bx, by, crest);
          final z = kind == 2 ? math.min(zc + 0.3, zm - 1.2) : crest + dz + (zc - crest) * smoothstepD(-3.5, -1.0, dz) * 0.6;
          pts.add((bx, by, z));
        }
      }
      return pts;
    }

    List<(double, double, double)> mix(List<(double, double, double)> a, List<(double, double, double)> b, double t) => [
          for (var k = 0; k < a.length; k++)
            (a[k].$1 + (b[k].$1 - a[k].$1) * t, a[k].$2 + (b[k].$2 - a[k].$2) * t, a[k].$3 + (b[k].$3 - a[k].$3) * t),
        ];

    final l2 = level(2, 0.3), l1 = level(1, 0);
    // De abajo (mucosa) hacia arriba (margen), con anillos intermedios para
    // que los triángulos sean pequeños (mejor orden de dibujo).
    final levels = [
      for (final dz in [-4.2, -3.5, -2.8, -2.1, -1.4, -0.7]) level(3, dz),
      l2,
      mix(l2, l1, 0.33),
      mix(l2, l1, 0.66),
      l1,
      level(0, 0),
    ];
    final mb = MeshBuilder();
    final all = [
      for (final lv in levels) [for (final (x, y, z) in lv) mb.vertex(x, y, z)],
    ];
    mb.loft(all);
    return mb.build();
  }

  // ---------------------------------------------------------------- escena

  /// Orientación final: superiores con la corona hacia abajo; el lado
  /// izquierdo es la imagen especular del derecho.
  (List<double>, bool) get orientation {
    // Vista vestibular: mesial hacia la derecha en el lado derecho del paciente.
    final mx = info.right ? -1.0 : 1.0;
    final mz = info.upper ? -1.0 : 1.0;
    // Con determinante negativo (espejo) se invierte el orden de los vértices.
    return ([mx, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, mz], mx * mz < 0);
  }

  Mesh orient(Mesh m) {
    final (mat, mirror) = orientation;
    final t = m.transformed(mat);
    return mirror ? t.reversedWinding() : t;
  }

  SceneLabel orientLabel(String layer, String text, double x, double y, double z, {bool minor = false}) {
    final (m, _) = orientation;
    return SceneLabel(layer, text, m[0] * x, m[4] * y, m[8] * z, minor: minor);
  }

  static const layerDefs = [
    LayerDef('enamel', 'Esmalte', TissueColors.enamel),
    LayerDef('dentin', 'Dentina', TissueColors.dentin),
    LayerDef('pulp', 'Pulpa y conductos', TissueColors.pulp),
    LayerDef('cementum', 'Cemento', TissueColors.cementum),
    LayerDef('pdl', 'Ligamento periodontal', TissueColors.pdl, visible: false, opacity: 0.55),
    LayerDef('bone', 'Hueso alveolar', TissueColors.bone, opacity: 0.25),
    LayerDef('gingiva', 'Encía', TissueColors.gingiva, opacity: 0.3),
  ];

  late final Mesh enamelMesh = _crown();
  late final Mesh dentinCrownMesh = _crown(inset: eAx, occlusalInset: eOcc);
  late final Mesh rootMesh = _roots();
  // La dentina radicular continúa la coronaria sin escalón en el cuello.
  late final Mesh rootDentinMesh = _roots(shrink: 1 - 0.1 * eAx / (dims.mdc / 2), zTop: 0);
  late final Mesh pulpMesh = pulpChamber();
  late final Mesh canalMesh = canals();
  late final Mesh pdlMesh = _roots(grow: 0.22, zTop: -1.5);

  /// Ligamento periodontal desde una cresta ósea [top] (más apical si hay pérdida ósea).
  Mesh pdl({double top = -1.5}) => top == -1.5 ? pdlMesh : _roots(grow: 0.22, zTop: top);

  /// Escena anatómica completa, con materiales realistas.
  Scene3D anatomyScene() {
    ScenePart part(String layer, Mesh mesh, Color color, {bool closed = true}) => paintedPart(this, layer, mesh, color, closed: closed);
    return Scene3D(
      layers: layerDefs,
      parts: [
        part('bone', bone(), TissueColors.bone),
        part('gingiva', gingiva(), TissueColors.gingiva, closed: false),
        part('pdl', pdlMesh, TissueColors.pdl),
        part('cementum', rootMesh, TissueColors.cementum),
        part('dentin', Mesh.merge([dentinCrownMesh, rootDentinMesh]), TissueColors.dentin),
        part('pulp', Mesh.merge([pulpMesh, canalMesh]), TissueColors.pulp),
        part('enamel', enamelMesh, TissueColors.enamel),
      ],
      labels: anatomyLabels(),
    );
  }

  List<SceneLabel> anatomyLabels() {
    final d = dims;
    final labels = <SceneLabel>[
      orientLabel('enamel', 'Esmalte', d.md * 0.18, d.bl / 2 * 0.86, crownLen * 0.62),
      orientLabel('dentin', 'Dentina', -d.mdc * 0.2, d.blc / 2 - eAx - 0.2, crownLen * 0.35),
      orientLabel('pulp', 'Cámara pulpar', 0, 0, (pulpFloor + pulpRoof) / 2),
      orientLabel('cementum', 'Cemento (raíz)', 0, d.blc / 2 * 0.8, -rootLen * 0.35),
      orientLabel('enamel', 'Unión amelocementaria', d.mdc / 2, 0, 0),
      orientLabel('pdl', 'Ligamento periodontal', -d.mdc / 2 - 0.2, 0, -rootLen * 0.55),
      orientLabel('bone', 'Hueso alveolar', d.md / 2 + 0.9, 0, -rootLen * 0.75),
      orientLabel('gingiva', 'Encía', 0, d.blc / 2 + 1.4, -0.6),
    ];
    for (final (name, path) in canalPaths()) {
      final mid = path[(path.length * 0.55).round()];
      labels.add(orientLabel('pulp', name.startsWith('Conducto') ? name : 'Conducto $name', mid.$1, mid.$2, mid.$3, minor: true));
    }
    for (final r in roots) {
      final (z, cx, cy, _, _) = rootAt(r, 1);
      labels.add(orientLabel('cementum', multiRoot ? 'Ápice ${r.name.replaceFirst('Raíz ', '')}' : 'Ápice', cx, cy, z, minor: true));
    }
    if (multiRoot) labels.add(orientLabel('cementum', 'Furca', 0, d.blc / 2 * 0.9, -trunk, minor: true));
    for (final c in cusps) {
      final (ta, tb1) = crownWidths(1);
      labels.add(orientLabel('enamel', c.name, c.u * ta, c.v * tb1, crownHeight(c.u, c.v), minor: true));
    }
    if (cls == ToothClass.incisor) labels.add(orientLabel('enamel', 'Borde incisal', 0, 0, crownLen, minor: true));
    if (cls == ToothClass.canine) labels.add(orientLabel('enamel', 'Cúspide', 0, 0, crownLen, minor: true));
    return labels;
  }
}

/// Interpolación suave entre [e0] y [e1] (0 a 1).
double smoothstepD(double e0, double e1, double x) {
  final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Volumen para restar material (caries, preparaciones, accesos).
abstract class Volume {
  const Volume();
  bool contains(double x, double y, double z);
  Mesh surface();
}

class EllipsoidVolume extends Volume {
  const EllipsoidVolume(this.cx, this.cy, this.cz, this.rx, this.ry, this.rz);
  final double cx, cy, cz, rx, ry, rz;
  @override
  bool contains(double x, double y, double z) {
    final a = (x - cx) / rx, b = (y - cy) / ry, c = (z - cz) / rz;
    return a * a + b * b + c * c <= 1;
  }

  @override
  Mesh surface() => ellipsoid(cx, cy, cz, rx, ry, rz, segments: 28, rings: 16);
}

/// Prisma de sección superelíptica a lo largo del eje z (de z0 a z1).
class PrismVolume extends Volume {
  const PrismVolume(this.cx, this.cy, this.ra, this.rb, this.z0, this.z1, {this.n = 2.4, this.taper = 1});
  final double cx, cy, ra, rb, z0, z1, n;

  /// Escala del contorno en z0 respecto a z1 (< 1: paredes expulsivas).
  final double taper;
  double _f(double z) => taper + (1 - taper) * ((z - z0) / (z1 - z0)).clamp(0.0, 1.0);
  @override
  bool contains(double x, double y, double z) => z >= z0 && z <= z1 && insideSuperellipse(x - cx, y - cy, ra * _f(z), rb * _f(z), n);

  @override
  Mesh surface() => loftAlong(
    8,
    (s) {
      final z = z0 + (z1 - z0) * s;
      return (z, cx, cy, ra * _f(z), rb * _f(z));
    },
    segments: 40,
    n: n,
  );
}

extension MeshWinding on Mesh {
  /// Invierte el orden de los vértices sin tocar las normales (tras un espejo).
  Mesh reversedWinding() {
    final idx = Int32List.fromList(indices);
    for (var t = 0; t < idx.length; t += 3) {
      final s = idx[t + 1];
      idx[t + 1] = idx[t + 2];
      idx[t + 2] = s;
    }
    return Mesh(positions, idx, normals);
  }
}
