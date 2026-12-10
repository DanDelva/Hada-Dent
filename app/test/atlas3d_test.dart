import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:hada_dent/core/content/teeth.dart';
import 'package:hada_dent/core/content/user_guide.dart';
import 'package:hada_dent/features/atlas3d/engine/materials.dart';
import 'package:hada_dent/features/atlas3d/engine/mesh.dart';
import 'package:hada_dent/features/atlas3d/atlas_stage.dart';
import 'package:hada_dent/features/atlas3d/engine/model_import.dart';
import 'package:hada_dent/features/atlas3d/engine/renderer.dart';
import 'package:hada_dent/features/atlas3d/models/procedures.dart';
import 'package:hada_dent/features/atlas3d/models/tissue_info.dart';
import 'package:hada_dent/features/atlas3d/models/tooth_model.dart';

Mesh _cube() => loftAlong(1, (s) => (s * 2 - 1, 0, 0, 1, 1), segments: 4, n: 2);

void main() {
  group('Motor 3D', () {
    test('merge, bounds y transformaciones', () {
      final a = _cube(), b = _cube().translated(5, 0, 0);
      final m = Mesh.merge([a, b]);
      expect(m.triangleCount, a.triangleCount * 2);
      final bb = m.bounds();
      expect(bb[3], closeTo(6, 1e-6));
      expect(bb[2], closeTo(-1, 1e-6));
    });

    test('carve recorta con más detalle que where', () {
      final sphere = ellipsoid(0, 0, 0, 3, 3, 3, segments: 24, rings: 12);
      bool keep(double x, double y, double z) => x < 0.4;
      final rough = sphere.where(keep), fine = sphere.carve(keep);
      expect(fine.triangleCount, greaterThan(rough.triangleCount));
      // Ningún vértice usado del resultado fino queda muy dentro de la zona eliminada.
      var maxX = -1e9;
      for (final i in fine.indices) {
        maxX = maxX > fine.positions[i * 3] ? maxX : fine.positions[i * 3];
      }
      expect(maxX, lessThan(1.2));
    });

    test('las superficies de volumen apuntan hacia afuera', () {
      const v = PrismVolume(0, 0, 2.5, 1.25, 1, 8, n: 2.6, taper: 0.88);
      final m = v.surface();
      var outward = 0;
      for (var t = 0; t < m.indices.length; t += 3) {
        final p = m.positions;
        final a = m.indices[t] * 3, b = m.indices[t + 1] * 3, c = m.indices[t + 2] * 3;
        final ux = p[b] - p[a], uy = p[b + 1] - p[a + 1], uz = p[b + 2] - p[a + 2];
        final vx = p[c] - p[a], vy = p[c + 1] - p[a + 1], vz = p[c + 2] - p[a + 2];
        final nx = uy * vz - uz * vy, ny = uz * vx - ux * vz, nz = ux * vy - uy * vx;
        final cx = (p[a] + p[b] + p[c]) / 3, cy = (p[a + 1] + p[b + 1] + p[c + 1]) / 3, cz = (p[a + 2] + p[b + 2] + p[c + 2]) / 3;
        if (nx * cx + ny * cy + nz * (cz - 4.5) > 0) outward++;
      }
      expect(outward, m.triangleCount);
    });

    test('ruido determinista y acotado', () {
      for (var i = 0; i < 50; i++) {
        final v = fbm(i * 0.37, i * 0.11, -i * 0.23);
        expect(v, inInclusiveRange(0, 1));
        expect(fbm(i * 0.37, i * 0.11, -i * 0.23), v);
      }
    });
  });

  group('Modelo dental paramétrico', () {
    test('las 32 piezas permanentes generan su escena', () {
      for (final t in allTeeth.where((t) => !t.primary)) {
        final m = ToothModel(t.fdi, detail: 0.6);
        final s = m.anatomyScene();
        expect(s.parts.every((p) => p.mesh.triangleCount > 0), isTrue, reason: 'FDI ${t.fdi}');
        // Corona hacia abajo en el maxilar y hacia arriba en la mandíbula.
        final e = s.parts.firstWhere((p) => p.layer == 'enamel').mesh.bounds();
        final r = s.parts.firstWhere((p) => p.layer == 'cementum').mesh.bounds();
        final crownCenter = (e[2] + e[5]) / 2, rootCenter = (r[2] + r[5]) / 2;
        expect(t.upper ? crownCenter < rootCenter : crownCenter > rootCenter, isTrue, reason: 'FDI ${t.fdi}');
        // Colores por vértice alineados con la malla.
        for (final p in s.parts) {
          expect(p.colors?.length ?? p.mesh.positions.length, p.mesh.positions.length);
        }
      }
    });

    test('raíces y conductos según la configuración más frecuente', () {
      expect(ToothModel(16).roots, hasLength(3));
      expect(ToothModel(16).canalPaths(), hasLength(4)); // MV1, MV2, DV, P
      expect(ToothModel(36).roots, hasLength(2));
      expect(ToothModel(36).canalPaths(), hasLength(3)); // MV, ML, D
      expect(ToothModel(14).roots, hasLength(2));
      expect(ToothModel(11).roots, hasLength(1));
      expect(() => ToothModel(55), throwsArgumentError);
    });

    test('dimensiones de corona según Wheeler', () {
      final m = ToothModel(36);
      final e = m.enamelMesh.bounds();
      expect(e[3] - e[0], closeTo(11.0, 0.6)); // mesiodistal
      expect(e[5], closeTo(7.5, 0.3)); // altura de corona
    });
  });

  group('Procesos y tratamientos', () {
    test('todos los pasos tienen texto, referencias y escena', () {
      expect(atlasTopics.length, greaterThanOrEqualTo(6));
      for (final topic in atlasTopics) {
        expect(topic.references, isNotEmpty);
        final steps = topic.steps();
        expect(steps.length, greaterThanOrEqualTo(4), reason: topic.id);
        for (final s in steps) {
          expect(s.title, isNotEmpty);
          expect(s.body.length, greaterThan(80), reason: '${topic.id}: ${s.title}');
          final scene = s.build();
          expect(scene.parts, isNotEmpty);
          final ids = scene.layers.map((l) => l.id).toSet();
          expect(scene.parts.every((p) => ids.contains(p.layer)), isTrue, reason: '${topic.id}: ${s.title}');
        }
      }
      expect(topicById('endodoncia'), isNotNull);
      expect(topicById('no-existe'), isNull);
    });
  });

  group('Importar modelos', () {
    test('STL binario (ida y vuelta)', () {
      final stl = encodeStl(_cube());
      final m = parseModel('cubo.stl', stl);
      expect(m.triangleCount, _cube().triangleCount);
      expect(m.vertexCount, lessThan(m.triangleCount * 3)); // vértices unidos
    });

    test('STL ASCII y OBJ con cuadriláteros e índices negativos', () {
      const ascii = 'solid t\nfacet normal 0 0 1\nouter loop\nvertex 0 0 0\nvertex 1 0 0\nvertex 0 1 0\nendloop\nendfacet\nendsolid t\n';
      expect(parseModel('t.stl', Uint8List.fromList(utf8.encode(ascii))).triangleCount, 1);
      const obj = 'v 0 0 0\nv 1 0 0\nv 1 1 0\nv 0 1 0\nf 1/1/1 2/2/2 3/3/3 4/4/4\nv 0 0 1\nf -1 1 2\n';
      expect(parseModel('q.obj', Uint8List.fromList(utf8.encode(obj))).triangleCount, 3);
    });

    test('GLB con nodo trasladado', () {
      final pos = Float32List.fromList([0, 0, 0, 1, 0, 0, 0, 1, 0]);
      final bin = pos.buffer.asUint8List();
      final json = utf8.encode(jsonEncode({
        'asset': {'version': '2.0'},
        'buffers': [{'byteLength': bin.length}],
        'bufferViews': [{'buffer': 0, 'byteOffset': 0, 'byteLength': bin.length}],
        'accessors': [{'bufferView': 0, 'componentType': 5126, 'count': 3, 'type': 'VEC3'}],
        'meshes': [
          {'primitives': [{'attributes': {'POSITION': 0}}]},
        ],
        'nodes': [
          {'mesh': 0, 'translation': [10, 0, 0]},
        ],
        'scenes': [
          {'nodes': [0]},
        ],
        'scene': 0,
      }));
      int pad(int n) => (n + 3) & ~3;
      final jl = pad(json.length), bl = pad(bin.length);
      final out = ByteData(12 + 8 + jl + 8 + bl);
      out.setUint32(0, 0x46546C67, Endian.little);
      out.setUint32(4, 2, Endian.little);
      out.setUint32(8, out.lengthInBytes, Endian.little);
      out.setUint32(12, jl, Endian.little);
      out.setUint32(16, 0x4E4F534A, Endian.little);
      final bytes = out.buffer.asUint8List();
      bytes.setAll(20, json);
      for (var i = json.length; i < jl; i++) {
        bytes[20 + i] = 0x20;
      }
      out.setUint32(20 + jl, bl, Endian.little);
      out.setUint32(24 + jl, 0x004E4942, Endian.little);
      bytes.setAll(28 + jl, bin);
      final m = parseModel('t.glb', bytes);
      expect(m.triangleCount, 1);
      // Centrado tras importar: ancho 1 en x.
      final b = m.bounds();
      expect(b[3] - b[0], closeTo(1, 1e-5));
    });

    test('simplificación por agrupamiento y errores legibles', () {
      final dense = ellipsoid(0, 0, 0, 5, 5, 5, segments: 160, rings: 120);
      final s = simplifyMesh(dense, 4000);
      expect(s.triangleCount, lessThanOrEqualTo(4000));
      expect(s.triangleCount, greaterThan(500));
      expect(() => parseModel('x.ply', Uint8List(10)), throwsA(isA<ModelImportException>()));
      expect(() => parseModel('x.obj', Uint8List.fromList(utf8.encode('v 0 0 0\n'))), throwsA(isA<ModelImportException>()));
    });
  });

  group('Modo explorar', () {
    test('concavidad: positiva en un surco y negativa en una cresta', () {
      // Superficie en "V" (surco a lo largo de y en x = 0) muestreada en rejilla.
      Mesh grid(double Function(double x) h) {
        final mb = MeshBuilder();
        final rows = <List<int>>[];
        for (var i = 0; i <= 10; i++) {
          final x = -1 + i / 5;
          rows.add([for (var j = 0; j <= 4; j++) mb.vertex(x, j - 2.0, h(x))]);
        }
        for (var i = 0; i < 10; i++) {
          for (var j = 0; j < 4; j++) {
            final a = rows[i][j], b = rows[i + 1][j], c = rows[i + 1][j + 1], d = rows[i][j + 1];
            mb.tri(a, b, c);
            mb.tri(a, c, d);
          }
        }
        return mb.build();
      }

      final groove = grid((x) => x.abs()), ridge = grid((x) => -x.abs());
      final mid = 5 * 5 + 2; // vértice central (x = 0, y = 0)
      expect(groove.normals[mid * 3 + 2], greaterThan(0), reason: 'normales hacia +z');
      expect(groove.cavity(smooth: 0)[mid], greaterThan(0.05));
      expect(ridge.cavity(smooth: 0)[mid], lessThan(-0.05));
    });

    test('cada tejido de la escena anatómica tiene ficha con medidas', () {
      final m = ToothModel(36);
      for (final l in ToothModel.layerDefs) {
        final d = tissueDetail(l.id, tooth: m);
        expect(d, isNotNull, reason: l.id);
        expect(d!.summary.length, greaterThan(40));
        expect(d.histology, isNotEmpty, reason: l.id);
        expect(d.facts, isNotEmpty, reason: l.id);
        expect(d.micro, isNotNull, reason: l.id);
      }
      // Medidas propias de la pieza: conductos del 36.
      final pulp = tissueDetail('pulp', tooth: m)!;
      expect(pulp.facts.first.$2, contains('3'));
      expect(tissueDetail('desconocida'), isNull);
    });

    test('encuadre por capa y selección por toque', () {
      final scene = ToothModel(11).anatomyScene();
      final whole = scene.frame(), pulp = scene.layerFrame('pulp')!;
      expect(pulp.$4, lessThan(whole.$4 * 1.2));
      expect(scene.layerFrame('no-existe'), isNull);

      final pick = PickBuffer()
        ..pos = Float32List.fromList([0, 0, 10, 0, 0, 10, 0, 0, 10, 0, 0, 10])
        ..layer = ['bone', 'enamel']
        ..opacity = Float32List.fromList([1, 1])
        ..count = 2;
      expect(pick.hit(const Offset(2, 2)), 'enamel', reason: 'gana el último dibujado (el más cercano)');
      pick.opacity[1] = 0.3;
      expect(pick.hit(const Offset(2, 2)), 'bone', reason: 'se prefiere la parte sólida a la translúcida de delante');
      pick
        ..opacity[0] = 0.3
        ..opacity[1] = 0.05;
      expect(pick.hit(const Offset(2, 2)), 'bone', reason: 'las capas casi transparentes no se eligen');
      expect(pick.hit(const Offset(20, 20)), isNull);
    });

    testWidgets('elegir un tejido muestra su ficha y se puede cerrar', (tester) async {
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final m = ToothModel(36);
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(body: AtlasStage(scene: m.anatomyScene(), detailFor: (l) => tissueDetail(l, tooth: m))),
      ));
      await tester.pump();
      expect(find.text('Toca una parte para verla a detalle'), findsOneWidget);
      await tester.tap(find.widgetWithText(ChoiceChip, 'Dentina'));
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text('Histología'), findsOneWidget);
      expect(find.textContaining('Túbulos dentinarios'), findsWidgets);
      await tester.tap(find.byTooltip('Salir del detalle').first);
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 500));
      }
      expect(find.text('Histología'), findsNothing);
    });
  });

  test('guía de uso: cada sección tiene contenido', () {
    expect(userGuide.length, greaterThanOrEqualTo(6));
    for (final s in userGuide) {
      expect(s.items, isNotEmpty);
      for (final i in s.items) {
        expect(i.text.length, greaterThan(10));
      }
    }
    expect(userGuide.expand((s) => s.items).any((i) => i.title == 'Atlas 3D'), isTrue);
  });
}
