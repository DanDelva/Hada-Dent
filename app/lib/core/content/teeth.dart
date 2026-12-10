/// Datos de anatomía dental con nomenclatura FDI (ISO 3950).
///
/// Las longitudes son **promedios de referencia** tomados de Wheeler's Dental
/// Anatomy (Nelson SJ, 11.ª ed., 2020). La anatomía de conductos describe las
/// configuraciones más frecuentes según Vertucci (1984) y la literatura de
/// endodoncia; existe variabilidad individual y poblacional, por lo que cada
/// caso debe confirmarse radiográficamente y bajo supervisión docente.
library;

enum ToothClass { incisor, canine, premolar, molar }

class ToothInfo {
  const ToothInfo({
    required this.fdi,
    required this.name,
    required this.cls,
    required this.roots,
    required this.canals,
    this.avgLengthMm,
    this.crownMm,
    this.rootMm,
    this.notes = const [],
    this.accessOutline = '',
  });

  final int fdi;
  final String name;
  final ToothClass cls;
  final String roots;
  final String canals;
  final double? avgLengthMm;
  final double? crownMm;
  final double? rootMm;
  final List<String> notes;
  final String accessOutline;

  int get quadrant => fdi ~/ 10;
  int get position => fdi % 10;
  bool get primary => quadrant >= 5;
  bool get upper => quadrant == 1 || quadrant == 2 || quadrant == 5 || quadrant == 6;
  bool get right => quadrant == 1 || quadrant == 4 || quadrant == 5 || quadrant == 8;
  String get arch => upper ? 'Maxilar' : 'Mandibular';
  String get side => right ? 'derecho' : 'izquierdo';
  String get dentition => primary ? 'Temporal' : 'Permanente';
  String get fullName => '$name ${upper ? 'superior' : 'inferior'} $side';

  /// Número de superficies oclusales/incisales: incisivos y caninos tienen
  /// borde incisal, posteriores cara oclusal.
  bool get posterior => cls == ToothClass.premolar || cls == ToothClass.molar;
}

class _Base {
  const _Base(this.name, this.cls, this.roots, this.canals,
      {this.len, this.crown, this.root, this.notes = const [], this.access = ''});
  final String name;
  final ToothClass cls;
  final String roots;
  final String canals;
  final double? len;
  final double? crown;
  final double? root;
  final List<String> notes;
  final String access;
}

// Posiciones 1..8 por arcada (permanentes).
const _upperPerm = <int, _Base>{
  1: _Base('Incisivo central', ToothClass.incisor, '1 raíz', 'Generalmente 1 conducto',
      len: 23.5, crown: 10.5, root: 13.0,
      notes: ['Conducto amplio en sentido vestíbulo-palatino en jóvenes.', 'Cámara con cuernos pulpares mesial y distal.'],
      access: 'Triangular con base hacia incisal, por palatino'),
  2: _Base('Incisivo lateral', ToothClass.incisor, '1 raíz', 'Generalmente 1 conducto',
      len: 22.0, crown: 9.0, root: 13.0,
      notes: ['Frecuente curvatura apical hacia distal.', 'Puede presentar dens invaginatus.'],
      access: 'Triangular u ovoide, por palatino'),
  3: _Base('Canino', ToothClass.canine, '1 raíz (la más larga de la dentición)', 'Generalmente 1 conducto',
      len: 27.0, crown: 10.0, root: 17.0,
      notes: ['Conducto ovalado en sentido vestíbulo-palatino.'],
      access: 'Ovoide, por palatino'),
  4: _Base('Primer premolar', ToothClass.premolar, 'Frecuentemente 2 raíces (vestibular y palatina)',
      'Frecuentemente 2 conductos (V y P)',
      len: 22.5, crown: 8.5, root: 14.0,
      notes: ['Puede presentar 1 o 3 raíces.', 'Concavidad mesial en raíz y cuello.'],
      access: 'Ovalada en sentido vestíbulo-palatino'),
  5: _Base('Segundo premolar', ToothClass.premolar, 'Generalmente 1 raíz', '1 o 2 conductos',
      len: 22.5, crown: 8.5, root: 14.0,
      notes: ['Cuando hay un solo conducto suele ser aplanado vestíbulo-palatino.'],
      access: 'Ovalada en sentido vestíbulo-palatino'),
  6: _Base('Primer molar', ToothClass.molar, '3 raíces (MV, DV, P)',
      '3 o 4 conductos: MV, DV, P y frecuentemente un segundo mesiovestibular (MV2)',
      len: 20.5, crown: 7.5, root: 13.0,
      notes: ['El MV2 suele localizarse en la línea entre MV y P.', 'La raíz palatina es la más larga.'],
      access: 'Triangular/trapezoidal, base hacia vestibular, en mitad mesial de la cara oclusal'),
  7: _Base('Segundo molar', ToothClass.molar, '3 raíces, con tendencia a la fusión', '3 conductos, a veces MV2',
      len: 20.0, crown: 7.0, root: 13.0,
      notes: ['Orificios más próximos entre sí que en el primer molar.'],
      access: 'Triangular, más aplanada'),
  8: _Base('Tercer molar', ToothClass.molar, 'Variable, frecuentemente fusionadas', 'Variable',
      len: 17.0, crown: 6.5, root: 11.0, notes: ['Anatomía muy variable.'], access: 'Según anatomía'),
};

const _lowerPerm = <int, _Base>{
  1: _Base('Incisivo central', ToothClass.incisor, '1 raíz', '1 conducto; puede tener 2 (V y L)',
      len: 21.5, crown: 9.0, root: 12.5,
      notes: ['Raíz aplanada mesiodistalmente: buscar un segundo conducto lingual.'],
      access: 'Ovoide alargada en sentido incisogingival, por lingual'),
  2: _Base('Incisivo lateral', ToothClass.incisor, '1 raíz', '1 conducto; puede tener 2 (V y L)',
      len: 23.5, crown: 9.5, root: 14.0, notes: ['Similar al central, ligeramente mayor.'],
      access: 'Ovoide alargada, por lingual'),
  3: _Base('Canino', ToothClass.canine, '1 raíz; ocasionalmente 2', 'Generalmente 1 conducto',
      len: 27.0, crown: 11.0, root: 16.0, access: 'Ovoide, por lingual'),
  4: _Base('Primer premolar', ToothClass.premolar, 'Generalmente 1 raíz', 'Generalmente 1; puede bifurcarse',
      len: 22.5, crown: 8.5, root: 14.0,
      notes: ['Posible división del conducto en el tercio medio o apical.'],
      access: 'Ovalada en sentido vestíbulo-lingual, desplazada a vestibular'),
  5: _Base('Segundo premolar', ToothClass.premolar, '1 raíz', 'Generalmente 1 conducto',
      len: 22.5, crown: 8.0, root: 14.5, access: 'Ovalada vestíbulo-lingual'),
  6: _Base('Primer molar', ToothClass.molar, '2 raíces (mesial y distal)',
      'Frecuentemente 3 conductos (MV, ML, D); a veces 2 distales; ocasionalmente conducto mesial medio',
      len: 21.5, crown: 7.5, root: 14.0,
      notes: ['Posible raíz distolingual adicional (radix entomolaris).', 'Raíz mesial con curvatura.'],
      access: 'Trapezoidal/rectangular, base hacia mesial'),
  7: _Base('Segundo molar', ToothClass.molar, '2 raíces, a veces fusionadas', '3 conductos; posible configuración en C',
      len: 20.0, crown: 7.0, root: 13.0,
      notes: ['La configuración en "C" requiere especial atención.'], access: 'Trapezoidal'),
  8: _Base('Tercer molar', ToothClass.molar, 'Variable, frecuentemente fusionadas', 'Variable',
      len: 18.0, crown: 7.0, root: 11.0, notes: ['Anatomía muy variable.'], access: 'Según anatomía'),
};

// Posiciones 1..5 de la dentición temporal.
const _primary = <int, _Base>{
  1: _Base('Incisivo central temporal', ToothClass.incisor, '1 raíz', '1 conducto'),
  2: _Base('Incisivo lateral temporal', ToothClass.incisor, '1 raíz', '1 conducto'),
  3: _Base('Canino temporal', ToothClass.canine, '1 raíz', '1 conducto'),
  4: _Base('Primer molar temporal', ToothClass.molar, 'Superior: 3 raíces; inferior: 2 raíces', 'Variable (3–4)',
      notes: ['Raíces divergentes que alojan al germen del premolar.']),
  5: _Base('Segundo molar temporal', ToothClass.molar, 'Superior: 3 raíces; inferior: 2 raíces', 'Variable (3–4)',
      notes: ['Raíces divergentes que alojan al germen del premolar.']),
};

ToothInfo _make(int fdi, _Base b) => ToothInfo(
      fdi: fdi,
      name: b.name,
      cls: b.cls,
      roots: b.roots,
      canals: b.canals,
      avgLengthMm: b.len,
      crownMm: b.crown,
      rootMm: b.root,
      notes: b.notes,
      accessOutline: b.access,
    );

/// Todas las piezas (32 permanentes + 20 temporales).
final List<ToothInfo> allTeeth = [
  for (final q in [1, 2]) for (var p = 1; p <= 8; p++) _make(q * 10 + p, _upperPerm[p]!),
  for (final q in [3, 4]) for (var p = 1; p <= 8; p++) _make(q * 10 + p, _lowerPerm[p]!),
  for (final q in [5, 6, 7, 8]) for (var p = 1; p <= 5; p++) _make(q * 10 + p, _primary[p]!),
];

final Map<int, ToothInfo> teethByFdi = {for (final t in allTeeth) t.fdi: t};

/// Orden visual del odontograma (vista del operador frente al paciente).
const permanentUpperRow = [18, 17, 16, 15, 14, 13, 12, 11, 21, 22, 23, 24, 25, 26, 27, 28];
const permanentLowerRow = [48, 47, 46, 45, 44, 43, 42, 41, 31, 32, 33, 34, 35, 36, 37, 38];
const primaryUpperRow = [55, 54, 53, 52, 51, 61, 62, 63, 64, 65];
const primaryLowerRow = [85, 84, 83, 82, 81, 71, 72, 73, 74, 75];

/// Valida un número FDI.
bool isValidFdi(int n) {
  final q = n ~/ 10, p = n % 10;
  if (q >= 1 && q <= 4) return p >= 1 && p <= 8;
  if (q >= 5 && q <= 8) return p >= 1 && p <= 5;
  return false;
}

const anatomyReferences = [
  "Nelson SJ. Wheeler's Dental Anatomy, Physiology and Occlusion. 11th ed. St. Louis: Elsevier; 2020.",
  'Vertucci FJ. Root canal anatomy of the human permanent teeth. Oral Surg Oral Med Oral Pathol. 1984;58(5):589-599.',
  'Krasner P, Rankow HJ. Anatomy of the pulp-chamber floor. J Endod. 2004;30(1):5-16.',
  'ISO 3950:2016. Dentistry — Designation system for teeth and areas of the oral cavity.',
];
