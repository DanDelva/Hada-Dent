import 'dart:typed_data';

import 'mesh.dart';

/// Propiedades ópticas simplificadas de un material (estilo realista).
///
/// - [gloss] y [shininess]: brillo especular nítido (esmalte húmedo, metal).
/// - [sheen]: brillo amplio y suave (película salival).
/// - [wrap]: iluminación "envolvente" que imita la dispersión de luz bajo la
///   superficie de tejidos translúcidos (esmalte, encía, pulpa).
/// - [rim] y [rimColor]: halo en los bordes (translucidez del esmalte, mucosa).
/// - [reflect]: reflejo del entorno de estudio (ventanas de luz) con efecto
///   Fresnel: casi invisible de frente y más intenso en los bordes. Es lo que
///   hace que el esmalte húmedo, la cerámica y el metal se vean "reales".
class Surface {
  const Surface({
    this.gloss = 0.12,
    this.shininess = 24,
    this.sheen = 0.04,
    this.wrap = 0.15,
    this.rim = 0.05,
    this.rimColor = (1.0, 1.0, 1.0),
    this.metal = false,
    this.ambient = 0,
    this.reflect = 0,
  });

  final double reflect;

  /// Luz ambiental extra (interiores de cavidades y cortes, que si no quedan en sombra).
  final double ambient;

  Surface copyWith({double? wrap, double? ambient, double? gloss, double? reflect}) => Surface(
    gloss: gloss ?? this.gloss,
    shininess: shininess,
    sheen: sheen,
    wrap: wrap ?? this.wrap,
    rim: rim,
    rimColor: rimColor,
    metal: metal,
    ambient: ambient ?? this.ambient,
    reflect: reflect ?? this.reflect,
  );

  final double gloss, shininess, sheen, wrap, rim;
  final (double, double, double) rimColor;

  /// En metales el brillo toma el color del material.
  final bool metal;

  static const enamel = Surface(gloss: 0.42, shininess: 80, sheen: 0.08, wrap: 0.35, rim: 0.26, rimColor: (0.8, 0.87, 0.97), reflect: 0.55);
  static const dentin = Surface(gloss: 0.1, shininess: 18, sheen: 0.04, wrap: 0.25, rim: 0.06, rimColor: (1, 0.95, 0.8), reflect: 0.08);
  static const pulp = Surface(gloss: 0.25, shininess: 30, sheen: 0.08, wrap: 0.55, rim: 0.18, rimColor: (1, 0.55, 0.55), reflect: 0.2);
  static const cementum = Surface(gloss: 0.05, shininess: 12, sheen: 0.03, wrap: 0.2, rim: 0.05, reflect: 0.05);
  static const soft = Surface(gloss: 0.12, shininess: 20, sheen: 0.05, wrap: 0.5, rim: 0.12, rimColor: (1, 0.7, 0.7), reflect: 0.15);
  static const bone = Surface(gloss: 0.03, shininess: 8, sheen: 0.02, wrap: 0.2, rim: 0.04, reflect: 0.03);
  static const gingiva = Surface(gloss: 0.28, shininess: 46, sheen: 0.1, wrap: 0.55, rim: 0.2, rimColor: (1, 0.72, 0.72), reflect: 0.3);
  static const metallic = Surface(gloss: 0.75, shininess: 90, sheen: 0.2, wrap: 0, rim: 0.1, metal: true, reflect: 0.95);
  static const composite = Surface(
    gloss: 0.4,
    shininess: 60,
    sheen: 0.08,
    wrap: 0.3,
    rim: 0.15,
    rimColor: (0.95, 0.92, 0.85),
    reflect: 0.4,
  );
  static const ceramic = Surface(gloss: 0.6, shininess: 95, sheen: 0.12, wrap: 0.3, rim: 0.25, rimColor: (0.85, 0.9, 0.98), reflect: 0.7);
  static const rubber = Surface(gloss: 0.2, shininess: 26, sheen: 0.05, wrap: 0.3, rim: 0.06, reflect: 0.12);
  static const matte = Surface(gloss: 0.05, shininess: 10, sheen: 0.02, wrap: 0.25, rim: 0.03);
  static const fluid = Surface(gloss: 0.8, shininess: 80, sheen: 0.15, wrap: 0.4, rim: 0.4, rimColor: (0.75, 0.9, 1), reflect: 0.7);
  static const plastic = Surface(gloss: 0.35, shininess: 40, sheen: 0.06, wrap: 0.15, rim: 0.08, reflect: 0.25);
}

// ------------------------------------------------------------------ ruido

int _hash(int x, int y, int z) {
  var h = (x * 374761393 + y * 668265263 + z * 2147483647) & 0x7fffffff;
  h = ((h ^ (h >> 13)) * 1274126177) & 0x7fffffff;
  return h ^ (h >> 16);
}

double _rand(int x, int y, int z) => (_hash(x, y, z) & 0xffff) / 65535.0;

double _smooth(double t) => t * t * (3 - 2 * t);

/// Ruido de valor 3D suave en [0, 1].
double noise3(double x, double y, double z) {
  final xi = x.floor(), yi = y.floor(), zi = z.floor();
  final xf = _smooth(x - xi), yf = _smooth(y - yi), zf = _smooth(z - zi);
  double lerp(double a, double b, double t) => a + (b - a) * t;
  final c000 = _rand(xi, yi, zi), c100 = _rand(xi + 1, yi, zi);
  final c010 = _rand(xi, yi + 1, zi), c110 = _rand(xi + 1, yi + 1, zi);
  final c001 = _rand(xi, yi, zi + 1), c101 = _rand(xi + 1, yi, zi + 1);
  final c011 = _rand(xi, yi + 1, zi + 1), c111 = _rand(xi + 1, yi + 1, zi + 1);
  return lerp(lerp(lerp(c000, c100, xf), lerp(c010, c110, xf), yf), lerp(lerp(c001, c101, xf), lerp(c011, c111, xf), yf), zf);
}

/// Ruido fractal (varias octavas) en [0, 1].
double fbm(double x, double y, double z, {int octaves = 3}) {
  var sum = 0.0, amp = 0.5, f = 1.0, norm = 0.0;
  for (var o = 0; o < octaves; o++) {
    sum += amp * noise3(x * f, y * f, z * f);
    norm += amp;
    amp *= 0.5;
    f *= 2.03;
  }
  return sum / norm;
}

/// Color RGB en [0, 1].
typedef Rgb = (double, double, double);

Rgb rgbOf(int argb) => (((argb >> 16) & 0xff) / 255, ((argb >> 8) & 0xff) / 255, (argb & 0xff) / 255);

Rgb mixRgb(Rgb a, Rgb b, double t) {
  final k = t.clamp(0.0, 1.0);
  return (a.$1 + (b.$1 - a.$1) * k, a.$2 + (b.$2 - a.$2) * k, a.$3 + (b.$3 - a.$3) * k);
}

Rgb scaleRgb(Rgb a, double s) => (a.$1 * s, a.$2 * s, a.$3 * s);

double smoothstep(double e0, double e1, double x) {
  final t = ((x - e0) / (e1 - e0)).clamp(0.0, 1.0);
  return t * t * (3 - 2 * t);
}

/// Colores por vértice (r, g, b) de [mesh] según una función de posición.
Float32List paintVertices(Mesh mesh, Rgb Function(double x, double y, double z) fn) {
  final out = Float32List(mesh.positions.length);
  final p = mesh.positions;
  for (var i = 0; i < p.length; i += 3) {
    final (r, g, b) = fn(p[i], p[i + 1], p[i + 2]);
    out[i] = r;
    out[i + 1] = g;
    out[i + 2] = b;
  }
  return out;
}

/// Oclusión ambiental aproximada: oscurece pliegues (fisuras, furcas, surcos)
/// y aclara apenas las crestas, a partir de la concavidad de la malla.
Float32List shadeCavities(Mesh mesh, Float32List colors, {double strength = 0.42}) {
  final cav = mesh.cavity();
  for (var v = 0; v < cav.length; v++) {
    final c = cav[v];
    final f = c > 0 ? 1 - strength * smoothstep(0.01, 0.18, c) : 1 + 0.07 * smoothstep(0.01, 0.18, -c);
    colors[v * 3] *= f;
    colors[v * 3 + 1] *= f;
    colors[v * 3 + 2] *= f;
  }
  return colors;
}

/// Variación sutil para que un material liso no se vea plano.
Rgb grain(Rgb base, double x, double y, double z, {double amount = 0.05, double scale = 1.3}) {
  final n = fbm(x * scale, y * scale, z * scale, octaves: 2) - 0.5;
  return scaleRgb(base, 1 + amount * 2 * n);
}
