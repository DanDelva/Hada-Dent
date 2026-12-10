import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../engine/mesh.dart';
import '../engine/renderer.dart';
import 'tissue_paint.dart';
import 'tooth_model.dart';

/// Un paso de un proceso o tratamiento, con su escena 3D.
class AtlasStep {
  const AtlasStep({required this.title, required this.body, required this.build, this.cut, this.view});
  final String title;
  final String body;
  final Scene3D Function() build;

  /// Corte sugerido para ver el interior en este paso.
  final CutPlane? cut;

  /// Vista sugerida (giro, inclinación) en radianes.
  final (double, double)? view;
}

/// Tema del atlas: una secuencia de pasos sobre un mismo modelo.
class AtlasTopic {
  const AtlasTopic({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.fdi,
    required this.references,
    required this.steps,
  });
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int fdi;
  final List<String> references;
  final List<AtlasStep> Function() steps;
}

/// Capas adicionales de los procedimientos.
const _extraLayers = [
  LayerDef('caries', 'Caries / lesión', TissueColors.caries),
  LayerDef('lesion', 'Lesión periapical', TissueColors.lesion, opacity: 0.85),
  LayerDef('calculus', 'Biopelícula y cálculo', TissueColors.calculus),
  LayerDef('material', 'Materiales', TissueColors.adhesive),
  LayerDef('restoration', 'Restauración', TissueColors.composite),
  LayerDef('implant', 'Implante y pilar', TissueColors.titanium),
  LayerDef('instrument', 'Instrumentos', TissueColors.file),
];


/// Estado de la pulpa y los conductos.
enum PulpState { healthy, inflamed, necrotic, empty, irrigated, obturated, filled }

/// Ensambla una escena de un diente con modificaciones (cavidades, caries,
/// restauraciones, instrumentos) en el marco local del modelo.
class ToothKit {
  ToothKit(this.m);
  final ToothModel m;
  final parts = <ScenePart>[];
  final labels = <SceneLabel>[];

  double get occlusalCenter => m.crownHeight(0, 0);
  double get dentinTop => occlusalCenter - m.eOcc;
  double get pulpTop => m.pulpRoof + 0.4;

  void add(String layer, Mesh mesh, Color color, {bool closed = false, bool interior = false}) {
    if (mesh.triangleCount == 0) return;
    parts.add(paintedPart(m, layer, mesh, color, closed: closed, interior: interior));
  }

  void label(String layer, String text, double x, double y, double z) => labels.add(m.orientLabel(layer, text, x, y, z));

  bool insideTooth(double x, double y, double z) => m.inside(x, y, z);

  /// Periodonto: hueso alveolar, ligamento y encía.
  void periodontium({
    double crest = -1.8,
    double margin = 1.0,
    double recession = 0,
    double swell = 0,
    Color gingivaColor = TissueColors.gingiva,
    bool pdl = true,
  }) {
    add('bone', m.bone(crest: crest), TissueColors.bone, closed: true);
    add('gingiva', m.gingiva(margin: margin, crest: crest, swell: swell, recession: recession), gingivaColor);
    if (pdl) add('pdl', m.pdl(top: crest + 0.3), TissueColors.pdl);
  }

  /// Diente con sus capas y modificaciones.
  void tooth({
    Volume? remove,
    Volume? caries,
    Volume? whiteSpot,
    Volume? restoration,
    Color restorationColor = TissueColors.composite,
    Color? wallColor,
    String wallLayer = 'material',
    PulpState pulp = PulpState.healthy,
    bool enamel = true,
    bool crownDentin = true,
  }) {
    bool removed(double x, double y, double z) => remove != null && remove.contains(x, y, z);
    bool carious(double x, double y, double z) => caries != null && caries.contains(x, y, z);
    bool restored(double x, double y, double z) => restoration != null && restoration.contains(x, y, z);

    // Esmalte.
    if (enamel) {
      final e = m.enamelMesh;
      add('enamel', e.carve((x, y, z) => !removed(x, y, z) && !restored(x, y, z) && !(whiteSpot?.contains(x, y, z) ?? false) && !carious(x, y, z)),
          TissueColors.enamel, closed: remove == null && restoration == null && whiteSpot == null && caries == null);
      if (whiteSpot != null) {
        bool fissure(double x, double y, double z) => whiteSpot.contains(x * 3, y * 6, z);
        add('caries', e.carve((x, y, z) => whiteSpot.contains(x, y, z) && !fissure(x, y, z) && !removed(x, y, z)), const Color(0xFFFFFFFF));
        // Fisura pigmentada en el centro de la lesión.
        add('caries', e.carve(fissure), const Color(0xFF9C8466));
        // Lesión dentro del esmalte (visible en corte).
        add('caries', whiteSpot.surface().carve((x, y, z) => m.insideCrown(x, y, z) && !m.insideDentin(x, y, z)), const Color(0xFFFAFAF7));
      }
      if (caries != null) add('caries', e.carve((x, y, z) => carious(x, y, z) && !removed(x, y, z) && !restored(x, y, z)), TissueColors.caries);
      if (restoration != null) add('restoration', e.carve(restored), restorationColor);
    }
    // Dentina (corona y raíz).
    if (crownDentin) {
      add('dentin', m.dentinCrownMesh.carve((x, y, z) => !removed(x, y, z) && !carious(x, y, z) && !restored(x, y, z)), TissueColors.dentin);
    }
    add('dentin', m.rootDentinMesh, TissueColors.dentin);
    add('cementum', m.rootMesh, TissueColors.cementum, closed: true);

    // Caries en dentina.
    if (caries != null) {
      add('caries', caries.surface().carve((x, y, z) => m.insideDentin(x, y, z) && !removed(x, y, z) && !m.insidePulpChamber(x, y, z)),
          TissueColors.caries);
    }
    // Paredes de la cavidad (vistas desde dentro).
    if (remove != null) {
      final walls = remove.surface().carve((x, y, z) => m.inside(x, y, z) && !m.insidePulpChamber(x, y, z) && !restored(x, y, z)).flipped();
      if (wallColor != null) {
        add(wallLayer, walls, wallColor, interior: true);
      } else {
        add('enamel', walls.carve((x, y, z) => !m.insideDentin(x, y, z)), TissueColors.enamel, interior: true);
        add('dentin', walls.carve((x, y, z) => m.insideDentin(x, y, z) && !carious(x, y, z)), TissueColors.dentin, interior: true);
        add('caries', walls.carve((x, y, z) => m.insideDentin(x, y, z) && carious(x, y, z)), TissueColors.caries, interior: true);
      }
    }
    if (restoration != null) {
      add('restoration', restoration.surface().carve((x, y, z) => m.inside(x, y, z) && !m.insidePulpChamber(x, y, z)), restorationColor);
    }

    // Pulpa y conductos.
    switch (pulp) {
      case PulpState.healthy || PulpState.inflamed || PulpState.necrotic:
        final c = switch (pulp) {
          PulpState.inflamed => TissueColors.inflamed,
          PulpState.necrotic => TissueColors.necrotic,
          _ => TissueColors.pulp,
        };
        add('pulp', Mesh.merge([m.pulpMesh, m.canalMesh]), c, closed: true);
      case PulpState.empty:
        add('dentin', m.pulpMesh.carve((x, y, z) => !removed(x, y, z)).flipped(), AtlasColors.chamberWall, interior: true);
        add('pulp', m.canals(widen: 1.3), TissueColors.canalEmpty, closed: true);
      case PulpState.irrigated:
        add('dentin', m.pulpMesh.carve((x, y, z) => !removed(x, y, z)).flipped(), AtlasColors.chamberWall, interior: true);
        add('material', Mesh.merge([m.pulpMesh, m.canals(widen: 1.3)]), TissueColors.irrigant);
      case PulpState.obturated:
        add('dentin', m.pulpMesh.carve((x, y, z) => !removed(x, y, z)).flipped(), AtlasColors.chamberWall, interior: true);
        add('restoration', m.canals(widen: 1.3), TissueColors.gutta, closed: true);
      case PulpState.filled:
        add('restoration', m.canals(widen: 1.3), TissueColors.gutta, closed: true);
        add('restoration', m.pulpMesh, restorationColor, closed: true);
    }
  }

  /// Lesión periapical alrededor de cada ápice.
  void periapicalLesion({double size = 1.0}) {
    for (final r in m.roots) {
      final (z, cx, cy, _, _) = m.rootAt(r, 1);
      add('lesion', ellipsoid(cx, cy, z - 0.2, 1.9 * size, 1.7 * size, 1.6 * size, segments: 22, rings: 12), TissueColors.lesion, closed: true);
    }
    final (z, cx, cy, _, _) = m.rootAt(m.roots.first, 1);
    label('lesion', 'Lesión periapical', cx, cy, z - 1.5);
  }

  /// Lima endodóntica en cada conducto, con tope de goma y mango ISO.
  void files({Color handle = AtlasColors.isoRed, double reach = 1}) {
    for (final (_, path) in m.canalPaths()) {
      final o = path.first;
      final top = (o.$1 * 0.8, o.$2 * 0.8, m.crownLen + 2.2);
      final end = ((path.length - 1) * reach).round().clamp(1, path.length - 1);
      final shaft = [top, (o.$1, o.$2, o.$3 + 0.3), ...path.sublist(1, end + 1)];
      add('instrument', tube(shaft, (s) => 0.3 - 0.17 * s, segments: 8), TissueColors.file, closed: true);
      add('instrument', tube([(top.$1, top.$2, m.crownLen + 0.2), (top.$1, top.$2, m.crownLen + 0.5)], (_) => 0.75, segments: 12),
          AtlasColors.stopColor, closed: true);
      add('instrument', tube([(top.$1, top.$2, top.$3), (top.$1, top.$2, top.$3 + 3.2)], (_) => 0.85, segments: 12), handle, closed: true);
    }
  }

  /// Aguja de irrigación de salida lateral en el primer conducto.
  void irrigationNeedle() {
    final (_, path) = m.canalPaths().first;
    final o = path.first;
    final top = (o.$1 * 0.8, o.$2 * 0.8, m.crownLen + 2.5);
    final end = (path.length * 0.75).round();
    add('instrument', tube([top, (o.$1, o.$2, o.$3 + 0.3), ...path.sublist(1, end)], (_) => 0.16, segments: 8), AtlasColors.steel,
        closed: true);
    add('instrument', tube([top, (top.$1, top.$2, top.$3 + 2.5)], (_) => 0.6, segments: 12), const Color(0xFF3C7DD9), closed: true);
    label('instrument', 'Aguja de salida lateral', top.$1, top.$2, top.$3);
  }

  /// Sonda periodontal (Williams) en la cara vestibular, con la punta en [tipZ].
  void probe(double tipZ) {
    // La punta entra en el surco y el cuerpo se apoya en la convexidad vestibular de la corona.
    final y0 = (tipZ < 0 ? m.dims.blc / 2 * 0.97 : m.crownWidths(tipZ / m.crownLen).$2) + 0.28;
    final zc = m.crownLen * m.tb, yc = m.dims.bl / 2 + 0.45;
    var dy = yc - y0, dz = zc - tipZ;
    final l = math.sqrt(dy * dy + dz * dz);
    dy /= l;
    dz /= l;
    (double, double, double) at(double mm) => (0, y0 + dy * mm, tipZ + dz * mm);
    const len = 14.0;
    add('instrument', tube([at(0), at(len)], (s) => 0.22 + 0.1 * s, segments: 10), AtlasColors.steel, closed: true);
    for (final mm in const [1.0, 2.0, 3.0, 5.0, 7.0, 8.0, 9.0, 10.0]) {
      add('instrument', tube([at(mm - 0.12), at(mm + 0.12)], (_) => 0.29 + 0.1 * mm / len, segments: 10), AtlasColors.probeBand, closed: true);
    }
    final t = at(9);
    label('instrument', 'Sonda periodontal (mm)', t.$1, t.$2, t.$3);
  }

  /// Depósito anular (biopelícula o cálculo) alrededor del diente a la altura [z].
  void deposit(double z, Color color, {double thickness = 0.3, String text = ''}) {
    final double a, b;
    if (z >= 0) {
      final (ca, cb) = m.crownWidths((z / m.crownLen).clamp(0.0, 1.0));
      (a, b) = (ca, cb);
    } else {
      (a, b) = (m.dims.mdc / 2, m.dims.blc / 2);
    }
    add('calculus', ringTorus(a + thickness * 0.4, b + thickness * 0.4, m.n, z, thickness), color);
    if (text.isNotEmpty) label('calculus', text, a * 0.3, b + thickness, z);
  }

  Scene3D scene() {
    final used = parts.map((p) => p.layer).toSet();
    // Encuadre fijo (corona + raíces) para que todos los pasos se vean igual.
    final e = m.orient(m.enamelMesh).bounds(), r = m.orient(m.rootMesh).bounds();
    return Scene3D(
      frameBox: [for (var i = 0; i < 3; i++) math.min(e[i], r[i]), for (var i = 3; i < 6; i++) math.max(e[i], r[i])],
      parts: parts,
      labels: labels,
      layers: [for (final l in [...ToothModel.layerDefs, ..._extraLayers]) if (used.contains(l.id)) l],
    );
  }
}

// ------------------------------------------------------------------ temas

ToothModel _molar() => ToothModel(36, detail: 1.1);

/// Volúmenes clínicos del 36 en su marco local.
class _V {
  _V(this.k);
  final ToothKit k;
  ToothModel get m => k.m;

  Volume get whiteSpot => EllipsoidVolume(0, 0, k.occlusalCenter + 0.2, 2.3, 1.5, 1.5);
  Volume get openingSmall => EllipsoidVolume(0, 0, k.occlusalCenter - 0.9, 0.85, 0.75, 1.7);
  Volume get dentinCaries => EllipsoidVolume(0, 0, k.dentinTop - 0.2, 2.6, 2.1, 1.1);
  Volume get openingDeep => EllipsoidVolume(0, 0, k.occlusalCenter - 1.2, 1.9, 1.5, 2.3);
  Volume get deepCaries => EllipsoidVolume(0, 0, k.dentinTop - 1.0, 2.9, 2.3, 2.1);
  Volume get classI => PrismVolume(0, 0, 2.5, 1.25, k.dentinTop - 0.7, m.crownLen + 1, n: 2.6, taper: 0.88);
  Volume classIIncrement(double from, double to) =>
      PrismVolume(0, 0, 2.5 * 0.97, 1.25 * 0.97, from, to, n: 2.6, taper: 0.88 + 0.12 * (from - classIFloor) / (m.crownLen + 1 - classIFloor));
  double get classIFloor => k.dentinTop - 0.7;
  Volume get access => PrismVolume(0.5, 0, 2.7, 2.1, k.pulpTop - 0.9, m.crownLen + 1, n: 2.4, taper: 0.78);
}

AtlasStep _step(String title, String body, void Function(ToothKit k, _V v) build, {CutPlane? cut, (double, double)? view}) =>
    AtlasStep(
      title: title,
      body: body,
      cut: cut,
      view: view,
      build: () {
        final k = ToothKit(_molar());
        build(k, _V(k));
        return k.scene();
      },
    );

const _md = CutPlane(1, 0); // corte mesiodistal por el centro (se ve desde vestibular)
const _top = (0.35, 0.95); // vista oclusal en tres cuartos

final atlasTopics = <AtlasTopic>[
  AtlasTopic(
    id: 'caries',
    title: 'Progresión de la caries',
    subtitle: 'Del esmalte sano a la lesión periapical',
    icon: Icons.coronavirus_rounded,
    color: const Color(0xFF8D6E63),
    fdi: 36,
    references: const [
      'Fejerskov O, Nyvad B, Kidd E. Dental Caries: The Disease and its Clinical Management. 3.ª ed. Wiley-Blackwell; 2015.',
      'Pitts NB, Ekstrand KR; ICDAS Foundation. ICDAS e ICCMS: sistemas de clasificación y manejo de caries. Community Dent Oral Epidemiol. 2013;41(1):e41-52.',
      'Schwendicke F, et al. Managing carious lesions: consensus recommendations on carious tissue removal. Adv Dent Res. 2016;28(2):58-67.',
      'American Association of Endodontists. Consensus Conference on Diagnostic Terminology. J Endod. 2009;35(12):1634-1644.',
    ],
    steps: () => [
      _step(
        'Molar sano',
        'Primer molar inferior (36) sano. Las fosas y fisuras oclusales retienen biopelícula y son el sitio donde más '
            'a menudo empieza la caries en molares. La caries es una enfermedad dinámica mediada por la biopelícula y '
            'modulada por la dieta (azúcares fermentables): alterna desmineralización y remineralización.',
        (k, v) {
          k.periodontium();
          k.tooth();
          k.label('enamel', 'Fosa central', 0, 0, k.occlusalCenter);
        },
        view: _top,
      ),
      _step(
        'Mancha blanca (lesión no cavitada)',
        'La pérdida de minerales bajo la superficie vuelve el esmalte opaco y blanco tiza, más visible al secarlo '
            '(ICDAS 1–2). En fosas y fisuras la lesión sigue la dirección de los prismas y se ensancha hacia la unión '
            'amelodentinaria (activa el corte para verla). Se puede detener: control de biopelícula, flúor, sellantes '
            'y menos azúcares.',
        (k, v) {
          k.periodontium();
          k.tooth(whiteSpot: v.whiteSpot);
          k.label('caries', 'Mancha blanca', 0, 0.8, k.occlusalCenter);
        },
        view: _top,
      ),
      _step(
        'Caries en dentina',
        'Microcavidad en el esmalte y lesión que se extiende lateralmente por la unión amelodentinaria y avanza '
            'hacia la pulpa (ICDAS 3–5). En dentina se distinguen la dentina infectada (blanda y muy contaminada) y '
            'la afectada (desmineralizada pero remineralizable). La pulpa responde formando dentina terciaria. En la '
            'radiografía de aleta de mordida se ve una radiolucidez en dentina.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.openingSmall, caries: v.dentinCaries);
          k.label('caries', 'Caries en dentina', 2.0, 0, k.dentinTop - 0.2);
        },
        cut: _md,
      ),
      _step(
        'Caries profunda y pulpitis',
        'La cavidad alcanza el tercio interno de la dentina y los productos bacterianos llegan a la pulpa por los '
            'túbulos. Pulpitis reversible: dolor provocado (frío, dulce) que cede al retirar el estímulo. Pulpitis '
            'irreversible sintomática: dolor espontáneo o que persiste tras el estímulo; indica tratamiento de '
            'conductos.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.openingDeep, caries: v.deepCaries, pulp: PulpState.inflamed);
          k.label('pulp', 'Pulpa inflamada', 0, 0, k.m.pulpRoof - 0.4);
        },
        cut: _md,
      ),
      _step(
        'Necrosis y periodontitis apical',
        'Sin tratamiento, la pulpa se necrosa y el sistema de conductos se infecta. Los irritantes salen por el '
            'foramen apical y causan periodontitis apical: la reabsorción ósea aparece como una radiolucidez '
            'periapical. Las pruebas de sensibilidad son negativas y la percusión puede ser positiva. Tratamiento: '
            'endodoncia o extracción.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.openingDeep, caries: v.deepCaries, pulp: PulpState.necrotic);
          k.periapicalLesion();
        },
        cut: _md,
      ),
    ],
  ),
  AtlasTopic(
    id: 'resina',
    title: 'Restauración de resina clase I',
    subtitle: 'Preparación, adhesión e incrementos',
    icon: Icons.auto_fix_high_rounded,
    color: const Color(0xFF26A69A),
    fdi: 36,
    references: const [
      'Ritter AV, Boushell LW, Walter R. Sturdevant\'s Art and Science of Operative Dentistry. 7.ª ed. Elsevier; 2019.',
      'Schwendicke F, et al. Managing carious lesions: consensus recommendations on carious tissue removal. Adv Dent Res. 2016;28(2):58-67.',
      'Nakabayashi N, Kojima K, Masuhara E. The promotion of adhesion by the infiltration of monomers into tooth substrates. J Biomed Mater Res. 1982;16(3):265-273.',
      'Feilzer AJ, De Gee AJ, Davidson CL. Setting stress in composite resin in relation to configuration of the restoration. J Dent Res. 1987;66(11):1636-1639.',
    ],
    steps: () => [
      _step(
        'Diagnóstico y aislamiento',
        'Caries oclusal en dentina del 36 (clase I de Black: fosas y fisuras). Antes de preparar: diagnóstico clínico '
            'y radiográfico, anestesia y aislamiento absoluto con dique de goma. Controlar la humedad es '
            'imprescindible para la adhesión.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.openingSmall, caries: v.dentinCaries);
        },
        cut: _md,
      ),
      _step(
        'Preparación cavitaria',
        'Acceso por la fosa central y remoción selectiva de la caries: se elimina la dentina infectada y, cerca de la '
            'pulpa, se respeta la dentina afectada. Para resina la preparación es conservadora: sin retenciones '
            'mecánicas ni extensión preventiva, con ángulos internos redondeados y conservando los rebordes '
            'marginales.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.classI);
          k.label('dentin', 'Piso en dentina', 0, -0.6, v.classIFloor);
          k.label('enamel', 'Reborde marginal', k.m.dims.md / 2 - 0.9, 0, k.m.crownHeight(0.82, 0));
        },
        view: _top,
      ),
      _step(
        'Grabado ácido',
        'Ácido fosfórico al 30–40 %: 15–30 s en esmalte y no más de 15 s en dentina (técnica de grabado total); '
            'luego lavado y secado sin desecar la dentina. En el esmalte crea microrretenciones y en la dentina expone '
            'la red de colágeno. Alternativa: adhesivo autograbante con grabado selectivo del esmalte.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.classI, wallColor: AtlasColors.etch);
          k.label('material', 'Gel de ácido fosfórico', 0, 0, v.classIFloor + 1);
        },
        view: _top,
      ),
      _step(
        'Sistema adhesivo',
        'Se aplica el adhesivo frotando, se evapora el solvente con aire suave y se fotopolimeriza según el '
            'fabricante (≈10–20 s). Los monómeros infiltran el colágeno y forman la capa híbrida, que une la resina '
            'a la dentina.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.classI, wallColor: TissueColors.adhesive);
          k.label('material', 'Capa de adhesivo', 0, 0, v.classIFloor + 1);
        },
        view: _top,
      ),
      _step(
        'Resina por incrementos',
        'Incrementos de 2 mm como máximo, colocados en forma oblicua y fotopolimerizados uno a uno (≈20 s, según la '
            'lámpara y el color). Así se polimeriza por completo y se reduce la tensión de contracción, alta en la '
            'clase I por su factor de configuración (factor C). Las resinas bulk-fill admiten incrementos de 4–5 mm.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.classI, wallColor: TissueColors.adhesive);
          final f = v.classIFloor;
          k.add('restoration', v.classIIncrement(f, f + 1.4).surface(), TissueColors.composite, closed: true);
          k.add('restoration', v.classIIncrement(f + 1.4, f + 2.4).surface(), AtlasColors.increment2, closed: true);
          k.label('restoration', '1.er incremento', 1.5, 0, f + 0.7);
          k.label('restoration', '2.º incremento', -1.5, 0, f + 1.9);
        },
        view: _top,
      ),
      _step(
        'Restauración terminada',
        'Se modela la anatomía oclusal, se ajusta la oclusión con papel de articular y se pule. La restauración '
            'devuelve forma y función; también hay que controlar el riesgo de caries del paciente y revisar el sellado '
            'marginal en los controles.',
        (k, v) {
          k.periodontium();
          k.tooth(restoration: v.classI);
          k.label('restoration', 'Resina compuesta', 0, 0.4, k.occlusalCenter);
        },
        view: _top,
      ),
    ],
  ),
  AtlasTopic(
    id: 'endodoncia',
    title: 'Endodoncia de molar inferior',
    subtitle: 'Acceso, instrumentación, irrigación y obturación',
    icon: Icons.medical_services_rounded,
    color: const Color(0xFFE57373),
    fdi: 36,
    references: const [
      'Berman LH, Hargreaves KM, eds. Cohen\'s Pathways of the Pulp. 12.ª ed. Elsevier; 2020.',
      'Vertucci FJ. Root canal anatomy of the human permanent teeth. Oral Surg Oral Med Oral Pathol. 1984;58(5):589-599.',
      'Krasner P, Rankow HJ. Anatomy of the pulp-chamber floor. J Endod. 2004;30(1):5-16.',
      'European Society of Endodontology. Quality guidelines for endodontic treatment. Int Endod J. 2006;39(12):921-930.',
    ],
    steps: () => [
      _step(
        'Diagnóstico',
        'Pulpitis irreversible sintomática del 36 por caries profunda: dolor intenso y persistente al frío, con '
            'radiografía periapical. Anatomía más frecuente del primer molar inferior: 2 raíces (mesial y distal) y '
            '3 conductos (mesiovestibular, mesiolingual y distal); en cerca de un tercio de los casos hay un segundo '
            'conducto distal.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.openingDeep, caries: v.deepCaries, pulp: PulpState.inflamed);
        },
        cut: _md,
      ),
      _step(
        'Apertura cameral',
        'Con anestesia y dique de goma se elimina la caries y el techo de la cámara. En molares inferiores el contorno '
            'es trapezoidal, desplazado hacia mesial y con la base mayor hacia mesial. El acceso debe dar entrada en '
            'línea recta a los conductos sin desgastar el piso.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.access, pulp: PulpState.inflamed);
          k.label('pulp', 'Pulpa cameral expuesta', 0.5, 0, k.pulpTop);
        },
        view: _top,
      ),
      _step(
        'Remoción de la pulpa y localización de conductos',
        'Se retira la pulpa cameral y se localizan los orificios en el piso de la cámara, más oscuro que las paredes, '
            'siguiendo las leyes de simetría y de cambio de color. Se explora con una lima K fina (#08–#10) y se '
            'comprueba la permeabilidad.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.access, pulp: PulpState.empty);
          for (final (name, path) in k.m.canalPaths()) {
            final o = path.first;
            k.label('pulp', 'Orificio $name', o.$1, o.$2, o.$3);
          }
        },
        view: (0.2, 1.2),
      ),
      _step(
        'Longitud de trabajo e instrumentación',
        'La longitud de trabajo se determina con localizador electrónico de ápice y radiografía, y termina en la '
            'constricción apical (≈0,5–1 mm antes del ápice radiográfico). El tope de goma se apoya en una cúspide de '
            'referencia. Se da forma con limas manuales o rotatorias de níquel-titanio, respetando la curvatura '
            'original y manteniendo la permeabilidad.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.access, pulp: PulpState.empty);
          k.files();
          final (_, p) = k.m.canalPaths().first;
          k.label('instrument', 'Lima K #25 (mango rojo)', p.first.$1, p.first.$2, k.m.crownLen + 4);
          k.label('instrument', 'Tope de goma', p.first.$1, p.first.$2, k.m.crownLen + 0.4);
        },
        cut: _md,
      ),
      _step(
        'Irrigación',
        'El hipoclorito de sodio (0,5–5,25 %) disuelve tejido orgánico y es antimicrobiano; se aplica con aguja de '
            'salida lateral a 1–2 mm de la longitud de trabajo, sin trabarla en el conducto. El EDTA al 17 % elimina '
            'el barrillo dentinario y la activación sónica o ultrasónica mejora la limpieza. Nunca se debe forzar el '
            'irrigante más allá del ápice.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.access, pulp: PulpState.irrigated);
          k.irrigationNeedle();
          k.label('material', 'Hipoclorito de sodio', 0, 0, k.m.pulpFloor + 0.8);
        },
        cut: _md,
      ),
      _step(
        'Obturación',
        'Con los conductos secos (puntas de papel), se obturan con gutapercha y cemento sellador hasta la longitud de '
            'trabajo (condensación lateral, onda continua o cono único) para sellarlos en tres dimensiones. En la '
            'radiografía de control la obturación debe verse homogénea y a 0,5–2 mm del ápice.',
        (k, v) {
          k.periodontium();
          k.tooth(remove: v.access, pulp: PulpState.obturated);
          final (_, p) = k.m.canalPaths().last;
          final mid = p[p.length ~/ 2];
          k.label('restoration', 'Gutapercha', mid.$1, mid.$2, mid.$3);
        },
        cut: _md,
      ),
      _step(
        'Restauración coronaria',
        'El sellado coronario es tan importante como el apical. En molares con endodoncia se recomienda protección '
            'cuspídea (incrustación tipo onlay o corona) por el riesgo de fractura. Control clínico y radiográfico al '
            'año y hasta 4 años.',
        (k, v) {
          k.periodontium();
          k.tooth(restoration: v.access, pulp: PulpState.filled);
          k.label('restoration', 'Restauración de la cámara', 0.5, 0, k.pulpTop);
        },
        cut: _md,
      ),
    ],
  ),
  AtlasTopic(
    id: 'corona',
    title: 'Corona completa',
    subtitle: 'Tallado, impresión, provisional y cementación',
    icon: Icons.workspace_premium_rounded,
    color: const Color(0xFFFFB74D),
    fdi: 36,
    references: const [
      'Shillingburg HT, Sather DA, Wilson EL, et al. Fundamentals of Fixed Prosthodontics. 4.ª ed. Quintessence; 2012.',
      'Rosenstiel SF, Land MF, Fujimoto J. Contemporary Fixed Prosthodontics. 5.ª ed. Elsevier; 2016.',
      'Goodacre CJ, Campagni WV, Aquilino SA. Tooth preparations for complete crowns: an art form based on scientific principles. J Prosthet Dent. 2001;85(4):363-376.',
    ],
    steps: () => [
      _step(
        'Indicación',
        'Molar con endodoncia y gran pérdida de estructura: la corona completa protege las cúspides y devuelve '
            'forma y función. Debe quedar un férula de 1,5–2 mm de estructura dentaria sana por encima de la línea de '
            'terminación.',
        (k, v) {
          k.periodontium();
          k.tooth(restoration: v.access, pulp: PulpState.filled);
        },
        cut: _md,
      ),
      _step(
        'Tallado del muñón',
        'Reducción oclusal anatómica de 1,5–2 mm, reducción axial de 1–1,5 mm con convergencia total de 6–10° y línea '
            'de terminación en chamfer u hombro redondeado, idealmente yuxta- o supragingival. Principios: '
            'conservar estructura, retención y estabilidad, solidez, integridad marginal y salud periodontal.',
        (k, v) {
          k.periodontium();
          _stump(k);
          k.tooth(enamel: false, crownDentin: false, pulp: PulpState.filled);
        },
        view: (0.6, 0.45),
      ),
      _step(
        'Retracción gingival e impresión',
        'Un hilo retractor en el surco separa la encía y expone la línea de terminación; luego se toma la impresión '
            'con silicona por adición o con escáner intraoral, junto con el registro de mordida y el color.',
        (k, v) {
          k.periodontium(margin: 0.7);
          _stump(k);
          k.tooth(enamel: false, crownDentin: false, pulp: PulpState.filled);
          final (a, b) = (k.m.dims.mdc / 2, k.m.dims.blc / 2);
          k.add('instrument', ringTorus(a + 0.25, b + 0.25, k.m.n, 0.15, 0.22), const Color(0xFF37474F), closed: false);
          k.label('instrument', 'Hilo retractor', 0, b + 0.3, 0.15);
        },
        view: (0.6, 0.45),
      ),
      _step(
        'Corona provisional',
        'Corona de acrílico (PMMA o bisacrílico) que protege el muñón, mantiene la salud gingival, la posición '
            'dentaria y la función mientras el laboratorio fabrica la corona definitiva.',
        (k, v) {
          k.periodontium();
          _stump(k);
          k.tooth(enamel: false, crownDentin: false, pulp: PulpState.filled);
          k.add('restoration', k.m.enamelMesh, TissueColors.acrylic);
          k.label('restoration', 'Provisional', 0, k.m.dims.bl / 2, k.m.crownLen * 0.6);
        },
      ),
      _step(
        'Corona definitiva',
        'Se prueba la adaptación marginal, los contactos proximales, la oclusión y la estética. Cementación según el '
            'material: zirconia con cemento de resina o ionómero modificado; disilicato de litio con cementación '
            'adhesiva. Vuelve transparente la capa «Restauración» para ver el muñón.',
        (k, v) {
          k.periodontium();
          _stump(k);
          k.tooth(enamel: false, crownDentin: false, pulp: PulpState.filled);
          k.add('restoration', k.m.enamelMesh, TissueColors.ceramic);
          k.label('restoration', 'Corona cerámica', 0, k.m.dims.bl / 2, k.m.crownLen * 0.6);
        },
      ),
    ],
  ),
  AtlasTopic(
    id: 'implante',
    title: 'Implante unitario',
    subtitle: 'Del sitio edéntulo a la corona sobre implante',
    icon: Icons.hardware_rounded,
    color: const Color(0xFF78909C),
    fdi: 36,
    references: const [
      'Resnik RR, ed. Misch\'s Contemporary Implant Dentistry. 4.ª ed. Elsevier; 2020.',
      'Brånemark PI, Hansson BO, Adell R, et al. Osseointegrated implants in the treatment of the edentulous jaw. Scand J Plast Reconstr Surg Suppl. 1977;16:1-132.',
      'Schropp L, Wenzel A, Kostopoulos L, Karring T. Bone healing and soft tissue contour changes following single-tooth extraction. Int J Periodontics Restorative Dent. 2003;23(4):313-323.',
      'Eriksson AR, Albrektsson T. Temperature threshold levels for heat-induced bone tissue injury. J Prosthet Dent. 1983;50(1):101-107.',
      'Tarnow DP, Cho SC, Wallace SS. The effect of inter-implant distance on the height of inter-implant bone crest. J Periodontol. 2000;71(4):546-549.',
    ],
    steps: () => [
      _step(
        'Sitio edéntulo y planificación',
        'Después de la extracción el reborde se reabsorbe, sobre todo en ancho y por vestibular (cerca del 50 % del '
            'ancho en 12 meses). Se planifica con tomografía de haz cónico: altura y ancho óseo, distancia al conducto '
            'dentario inferior (margen de seguridad de al menos 2 mm) y espacio para la prótesis.',
        (k, v) => _ridge(k),
        cut: _md,
      ),
      _step(
        'Osteotomía (fresado)',
        'Con colgajo o sin él, se fresa en secuencia de diámetros crecientes, con irrigación abundante y baja '
            'velocidad para no calentar el hueso por encima de ≈47 °C (necrosis). Una guía quirúrgica ayuda a lograr '
            'la posición tridimensional ideal.',
        (k, v) {
          _ridge(k, osteotomy: true);
          k.add('instrument', tube([(0, 0, -7), (0, 0, 9)], (_) => 1.0, segments: 14), AtlasColors.steel, closed: true);
          k.label('instrument', 'Fresa', 0, 1.0, 6);
          k.label('bone', 'Lecho óseo', 0, -1.2, -9);
        },
        cut: _md,
      ),
      _step(
        'Colocación del implante',
        'Implante roscado de titanio (aquí ≈4,1 × 10 mm) al nivel de la cresta o ligeramente por debajo, con '
            'estabilidad primaria. Distancias mínimas: 1,5 mm a los dientes vecinos y 3 mm entre implantes.',
        (k, v) {
          _ridge(k, osteotomy: true);
          _implant(k);
        },
        cut: _md,
      ),
      _step(
        'Oseointegración',
        'Unión estructural y funcional directa entre el hueso vivo y la superficie del implante. En el protocolo '
            'convencional se espera ≈2–3 meses en la mandíbula y 3–6 en el maxilar; el pilar de cicatrización da '
            'forma a la encía. La carga inmediata exige criterios estrictos.',
        (k, v) {
          _ridge(k, gingivaTop: 0.6);
          _implant(k);
          k.add('implant', loftAlong(4, (s) => (-1.8 + 4.2 * s, 0, 0, 2.1, 2.1), segments: 24), TissueColors.titanium, closed: true);
          k.label('implant', 'Pilar de cicatrización', 0, 2.1, 2.0);
        },
        cut: _md,
      ),
      _step(
        'Pilar protésico',
        'Se retira el cicatrizador y se atornilla el pilar (titanio o zirconia) con el torque que indica el '
            'fabricante. La conexión implante-pilar y el perfil de emergencia influyen en la estabilidad del hueso '
            'crestal y de la encía.',
        (k, v) {
          _ridge(k, gingivaTop: 0.6);
          _implant(k);
          _abutment(k);
        },
        view: (0.5, 0.35),
      ),
      _step(
        'Corona sobre implante',
        'Corona cementada o atornillada con contactos oclusales ligeros: el implante no tiene ligamento periodontal '
            'ni la movilidad fisiológica de un diente. Mantenimiento con higiene y controles para prevenir mucositis '
            'y periimplantitis.',
        (k, v) {
          _ridge(k, gingivaTop: 0.6);
          _implant(k);
          _abutment(k);
          k.add('restoration', k.m.enamelMesh, TissueColors.ceramic);
          k.label('restoration', 'Corona', 0, k.m.dims.bl / 2, k.m.crownLen * 0.6);
        },
      ),
    ],
  ),
  AtlasTopic(
    id: 'periodonto',
    title: 'Salud y enfermedad periodontal',
    subtitle: 'Encía sana, gingivitis y periodontitis',
    icon: Icons.water_drop_rounded,
    color: const Color(0xFFEC407A),
    fdi: 36,
    references: const [
      'Newman MG, Takei HH, Klokkevold PR, Carranza FA. Newman and Carranza\'s Clinical Periodontology. 13.ª ed. Elsevier; 2019.',
      'Gargiulo AW, Wentz FM, Orban B. Dimensions and relations of the dentogingival junction in humans. J Periodontol. 1961;32(3):261-267.',
      'Löe H, Theilade E, Jensen SB. Experimental gingivitis in man. J Periodontol. 1965;36:177-187.',
      'Papapanou PN, Sanz M, et al. Periodontitis: Consensus report of workgroup 2 of the 2017 World Workshop. J Clin Periodontol. 2018;45(Suppl 20):S162-S170.',
    ],
    steps: () => [
      _step(
        'Periodonto sano',
        'Encía rosada y firme, con el margen 1–2 mm por encima de la unión amelocementaria y un surco de 1–3 mm que '
            'no sangra al sondaje. La cresta ósea queda ≈1,5–2 mm por debajo de esa unión; entre ambas está la '
            'inserción supracrestal: epitelio de unión (≈1 mm) y tejido conectivo (≈1 mm). Marcas de la sonda '
            'Williams: 1, 2, 3, 5, 7, 8, 9 y 10 mm.',
        (k, v) {
          k.periodontium();
          k.tooth();
          k.probe(0.1);
          k.label('bone', 'Cresta ósea', k.m.dims.md / 2 + 0.6, 0, -1.8);
        },
      ),
      _step(
        'Gingivitis',
        'La biopelícula acumulada en el margen inflama la encía: roja, edematosa y con sangrado al sondaje. La '
            'profundidad aumenta por el agrandamiento (pseudobolsa), sin pérdida de inserción ni de hueso. Es '
            'reversible con un buen control de placa.',
        (k, v) {
          k.periodontium(margin: 1.6, swell: 0.6, gingivaColor: AtlasColors.gingivitis);
          k.tooth();
          k.deposit(1.4, AtlasColors.plaque, thickness: 0.28, text: 'Biopelícula');
          k.probe(0.1);
        },
      ),
      _step(
        'Periodontitis',
        'Pérdida de inserción y de hueso alveolar: bolsa periodontal (sondaje de 4 mm o más), cálculo subgingival y '
            'pérdida ósea. Se clasifica por estadio (I–IV: gravedad y complejidad) y grado (A–C: velocidad de '
            'progresión) según el Workshop Mundial 2017. Tratamiento: control de placa, raspado y alisado radicular.',
        (k, v) {
          k.periodontium(crest: -4.6, margin: 0.6, swell: 0.3, gingivaColor: AtlasColors.gingivitis);
          k.tooth();
          k.deposit(-1.4, TissueColors.calculus, thickness: 0.32, text: 'Cálculo subgingival');
          k.probe(-3.6);
          k.label('bone', 'Pérdida ósea', k.m.dims.md / 2 + 0.6, 0, -4.6);
        },
      ),
      _step(
        'Periodontitis avanzada',
        'Gran pérdida de inserción, con recesión gingival y pérdida ósea que deja expuesta la furca (lesión de '
            'furca), movilidad y riesgo de perder el diente (estadio III–IV). Requiere tratamiento no quirúrgico, '
            'posible cirugía periodontal y mantenimiento de por vida.',
        (k, v) {
          k.periodontium(crest: -7.6, recession: 2.6, gingivaColor: AtlasColors.gingivitis);
          k.tooth();
          k.deposit(-2.4, TissueColors.calculus, thickness: 0.34, text: 'Cálculo');
          k.probe(-6.6);
          k.label('cementum', 'Furca expuesta', 0, k.m.dims.blc / 2, -k.m.trunk - 0.3);
        },
      ),
    ],
  ),
];

AtlasTopic? topicById(String id) {
  for (final t in atlasTopics) {
    if (t.id == id) return t;
  }
  return null;
}

// ------------------------------------------------------------------ piezas auxiliares

/// Muñón tallado con su línea de terminación.
void _stump(ToothKit k) {
  final m = k.m;
  const axial = 1.4, occlusal = 1.8, marginFrac = 0.7;
  k.add('dentin', m.crownMesh(inset: axial, occlusalInset: occlusal, margin: marginFrac), TissueColors.dentin);
  // Línea de terminación: anillo plano entre la raíz y la base del muñón.
  final a0 = m.dims.mdc / 2, b0 = m.dims.blc / 2;
  final a1 = a0 - axial * marginFrac, b1 = b0 - axial * marginFrac;
  final mb = MeshBuilder();
  const seg = 48;
  final outer = <int>[], inner = <int>[];
  for (var i = 0; i < seg; i++) {
    final th = 2 * math.pi * i / seg;
    final (x0, y0) = superellipse(th, a0, b0, m.n);
    final (x1, y1) = superellipse(th, a1, b1, m.n);
    outer.add(mb.vertex(x0, y0, 0));
    inner.add(mb.vertex(x1, y1, 0));
  }
  for (var i = 0; i < seg; i++) {
    final j = (i + 1) % seg;
    mb.tri(outer[i], outer[j], inner[j]);
    mb.tri(outer[i], inner[j], inner[i]);
  }
  k.add('dentin', mb.build(), TissueColors.dentin);
  k.label('dentin', 'Línea de terminación', 0, b1 + 0.5, 0);
  k.label('dentin', 'Reducción oclusal', -1.5, 0, m.crownHeight(0, 0) - occlusal);
}

/// Reborde edéntulo (hueso y encía), con lecho de fresado opcional.
void _ridge(ToothKit k, {bool osteotomy = false, double? gingivaTop}) {
  final m = k.m;
  const crest = -2.2;
  final a = m.dims.md / 2 + 1.0, b = m.dims.blc / 2 + 1.1;
  final bottom = -(m.maxRootLen + 3.5);
  const drill = PrismVolume(0, 0, 2.0, 2.0, -11.8, 4, n: 2);
  var bone = loftAlong(10, (s) => (crest + (bottom - crest) * s, 0, 0, a, b), segments: 56, n: 4, capRings: 7);
  if (osteotomy) {
    bone = bone.carve((x, y, z) => !drill.contains(x, y, z));
    k.add('bone', drill.surface().where((x, y, z) => z < crest && z > bottom).flipped(), AtlasColors.osteotomy);
  }
  k.add('bone', bone, TissueColors.bone, closed: !osteotomy);
  final top = gingivaTop ?? crest + 1.6;
  final ga = a + 0.9, gb = b + 0.9;
  var gum = loftAlong(
    6,
    (s) {
      final z = crest - 3.5 + (top - crest + 3.5) * s;
      final f = s < 0.6 ? 1.0 : 1 - 0.3 * math.pow((s - 0.6) / 0.4, 2);
      return (z, 0, 0, ga * f, gb * f);
    },
    segments: 40,
    n: 3.2,
    capStart: false,
  );
  if (osteotomy) gum = gum.where((x, y, z) => x * x + y * y > 9 || z < crest);
  k.add('gingiva', gum, TissueColors.gingiva);
  k.label('bone', 'Reborde alveolar', a, 0, crest - 1.5);
}

/// Implante roscado (≈4,1 × 10 mm) con la plataforma en la cresta.
void _implant(ToothKit k) {
  const top = -2.0, len = 10.0, r = 1.75, pitch = 0.8;
  final body = loftAlong(
    110,
    (s) {
      final z = top - len + len * s; // s = 0 en el ápice
      final taper = s < 0.15 ? 0.72 + 0.28 * s / 0.15 : 1.0;
      return (z, 0, 0, r * taper, r * taper);
    },
    segments: 28,
    radiusScale: (th, s) {
      if (s > 0.93) return 0.98;
      final phase = 2 * math.pi * (len * s / pitch) - th;
      return 1 + 0.11 * math.sin(phase);
    },
  );
  k.add('implant', body, TissueColors.titanium, closed: true);
  k.label('implant', 'Implante de titanio', r, 0, top - len * 0.5);
}

void _abutment(ToothKit k) {
  final m = k.m;
  final mesh = loftAlong(
    10,
    (s) {
      final z = -2.0 + 6.8 * s;
      final double a, b;
      if (s < 0.35) {
        final f = s / 0.35;
        a = 1.75 + (m.dims.mdc / 2 - 0.9 - 1.75) * f;
        b = 1.75 + (m.dims.blc / 2 - 0.9 - 1.75) * f;
      } else {
        final f = (s - 0.35) / 0.65;
        a = (m.dims.mdc / 2 - 0.9) * (1 - 0.22 * f);
        b = (m.dims.blc / 2 - 0.9) * (1 - 0.22 * f);
      }
      return (z, 0, 0, a, b);
    },
    segments: 36,
    n: 2.6,
  );
  k.add('implant', mesh, AtlasColors.abutment, closed: true);
  k.label('implant', 'Pilar', m.dims.mdc / 2 - 1.2, 0, 3.0);
}
