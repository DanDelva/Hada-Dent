import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';

import 'mesh.dart';

/// Error legible al leer un modelo 3D.
class ModelImportException implements Exception {
  ModelImportException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Límite de triángulos para que el visor fluya en teléfonos.
const maxModelTriangles = 30000;

/// Lee un archivo STL (binario o ASCII) u OBJ y devuelve una malla centrada
/// en el origen, simplificada si supera [maxTriangles].
Mesh parseModel(String fileName, Uint8List bytes, {int maxTriangles = maxModelTriangles}) {
  final lower = fileName.toLowerCase();
  final Mesh raw;
  if (lower.endsWith('.stl')) {
    raw = _parseStl(bytes);
  } else if (lower.endsWith('.obj')) {
    raw = _parseObj(bytes);
  } else if (lower.endsWith('.glb') || lower.endsWith('.gltf')) {
    raw = _parseGltf(bytes);
  } else {
    throw ModelImportException('Formato no compatible. Usa archivos .stl, .obj, .glb o .gltf.');
  }
  if (raw.triangleCount == 0) throw ModelImportException('El archivo no contiene triángulos.');
  final welded = simplifyMesh(raw, maxTriangles);
  final b = welded.bounds();
  return welded.translated(-(b[0] + b[3]) / 2, -(b[1] + b[4]) / 2, -(b[2] + b[5]) / 2);
}

Mesh _parseStl(Uint8List bytes) {
  if (bytes.length >= 84) {
    final bd = ByteData.sublistView(bytes);
    final n = bd.getUint32(80, Endian.little);
    if (84 + n * 50 == bytes.length) {
      final pos = Float32List(n * 9);
      for (var t = 0; t < n; t++) {
        final o = 84 + t * 50 + 12; // se omite la normal del archivo
        for (var k = 0; k < 9; k++) {
          pos[t * 9 + k] = bd.getFloat32(o + k * 4, Endian.little);
        }
      }
      return Mesh(pos, Int32List.fromList(List<int>.generate(n * 3, (i) => i)));
    }
  }
  // STL ASCII: "vertex x y z" de tres en tres.
  final text = latin1.decode(bytes, allowInvalid: true);
  if (!text.trimLeft().startsWith('solid')) throw ModelImportException('STL dañado o incompleto.');
  final pos = <double>[];
  for (final line in const LineSplitter().convert(text)) {
    final l = line.trim();
    if (!l.startsWith('vertex')) continue;
    final p = l.split(RegExp(r'\s+'));
    if (p.length < 4) continue;
    pos.addAll([_num(p[1]), _num(p[2]), _num(p[3])]);
  }
  final n = pos.length ~/ 9;
  return Mesh(Float32List.fromList(pos.sublist(0, n * 9)), Int32List.fromList(List<int>.generate(n * 3, (i) => i)));
}

Mesh _parseObj(Uint8List bytes) {
  final text = utf8.decode(bytes, allowMalformed: true);
  final v = <double>[];
  final idx = <int>[];
  for (final line in const LineSplitter().convert(text)) {
    final l = line.trim();
    if (l.startsWith('v ')) {
      final p = l.split(RegExp(r'\s+'));
      if (p.length >= 4) v.addAll([_num(p[1]), _num(p[2]), _num(p[3])]);
    } else if (l.startsWith('f ')) {
      final count = v.length ~/ 3;
      final face = <int>[];
      for (final tok in l.split(RegExp(r'\s+')).skip(1)) {
        final s = tok.split('/').first;
        final i = int.tryParse(s);
        if (i == null || i == 0) continue;
        face.add(i > 0 ? i - 1 : count + i); // índices negativos: relativos al final
      }
      for (var k = 1; k + 1 < face.length; k++) {
        final a = face[0], b = face[k], c = face[k + 1];
        if ([a, b, c].every((x) => x >= 0 && x < count)) idx.addAll([a, b, c]);
      }
    }
  }
  return Mesh(Float32List.fromList(v), Int32List.fromList(idx));
}

// ------------------------------------------------------------------ glTF 2.0

Mesh _parseGltf(Uint8List bytes) {
  final bd = ByteData.sublistView(bytes);
  Map<String, dynamic> json;
  Uint8List? bin;
  if (bytes.length >= 12 && bd.getUint32(0, Endian.little) == 0x46546C67) {
    // GLB: cabecera + bloque JSON + bloque binario.
    var o = 12;
    Map<String, dynamic>? j;
    while (o + 8 <= bytes.length) {
      final len = bd.getUint32(o, Endian.little), type = bd.getUint32(o + 4, Endian.little);
      final chunk = Uint8List.sublistView(bytes, o + 8, math.min(bytes.length, o + 8 + len));
      if (type == 0x4E4F534A) j = jsonDecode(utf8.decode(chunk)) as Map<String, dynamic>;
      if (type == 0x004E4942) bin = chunk;
      o += 8 + len;
    }
    if (j == null) throw ModelImportException('GLB sin datos JSON.');
    json = j;
  } else {
    try {
      json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    } catch (_) {
      throw ModelImportException('El archivo glTF no es válido.');
    }
  }
  final used = [...?(json['extensionsRequired'] as List?)];
  if (used.contains('KHR_draco_mesh_compression') || used.contains('EXT_meshopt_compression')) {
    throw ModelImportException('El modelo está comprimido (Draco/meshopt). Expórtalo sin compresión.');
  }
  final buffers = <Uint8List>[];
  for (final b in (json['buffers'] as List? ?? const [])) {
    final uri = (b as Map)['uri'] as String?;
    if (uri == null) {
      if (bin == null) throw ModelImportException('Falta el bloque binario del GLB.');
      buffers.add(bin);
    } else if (uri.startsWith('data:')) {
      buffers.add(base64Decode(uri.substring(uri.indexOf(',') + 1)));
    } else {
      throw ModelImportException('El .gltf usa archivos externos ($uri). Usa la versión .glb (un solo archivo).');
    }
  }
  final views = (json['bufferViews'] as List? ?? const []).cast<Map>();
  final accessors = (json['accessors'] as List? ?? const []).cast<Map>();

  List<double> readAccessor(int i, int comps) {
    final a = accessors[i];
    final v = views[a['bufferView'] as int];
    final buf = buffers[v['buffer'] as int];
    final type = a['componentType'] as int;
    final size = switch (type) { 5126 || 5125 => 4, 5123 || 5122 => 2, _ => 1 };
    final stride = (v['byteStride'] as int?) ?? size * comps;
    final base = ((v['byteOffset'] as int?) ?? 0) + ((a['byteOffset'] as int?) ?? 0);
    final d = ByteData.sublistView(buf);
    final count = a['count'] as int;
    final out = List<double>.filled(count * comps, 0);
    for (var e = 0; e < count; e++) {
      for (var k = 0; k < comps; k++) {
        final o = base + e * stride + k * size;
        out[e * comps + k] = switch (type) {
          5126 => d.getFloat32(o, Endian.little),
          5125 => d.getUint32(o, Endian.little).toDouble(),
          5123 => d.getUint16(o, Endian.little).toDouble(),
          5122 => d.getInt16(o, Endian.little).toDouble(),
          5121 => d.getUint8(o).toDouble(),
          _ => d.getInt8(o).toDouble(),
        };
      }
    }
    return out;
  }

  final meshes = (json['meshes'] as List? ?? const []).cast<Map>();
  final nodes = (json['nodes'] as List? ?? const []).cast<Map>();
  final pos = <double>[];
  final idx = <int>[];

  void addMesh(int mi, List<double> mat) {
    for (final prim in (meshes[mi]['primitives'] as List).cast<Map>()) {
      final mode = (prim['mode'] as int?) ?? 4;
      if (mode != 4) continue; // solo triángulos
      final attr = prim['attributes'] as Map;
      if (attr['POSITION'] == null) continue;
      final p = readAccessor(attr['POSITION'] as int, 3);
      final base = pos.length ~/ 3;
      for (var i = 0; i < p.length; i += 3) {
        final x = p[i], y = p[i + 1], z = p[i + 2];
        final tx = mat[0] * x + mat[4] * y + mat[8] * z + mat[12];
        final ty = mat[1] * x + mat[5] * y + mat[9] * z + mat[13];
        final tz = mat[2] * x + mat[6] * y + mat[10] * z + mat[14];
        // glTF usa +y arriba; el visor usa +z arriba.
        pos.addAll([tx, -tz, ty]);
      }
      final n = p.length ~/ 3;
      final ind = prim['indices'] != null ? readAccessor(prim['indices'] as int, 1).map((e) => e.toInt()).toList() : List<int>.generate(n, (i) => i);
      for (var i = 0; i + 2 < ind.length; i += 3) {
        idx.addAll([base + ind[i], base + ind[i + 1], base + ind[i + 2]]);
      }
    }
  }

  void visit(int ni, List<double> parent, int depth) {
    if (depth > 64) return;
    final node = nodes[ni];
    final mat = _mul(parent, _nodeMatrix(node));
    if (node['mesh'] != null) addMesh(node['mesh'] as int, mat);
    for (final c in (node['children'] as List? ?? const [])) {
      visit(c as int, mat, depth + 1);
    }
  }

  const identity = <double>[1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1];
  final scenes = (json['scenes'] as List? ?? const []).cast<Map>();
  if (scenes.isNotEmpty && nodes.isNotEmpty) {
    final scene = scenes[(json['scene'] as int?) ?? 0];
    for (final n in (scene['nodes'] as List? ?? const [])) {
      visit(n as int, identity, 0);
    }
  } else {
    for (var i = 0; i < meshes.length; i++) {
      addMesh(i, identity);
    }
  }
  return Mesh(Float32List.fromList(pos), Int32List.fromList(idx));
}

/// Matriz 4×4 (por columnas) de un nodo glTF: matrix o traslación·rotación·escala.
List<double> _nodeMatrix(Map node) {
  final m = node['matrix'] as List?;
  if (m != null && m.length == 16) return [for (final v in m) (v as num).toDouble()];
  final t = [for (final v in (node['translation'] as List? ?? const [0, 0, 0])) (v as num).toDouble()];
  final q = [for (final v in (node['rotation'] as List? ?? const [0, 0, 0, 1])) (v as num).toDouble()];
  final s = [for (final v in (node['scale'] as List? ?? const [1, 1, 1])) (v as num).toDouble()];
  final x = q[0], y = q[1], z = q[2], w = q[3];
  return [
    (1 - 2 * (y * y + z * z)) * s[0], (2 * (x * y + z * w)) * s[0], (2 * (x * z - y * w)) * s[0], 0,
    (2 * (x * y - z * w)) * s[1], (1 - 2 * (x * x + z * z)) * s[1], (2 * (y * z + x * w)) * s[1], 0,
    (2 * (x * z + y * w)) * s[2], (2 * (y * z - x * w)) * s[2], (1 - 2 * (x * x + y * y)) * s[2], 0,
    t[0], t[1], t[2], 1,
  ];
}

List<double> _mul(List<double> a, List<double> b) => [
      for (var c = 0; c < 4; c++)
        for (var r = 0; r < 4; r++) a[r] * b[c * 4] + a[4 + r] * b[c * 4 + 1] + a[8 + r] * b[c * 4 + 2] + a[12 + r] * b[c * 4 + 3],
    ];

double _num(String s) {
  final v = double.tryParse(s);
  if (v == null || !v.isFinite) throw ModelImportException('Número no válido en el archivo: $s');
  return v;
}

/// Une vértices repetidos y, si hace falta, simplifica por agrupamiento en
/// rejilla (vertex clustering) hasta quedar en [maxTriangles] o menos.
Mesh simplifyMesh(Mesh m, int maxTriangles) {
  final b = m.bounds();
  final size = math.max(b[3] - b[0], math.max(b[4] - b[1], b[5] - b[2]));
  if (size <= 0) throw ModelImportException('El modelo no tiene volumen.');
  var grid = 4096;
  Mesh out;
  do {
    out = _cluster(m, b, size / grid);
    grid = (grid * 0.75).floor();
  } while (out.triangleCount > maxTriangles && grid > 8);
  return out;
}

Mesh _cluster(Mesh m, List<double> b, double cell) {
  final map = <int, int>{};
  final sums = <double>[];
  final counts = <int>[];
  final remap = Int32List(m.vertexCount);
  for (var i = 0; i < m.vertexCount; i++) {
    final x = m.positions[i * 3], y = m.positions[i * 3 + 1], z = m.positions[i * 3 + 2];
    final ix = ((x - b[0]) / cell).floor(), iy = ((y - b[1]) / cell).floor(), iz = ((z - b[2]) / cell).floor();
    // Clave exacta también en web (enteros < 2^53).
    final key = (ix * 5003 + iy) * 5003 + iz;
    final id = map.putIfAbsent(key, () {
      sums.addAll([0, 0, 0]);
      counts.add(0);
      return counts.length - 1;
    });
    sums[id * 3] += x;
    sums[id * 3 + 1] += y;
    sums[id * 3 + 2] += z;
    counts[id]++;
    remap[i] = id;
  }
  final pos = Float32List(counts.length * 3);
  for (var i = 0; i < counts.length; i++) {
    for (var k = 0; k < 3; k++) {
      pos[i * 3 + k] = sums[i * 3 + k] / counts[i];
    }
  }
  final idx = <int>[];
  final seen = <String>{};
  for (var t = 0; t < m.indices.length; t += 3) {
    final a = remap[m.indices[t]], c1 = remap[m.indices[t + 1]], c2 = remap[m.indices[t + 2]];
    if (a == c1 || c1 == c2 || a == c2) continue; // triángulo degenerado
    final s = [a, c1, c2]..sort();
    final k = '${s[0]},${s[1]},${s[2]}';
    if (!seen.add(k)) continue; // duplicado
    idx.addAll([a, c1, c2]);
  }
  return Mesh(pos, Int32List.fromList(idx));
}

/// STL binario mínimo (para pruebas y exportación).
Uint8List encodeStl(Mesh m) {
  final n = m.triangleCount;
  final bd = ByteData(84 + n * 50);
  bd.setUint32(80, n, Endian.little);
  for (var t = 0; t < n; t++) {
    final o = 84 + t * 50 + 12;
    for (var j = 0; j < 3; j++) {
      final v = m.indices[t * 3 + j] * 3;
      for (var k = 0; k < 3; k++) {
        bd.setFloat32(o + (j * 3 + k) * 4, m.positions[v + k], Endian.little);
      }
    }
  }
  return bd.buffer.asUint8List();
}
