import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../core/content/teeth.dart';
import '../engine/materials.dart';
import '../engine/mesh.dart';
import '../engine/renderer.dart';
import 'tooth_model.dart';

/// Colores de instrumentos y estados usados en los procedimientos.
abstract final class AtlasColors {
  static const plaque = Color(0xFFE6D98F);
  static const chamberWall = Color(0xFFC9A66B);
  static const gingivitis = Color(0xFFD9505E);
  static const etch = Color(0xFF2F7DD1);
  static const isoRed = Color(0xFFD32F2F);
  static const stopColor = Color(0xFF263238);
  static const steel = Color(0xFFB8C0C8);
  static const probeBand = Color(0xFF1F2933);
  static const osteotomy = Color(0xFFC7B08A);
  static const abutment = Color(0xFFB0BEC5);
  static const increment2 = Color(0xFFE6D6B0);
}

/// Pieza de escena con material y textura procedural realista, en el marco
/// local del diente [m] (se orienta aquí).
///
/// Colores de referencia: esmalte más cálido en el cuello (la dentina se
/// transparenta donde el esmalte es delgado) y translúcido en bordes
/// incisales; fisuras con pigmentación; pulpa vascularizada; hueso
/// trabecular; encía marginal, adherida con punteado y mucosa alveolar más
/// roja (Newman y Carranza; Berkovitz, Oral Anatomy, Histology and Embryology).
/// [interior]: paredes de cavidades vistas desde dentro (más luz envolvente).
ScenePart paintedPart(ToothModel m, String layer, Mesh local, Color color, {bool closed = false, bool interior = false}) {
  var (surface, painter) = _materialFor(m, layer, color);
  if (interior) surface = surface.copyWith(wrap: 0.9, ambient: 0.14, gloss: surface.gloss * 0.4);
  final key = (local.positions, color.toARGB32());
  final colors = painter == null ? null : (m.paintCache[key] ??= shadeCavities(local, paintVertices(local, painter)));
  return ScenePart(layer, m.orient(local), color, surface: surface, colors: colors, closed: closed);
}

(Surface, Rgb Function(double, double, double)?) _materialFor(ToothModel m, String layer, Color color) {
  final c = color.toARGB32();
  final base = rgbOf(c);
  final p = _Painter(m);
  Rgb Function(double, double, double) g(double amount, [double scale = 1.4]) =>
      (x, y, z) => grain(base, x, y, z, amount: amount, scale: scale);
  return switch (c) {
    _ when c == TissueColors.enamel.toARGB32() => (Surface.enamel, p.enamel),
    _ when c == TissueColors.ceramic.toARGB32() => (Surface.ceramic, p.ceramic),
    _ when c == TissueColors.dentin.toARGB32() => (Surface.dentin, (x, y, z) => p.dentin(x, y, z, base)),
    _ when c == AtlasColors.chamberWall.toARGB32() => (Surface.dentin, (x, y, z) => p.dentin(x, y, z, base)),
    _ when c == TissueColors.pulp.toARGB32() => (Surface.pulp, (x, y, z) => p.pulp(x, y, z, base)),
    _ when c == TissueColors.inflamed.toARGB32() => (Surface.pulp, (x, y, z) => p.pulp(x, y, z, base, vessels: 0.7)),
    _ when c == TissueColors.necrotic.toARGB32() => (Surface.matte, g(0.12, 2.2)),
    _ when c == TissueColors.cementum.toARGB32() => (Surface.cementum, p.cementum),
    _ when c == TissueColors.pdl.toARGB32() => (Surface.soft, p.pdl),
    _ when c == TissueColors.bone.toARGB32() || c == AtlasColors.osteotomy.toARGB32() => (Surface.bone, (x, y, z) => p.bone(x, y, z, base)),
    _ when c == TissueColors.gingiva.toARGB32() => (Surface.gingiva, (x, y, z) => p.gingiva(x, y, z)),
    _ when c == AtlasColors.gingivitis.toARGB32() => (Surface.gingiva, (x, y, z) => p.gingiva(x, y, z, inflamed: true)),
    _ when c == TissueColors.composite.toARGB32() || c == AtlasColors.increment2.toARGB32() => (Surface.composite, g(0.025)),
    _ when c == TissueColors.acrylic.toARGB32() => (Surface.plastic, g(0.03)),
    _ when c == TissueColors.titanium.toARGB32() || c == AtlasColors.abutment.toARGB32() => (Surface.metallic, p.brushed(base)),
    _ when c == TissueColors.file.toARGB32() || c == AtlasColors.steel.toARGB32() => (Surface.metallic, p.brushed(base)),
    _ when c == TissueColors.gutta.toARGB32() => (Surface.rubber, g(0.05, 2)),
    _ when c == TissueColors.irrigant.toARGB32() || c == AtlasColors.etch.toARGB32() => (Surface.fluid, null),
    _ when c == TissueColors.adhesive.toARGB32() => (Surface.fluid, null),
    _ when c == TissueColors.caries.toARGB32() => (Surface.matte, p.caries),
    _ when c == TissueColors.lesion.toARGB32() => (Surface.soft, g(0.12, 1.2)),
    _ when c == TissueColors.calculus.toARGB32() || c == AtlasColors.plaque.toARGB32() => (Surface.matte, g(0.14, 3)),
    _ when layer == 'caries' => (Surface.matte, g(0.04, 3)),
    _ => (Surface.plastic, null),
  };
}

class _Painter {
  _Painter(this.m);
  final ToothModel m;

  static const _cervical = (0.9, 0.82, 0.66);
  static const _body = (0.96, 0.94, 0.88);
  static const _incisal = (0.8, 0.85, 0.9);
  static const _stain = (0.66, 0.55, 0.4);

  /// Esmalte: gradiente cervical → medio → incisal, fisuras pigmentadas y
  /// periquimatías apenas marcadas.
  Rgb enamel(double x, double y, double z) {
    final t = (z / m.crownLen).clamp(0.0, 1.0);
    var c = mixRgb(_cervical, _body, smoothstep(0.0, 0.45, t));
    final (ta, tb) = m.crownWidths(1);
    final u = (x / ta).clamp(-1.0, 1.0), v = (y / tb).clamp(-1.0, 1.0);
    if (m.cls == ToothClass.incisor || m.cls == ToothClass.canine) {
      c = mixRgb(c, _incisal, 0.75 * smoothstep(0.8, 1.0, t));
    } else {
      final relief = m.occlusalRelief(u, v);
      final occl = smoothstep(0.62, 0.82, t);
      final fissure = smoothstep(0.5, 0.15, relief) * occl;
      c = mixRgb(c, _stain, 0.6 * fissure);
      c = scaleRgb(c, 1 - 0.3 * fissure);
      c = mixRgb(c, _incisal, 0.3 * smoothstep(0.7, 1.0, relief) * occl);
    }
    final bands = 1 + 0.012 * math.sin(z * 9) * (1 - t);
    return grain(scaleRgb(c, bands), x, y, z, amount: 0.022, scale: 1.8);
  }

  Rgb ceramic(double x, double y, double z) {
    final c = enamel(x, y, z);
    return mixRgb(c, (0.98, 0.97, 0.94), 0.35);
  }

  Rgb dentin(double x, double y, double z, Rgb base) {
    // Dentina más saturada cerca de la pulpa y con veteado leve de túbulos.
    final streak = 0.03 * math.sin(z * 4 + 3 * fbm(x * 0.8, y * 0.8, z * 0.8));
    return grain(scaleRgb(base, 1 + streak), x, y, z, amount: 0.04, scale: 1.6);
  }

  Rgb pulp(double x, double y, double z, Rgb base, {double vessels = 0.45}) {
    final n = fbm(x * 2.2, y * 2.2, z * 0.7, octaves: 3);
    final vein = smoothstep(0.06, 0.0, (n - 0.5).abs());
    final c = mixRgb(base, (0.5, 0.06, 0.12), vessels * vein);
    return grain(c, x, y, z, amount: 0.06, scale: 2.5);
  }

  Rgb cementum(double x, double y, double z) {
    final depth = (-z / (m.maxRootLen + 0.01)).clamp(0.0, 1.0);
    final c = mixRgb((0.88, 0.78, 0.58), (0.78, 0.66, 0.46), depth);
    return grain(c, x, y, z, amount: 0.07, scale: 2.4);
  }

  Rgb pdl(double x, double y, double z) {
    final fibers = 0.06 * math.sin(z * 7 + 4 * fbm(x, y, z));
    return scaleRgb((0.9, 0.5, 0.55), 1 + fibers);
  }

  /// Hueso alveolar: cortical lisa por fuera (con poros nutricios) y, en las
  /// caras cortadas del bloque, hueso esponjoso con trabéculas y médula roja
  /// rodeado por las corticales vestibular y lingual.
  Rgb bone(double x, double y, double z, Rgb base) {
    final cut = smoothstep(0.9, 0.985, x.abs() / m.boneHalfMd);
    final (_, bw) = m.boneWidths(math.max(-1.8 - z, 0));
    final cortical = smoothstep(0.7, 0.86, y.abs() / bw) + smoothstep(-2.6, -1.6, z);
    var outer = mixRgb(base, (0.95, 0.92, 0.84), 0.25 * smoothstep(-3.5, -1.8, z));
    outer = mixRgb(outer, (0.68, 0.58, 0.46), 0.4 * smoothstep(0.64, 0.72, fbm(x * 3.1, y * 3.1, z * 3.1, octaves: 2)));
    final tn = fbm(y * 1.6 + 7, z * 1.6, x * 0.3, octaves: 3);
    final marrow = smoothstep(0.47, 0.6, tn) * (1 - cortical.clamp(0.0, 1.0));
    final inner = mixRgb((0.9, 0.84, 0.72), (0.6, 0.3, 0.26), 0.8 * marrow);
    return grain(mixRgb(outer, inner, cut), x, y, z, amount: 0.04, scale: 4);
  }

  /// Encía: marginal, adherida (punteado) y mucosa alveolar más roja y vascular.
  Rgb gingiva(double x, double y, double z, {bool inflamed = false}) {
    const marginal = (0.93, 0.6, 0.6), attached = (0.92, 0.66, 0.62), mucosa = (0.8, 0.38, 0.44);
    var c = mixRgb(attached, marginal, smoothstep(-0.2, 0.8, z));
    c = mixRgb(c, mucosa, smoothstep(-3.2, -4.6, z));
    final stipple = fbm(x * 6, y * 6, z * 6, octaves: 2) - 0.5;
    c = scaleRgb(c, 1 + 0.08 * stipple * (z > -3.5 ? 1 : 0.3));
    final v = fbm(x * 1.5, y * 1.5, z * 0.5);
    c = mixRgb(c, (0.62, 0.16, 0.24), 0.35 * smoothstep(0.05, 0.0, (v - 0.5).abs()) * smoothstep(-3.0, -4.5, z));
    if (inflamed) c = mixRgb(c, (0.84, 0.28, 0.34), 0.6);
    return c;
  }

  Rgb Function(double, double, double) brushed(Rgb base) =>
      (x, y, z) => scaleRgb(base, 1 + 0.05 * math.sin(z * 14 + fbm(x * 3, y * 3, z) * 2));

  Rgb caries(double x, double y, double z) {
    final n = fbm(x * 2.5, y * 2.5, z * 2.5);
    return mixRgb((0.52, 0.33, 0.18), (0.3, 0.19, 0.11), smoothstep(0.45, 0.7, n));
  }
}
