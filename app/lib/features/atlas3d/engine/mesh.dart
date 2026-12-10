import 'dart:math' as math;
import 'dart:typed_data';

/// Malla triangular indexada con normales suaves (promedio ponderado por área).
///
/// Unidades en milímetros. Convención de los modelos dentales:
/// x = mesiodistal, y = vestíbulo-lingual (+y vestibular), z = eje largo
/// (+z oclusal/incisal, la unión amelocementaria en z = 0).
class Mesh {
  Mesh(this.positions, this.indices, [Float32List? normals]) : normals = normals ?? _computeNormals(positions, indices);

  final Float32List positions; // x, y, z por vértice
  final Int32List indices; // 3 por triángulo
  final Float32List normals;

  int get vertexCount => positions.length ~/ 3;
  int get triangleCount => indices.length ~/ 3;

  static final empty = Mesh(Float32List(0), Int32List(0));

  static Float32List _computeNormals(Float32List p, Int32List idx) {
    final n = Float32List(p.length);
    for (var t = 0; t < idx.length; t += 3) {
      final a = idx[t] * 3, b = idx[t + 1] * 3, c = idx[t + 2] * 3;
      final ux = p[b] - p[a], uy = p[b + 1] - p[a + 1], uz = p[b + 2] - p[a + 2];
      final vx = p[c] - p[a], vy = p[c + 1] - p[a + 1], vz = p[c + 2] - p[a + 2];
      final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
      for (final i in [a, b, c]) {
        n[i] += nx;
        n[i + 1] += ny;
        n[i + 2] += nz;
      }
    }
    for (var i = 0; i < n.length; i += 3) {
      final l = math.sqrt(n[i] * n[i] + n[i + 1] * n[i + 1] + n[i + 2] * n[i + 2]);
      if (l > 1e-12) {
        n[i] /= l;
        n[i + 1] /= l;
        n[i + 2] /= l;
      }
    }
    return n;
  }

  /// Conserva solo los triángulos cuyo centroide cumple [keep].
  Mesh where(bool Function(double x, double y, double z) keep) {
    final out = <int>[];
    for (var t = 0; t < indices.length; t += 3) {
      final a = indices[t] * 3, b = indices[t + 1] * 3, c = indices[t + 2] * 3;
      final cx = (positions[a] + positions[b] + positions[c]) / 3;
      final cy = (positions[a + 1] + positions[b + 1] + positions[c + 1]) / 3;
      final cz = (positions[a + 2] + positions[b + 2] + positions[c + 2]) / 3;
      if (keep(cx, cy, cz)) out.addAll([indices[t], indices[t + 1], indices[t + 2]]);
    }
    return Mesh(positions, Int32List.fromList(out), normals);
  }

  /// Como [where], pero subdivide los triángulos que cruzan el borde de la
  /// región (hasta [depth] niveles) para que los cortes queden limpios.
  Mesh carve(bool Function(double x, double y, double z) keep, {int depth = 3}) {
    final pos = List<double>.of(positions);
    final nrm = List<double>.of(normals);
    final out = <int>[];
    int mid(int a, int b) {
      final i = pos.length ~/ 3;
      for (var k = 0; k < 3; k++) {
        pos.add((pos[a * 3 + k] + pos[b * 3 + k]) / 2);
        nrm.add((nrm[a * 3 + k] + nrm[b * 3 + k]) / 2);
      }
      return i;
    }

    bool kv(int v) => keep(pos[v * 3], pos[v * 3 + 1], pos[v * 3 + 2]);
    void visit(int a, int b, int c, int d, bool ka, bool kb, bool kc) {
      if (ka && kb && kc) {
        out.addAll([a, b, c]);
        return;
      }
      if (!ka && !kb && !kc && d < depth - 1) return;
      if (d >= depth) {
        final cx = (pos[a * 3] + pos[b * 3] + pos[c * 3]) / 3;
        final cy = (pos[a * 3 + 1] + pos[b * 3 + 1] + pos[c * 3 + 1]) / 3;
        final cz = (pos[a * 3 + 2] + pos[b * 3 + 2] + pos[c * 3 + 2]) / 3;
        if (keep(cx, cy, cz)) out.addAll([a, b, c]);
        return;
      }
      final ab = mid(a, b), bc = mid(b, c), ca = mid(c, a);
      final kab = kv(ab), kbc = kv(bc), kca = kv(ca);
      visit(a, ab, ca, d + 1, ka, kab, kca);
      visit(ab, b, bc, d + 1, kab, kb, kbc);
      visit(ca, bc, c, d + 1, kca, kbc, kc);
      visit(ab, bc, ca, d + 1, kab, kbc, kca);
    }

    for (var t = 0; t < indices.length; t += 3) {
      final a = indices[t], b = indices[t + 1], c = indices[t + 2];
      visit(a, b, c, 0, kv(a), kv(b), kv(c));
    }
    return Mesh(Float32List.fromList(pos), Int32List.fromList(out), Float32List.fromList(nrm));
  }

  /// Invierte la orientación (para ver la superficie desde dentro, p. ej. una cavidad).
  Mesh flipped() {
    final idx = Int32List.fromList(indices);
    for (var t = 0; t < idx.length; t += 3) {
      final s = idx[t + 1];
      idx[t + 1] = idx[t + 2];
      idx[t + 2] = s;
    }
    final n = Float32List(normals.length);
    for (var i = 0; i < n.length; i++) {
      n[i] = -normals[i];
    }
    return Mesh(positions, idx, n);
  }

  /// Aplica una transformación afín p' = M·p + t (M de 3×3 por filas).
  Mesh transformed(List<double> m, [double tx = 0, double ty = 0, double tz = 0]) {
    final p = Float32List(positions.length);
    final n = Float32List(normals.length);
    for (var i = 0; i < p.length; i += 3) {
      final x = positions[i], y = positions[i + 1], z = positions[i + 2];
      p[i] = m[0] * x + m[1] * y + m[2] * z + tx;
      p[i + 1] = m[3] * x + m[4] * y + m[5] * z + ty;
      p[i + 2] = m[6] * x + m[7] * y + m[8] * z + tz;
      final nx = normals[i], ny = normals[i + 1], nz = normals[i + 2];
      n[i] = m[0] * nx + m[1] * ny + m[2] * nz;
      n[i + 1] = m[3] * nx + m[4] * ny + m[5] * nz;
      n[i + 2] = m[6] * nx + m[7] * ny + m[8] * nz;
    }
    return Mesh(p, indices, n);
  }

  Mesh translated(double tx, double ty, double tz) => transformed(const [1, 0, 0, 0, 1, 0, 0, 0, 1], tx, ty, tz);

  /// Une varias mallas en una.
  static Mesh merge(Iterable<Mesh> meshes) {
    final list = meshes.where((m) => m.triangleCount > 0).toList();
    if (list.length == 1) return list.first;
    var vp = 0, vi = 0;
    for (final m in list) {
      vp += m.positions.length;
      vi += m.indices.length;
    }
    final p = Float32List(vp), n = Float32List(vp);
    final idx = Int32List(vi);
    var op = 0, oi = 0;
    for (final m in list) {
      p.setAll(op, m.positions);
      n.setAll(op, m.normals);
      final base = op ~/ 3;
      for (var i = 0; i < m.indices.length; i++) {
        idx[oi + i] = m.indices[i] + base;
      }
      op += m.positions.length;
      oi += m.indices.length;
    }
    return Mesh(p, idx, n);
  }

  /// Concavidad por vértice (positiva en surcos, fisuras y furcas; negativa
  /// en crestas y bordes), relativa al tamaño de la malla local. Se usa como
  /// oclusión ambiental aproximada: los pliegues reciben menos luz.
  Float32List cavity({int smooth = 2}) {
    final nv = vertexCount;
    final sum = Float64List(nv * 3), edge = Float64List(nv);
    final cnt = Int32List(nv);
    final p = positions;
    void add(int v, int o) {
      final dx = p[o * 3] - p[v * 3], dy = p[o * 3 + 1] - p[v * 3 + 1], dz = p[o * 3 + 2] - p[v * 3 + 2];
      sum[v * 3] += dx;
      sum[v * 3 + 1] += dy;
      sum[v * 3 + 2] += dz;
      edge[v] += math.sqrt(dx * dx + dy * dy + dz * dz);
      cnt[v]++;
    }

    for (var t = 0; t < indices.length; t += 3) {
      final a = indices[t], b = indices[t + 1], c = indices[t + 2];
      add(a, b);
      add(a, c);
      add(b, a);
      add(b, c);
      add(c, a);
      add(c, b);
    }
    // Bordes abiertos (aristas de un solo triángulo): ahí la estimación no es
    // fiable, así que esos vértices no se oscurecen.
    final edgeUse = <int, int>{};
    void count(int a, int b) {
      final k = a < b ? a * nv + b : b * nv + a;
      edgeUse[k] = (edgeUse[k] ?? 0) + 1;
    }

    for (var t = 0; t < indices.length; t += 3) {
      count(indices[t], indices[t + 1]);
      count(indices[t + 1], indices[t + 2]);
      count(indices[t + 2], indices[t]);
    }
    final border = Uint8List(nv);
    edgeUse.forEach((k, n) {
      if (n == 1) {
        border[k ~/ nv] = 1;
        border[k % nv] = 1;
      }
    });
    var out = Float32List(nv);
    for (var v = 0; v < nv; v++) {
      if (cnt[v] == 0 || edge[v] <= 1e-9 || border[v] == 1) continue;
      final d = (sum[v * 3] * normals[v * 3] + sum[v * 3 + 1] * normals[v * 3 + 1] + sum[v * 3 + 2] * normals[v * 3 + 2]) / cnt[v];
      out[v] = (d / (edge[v] / cnt[v])).clamp(-1.0, 1.0);
    }
    // Suavizado: promedia con los vecinos para que el efecto sea más amplio.
    for (var it = 0; it < smooth; it++) {
      final acc = Float64List(nv);
      final n = Int32List(nv);
      for (var t = 0; t < indices.length; t += 3) {
        final a = indices[t], b = indices[t + 1], c = indices[t + 2];
        acc[a] += out[b] + out[c];
        acc[b] += out[a] + out[c];
        acc[c] += out[a] + out[b];
        n[a] += 2;
        n[b] += 2;
        n[c] += 2;
      }
      final next = Float32List(nv);
      for (var v = 0; v < nv; v++) {
        next[v] = n[v] == 0 ? out[v] : 0.4 * out[v] + 0.6 * acc[v] / n[v];
      }
      out = next;
    }
    return out;
  }

  /// Caja envolvente: [minX, minY, minZ, maxX, maxY, maxZ].
  List<double> bounds() {
    if (positions.isEmpty) return [0, 0, 0, 0, 0, 0];
    final b = [double.infinity, double.infinity, double.infinity, -double.infinity, -double.infinity, -double.infinity];
    for (var i = 0; i < positions.length; i += 3) {
      for (var k = 0; k < 3; k++) {
        final v = positions[i + k];
        if (v < b[k]) b[k] = v;
        if (v > b[k + 3]) b[k + 3] = v;
      }
    }
    return b;
  }
}

/// Constructor de mallas por "loft": anillos de contorno unidos entre sí.
class MeshBuilder {
  final _p = <double>[];
  final _i = <int>[];

  int vertex(double x, double y, double z) {
    _p
      ..add(x)
      ..add(y)
      ..add(z);
    return _p.length ~/ 3 - 1;
  }

  void tri(int a, int b, int c) => _i
    ..add(a)
    ..add(b)
    ..add(c);

  /// Une anillos consecutivos (cada uno con el mismo número de vértices) en
  /// una superficie tubular cerrada en la dirección del contorno.
  void loft(List<List<int>> rings) {
    for (var r = 0; r + 1 < rings.length; r++) {
      final a = rings[r], b = rings[r + 1];
      final n = a.length;
      for (var k = 0; k < n; k++) {
        final k1 = (k + 1) % n;
        tri(a[k], a[k1], b[k1]);
        tri(a[k], b[k1], b[k]);
      }
    }
  }

  /// Cierra un anillo con un abanico hacia [center]. [up] invierte el sentido.
  void fan(List<int> ring, int center, {required bool up}) {
    final n = ring.length;
    for (var k = 0; k < n; k++) {
      final k1 = (k + 1) % n;
      if (up) {
        tri(ring[k], ring[k1], center);
      } else {
        tri(ring[k1], ring[k], center);
      }
    }
  }

  double x(int v) => _p[v * 3];
  double y(int v) => _p[v * 3 + 1];

  Mesh build() => Mesh(Float32List.fromList(_p), Int32List.fromList(_i));
}

/// Superelipse: punto del contorno con semiejes [a] (x) y [b] (y) y exponente [n].
(double, double) superellipse(double theta, double a, double b, double n) {
  final c = math.cos(theta), s = math.sin(theta);
  final e = 2 / n;
  return (a * c.sign * math.pow(c.abs(), e).toDouble(), b * s.sign * math.pow(s.abs(), e).toDouble());
}

/// Superelipse con exponentes distintos en x ([nx]) y en y ([ny]):
/// |x/a|^nx + |y/b|^ny = 1. Con nx alto y ny ≈ 2 da caras planas a los lados
/// (como un bloque de hueso cortado entre dos dientes) y contorno redondeado.
(double, double) superellipse2(double theta, double a, double b, double nx, double ny) {
  final c = math.cos(theta), s = math.sin(theta);
  return (a * c.sign * math.pow(c.abs() * c.abs(), 1 / nx).toDouble(), b * s.sign * math.pow(s.abs() * s.abs(), 1 / ny).toDouble());
}

/// ¿El punto (x, y) cae dentro de la superelipse de semiejes a, b?
bool insideSuperellipse(double x, double y, double a, double b, double n) {
  if (a <= 0 || b <= 0) return false;
  return math.pow((x / a).abs(), n) + math.pow((y / b).abs(), n) <= 1;
}

/// Contorno superelíptico a lo largo de un eje, con semiejes y centro variables.
///
/// [profile] recibe s ∈ [0, 1] y devuelve (z, cx, cy, a, b); [n] es el exponente.
Mesh loftAlong(
  int rings,
  (double z, double cx, double cy, double a, double b) Function(double s) profile, {
  int segments = 32,
  double n = 2,
  bool capStart = true,
  bool capEnd = true,
  double Function(double theta, double s)? radiusScale,
  int capRings = 1,
  double? ny,
}) {
  final mb = MeshBuilder();
  final all = <List<int>>[];
  for (var r = 0; r <= rings; r++) {
    final s = r / rings;
    final (z, cx, cy, a, b) = profile(s);
    final ring = <int>[];
    for (var k = 0; k < segments; k++) {
      final th = 2 * math.pi * k / segments;
      var (x, y) = ny == null ? superellipse(th, a, b, n) : superellipse2(th, a, b, n, ny);
      if (radiusScale != null) {
        final f = radiusScale(th, s);
        x *= f;
        y *= f;
      }
      ring.add(mb.vertex(cx + x, cy + y, z));
    }
    all.add(ring);
  }
  // s crece hacia "arriba" o "abajo" según el perfil: se orienta por el signo de dz.
  final z0 = profile(0).$1, z1 = profile(1).$1;
  final ascending = z1 >= z0;
  mb.loft(ascending ? all : all.reversed.toList());
  // Tapas: anillos concéntricos (triángulos pequeños, mejor orden de dibujo).
  void cap(List<int> ring, double s, bool up) {
    final (z, cx, cy, _, _) = profile(s);
    var outer = ring;
    for (var k = 1; k < capRings; k++) {
      final f = 1 - k / capRings;
      final inner = [for (final v in ring) mb.vertex(cx + (mb.x(v) - cx) * f, cy + (mb.y(v) - cy) * f, z)];
      mb.loft(up ? [outer, inner] : [inner, outer]);
      outer = inner;
    }
    mb.fan(outer, mb.vertex(cx, cy, z), up: up);
  }

  if (capStart) cap(all.first, 0, !ascending);
  if (capEnd) cap(all.last, 1, ascending);
  return mb.build();
}

/// Disco superelíptico horizontal en [z], en anillos concéntricos (triángulos
/// pequeños, mejor orden de dibujo). [up]: normal hacia +z.
Mesh disk(double z, double a, double b, double n, {int segments = 32, int rings = 6, bool up = true}) {
  final mb = MeshBuilder();
  final all = <List<int>>[];
  for (var r = 0; r < rings; r++) {
    final f = 1 - r / rings;
    all.add([
      for (var k = 0; k < segments; k++)
        () {
          final (x, y) = superellipse(2 * math.pi * k / segments, a * f, b * f, n);
          return mb.vertex(x, y, z);
        }(),
    ]);
  }
  for (var r = 0; r + 1 < all.length; r++) {
    mb.loft(up ? [all[r], all[r + 1]] : [all[r + 1], all[r]]);
  }
  mb.fan(all.last, mb.vertex(0, 0, z), up: up);
  return mb.build();
}

/// Tubo circular que sigue una polilínea [path] con radio [radius](s).
Mesh tube(List<(double, double, double)> path, double Function(double s) radius, {int segments = 10, bool caps = true}) {
  final mb = MeshBuilder();
  final rings = <List<int>>[];
  for (var i = 0; i < path.length; i++) {
    final s = path.length == 1 ? 0.0 : i / (path.length - 1);
    final p = path[i];
    final q = path[math.min(i + 1, path.length - 1)];
    final o = path[math.max(i - 1, 0)];
    var tx = q.$1 - o.$1, ty = q.$2 - o.$2, tz = q.$3 - o.$3;
    final tl = math.sqrt(tx * tx + ty * ty + tz * tz);
    if (tl < 1e-9) {
      tz = 1;
    } else {
      tx /= tl;
      ty /= tl;
      tz /= tl;
    }
    // Base ortonormal perpendicular a la tangente.
    var ux = 0.0, uy = 1.0, uz = 0.0;
    if (ty.abs() > 0.9) {
      ux = 1;
      uy = 0;
    }
    // u = normalizar(u - (u·t)t); v = t × u
    final d = ux * tx + uy * ty + uz * tz;
    ux -= d * tx;
    uy -= d * ty;
    uz -= d * tz;
    final ul = math.sqrt(ux * ux + uy * uy + uz * uz);
    ux /= ul;
    uy /= ul;
    uz /= ul;
    final vx = ty * uz - tz * uy, vy = tz * ux - tx * uz, vz = tx * uy - ty * ux;
    final r = radius(s);
    final ring = <int>[];
    for (var k = 0; k < segments; k++) {
      final th = 2 * math.pi * k / segments;
      final c = math.cos(th) * r, sn = math.sin(th) * r;
      ring.add(mb.vertex(p.$1 + ux * c + vx * sn, p.$2 + uy * c + vy * sn, p.$3 + uz * c + vz * sn));
    }
    rings.add(ring);
  }
  // Orientación: anillos avanzan a lo largo de la tangente con giro antihorario
  // visto desde el final; el loft queda con normales hacia afuera.
  mb.loft(rings);
  if (caps) {
    final a = path.first, b = path.last;
    mb.fan(rings.first, mb.vertex(a.$1, a.$2, a.$3), up: false);
    mb.fan(rings.last, mb.vertex(b.$1, b.$2, b.$3), up: true);
  }
  return mb.build();
}

/// Elipsoide centrado en (cx, cy, cz) con semiejes rx, ry, rz.
Mesh ellipsoid(double cx, double cy, double cz, double rx, double ry, double rz, {int segments = 24, int rings = 14}) =>
    loftAlong(rings, (s) {
      final phi = -math.pi / 2 + math.pi * s;
      final c = math.cos(phi);
      return (cz + rz * math.sin(phi), cx, cy, math.max(rx * c, 1e-4), math.max(ry * c, 1e-4));
    }, segments: segments);

/// Anillo tubular (sección circular de radio [r]) que rodea un contorno
/// superelíptico de semiejes [a], [b] a la altura [z] (p. ej. hilo retractor o cálculo).
Mesh ringTorus(double a, double b, double n, double z, double r, {int segments = 48, int tubeSegments = 8}) {
  final mb = MeshBuilder();
  final rings = <List<int>>[];
  for (var k = 0; k <= segments; k++) {
    final th = 2 * math.pi * k / segments;
    final (x, y) = superellipse(th, a, b, n);
    // Dirección radial aproximada (hacia afuera del contorno).
    final l = math.sqrt(x * x + y * y);
    final rx = l < 1e-9 ? 1.0 : x / l, ry = l < 1e-9 ? 0.0 : y / l;
    final ring = <int>[];
    for (var j = 0; j < tubeSegments; j++) {
      final ph = 2 * math.pi * j / tubeSegments;
      final c = math.cos(ph) * r, s = math.sin(ph) * r;
      ring.add(mb.vertex(x + rx * c, y + ry * c, z + s));
    }
    rings.add(ring);
  }
  mb.loft(rings);
  return mb.build();
}
