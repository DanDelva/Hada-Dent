import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Superficies: V vestibular, L lingual/palatina, M mesial, D distal,
/// O oclusal (posteriores) / incisal (anteriores).
const surfaces = ['V', 'L', 'M', 'D', 'O'];

String surfaceName(String s, {required bool posterior, required bool upper}) => switch (s) {
      'V' => 'Vestibular',
      'L' => upper ? 'Palatina' : 'Lingual',
      'M' => 'Mesial',
      'D' => 'Distal',
      _ => posterior ? 'Oclusal' : 'Incisal',
    };

class Condition {
  const Condition(this.id, this.label, this.color, {this.whole = false});
  final String id;
  final String label;
  final Color color;

  /// Condición de toda la pieza (no de una superficie).
  final bool whole;
}

const surfaceConditions = [
  Condition('caries', 'Caries', HadaColors.red),
  Condition('restoration', 'Restauración', HadaColors.blue),
  Condition('sealant', 'Sellador', HadaColors.green),
  Condition('fracture', 'Fractura', HadaColors.amber),
  Condition('defective', 'Restauración defectuosa', HadaColors.violet),
];

const wholeConditions = [
  Condition('missing', 'Ausente', Color(0xFF64748B), whole: true),
  Condition('extraction', 'Extracción indicada', HadaColors.red, whole: true),
  Condition('endo', 'Tratamiento de conductos', HadaColors.pink, whole: true),
  Condition('endo_indicated', 'Endodoncia indicada', HadaColors.amber, whole: true),
  Condition('crown', 'Corona', HadaColors.blue, whole: true),
  Condition('implant', 'Implante', HadaColors.teal, whole: true),
  Condition('erupting', 'En erupción', HadaColors.green, whole: true),
];

Condition? conditionById(String? id) {
  if (id == null) return null;
  for (final c in [...surfaceConditions, ...wholeConditions]) {
    if (c.id == id) return c;
  }
  return null;
}

/// Estado inmutable de un odontograma (serializable a JSON).
class OdontogramState {
  OdontogramState(this.teeth);
  final Map<String, Map<String, dynamic>> teeth;

  factory OdontogramState.fromJson(Object? j) {
    final m = <String, Map<String, dynamic>>{};
    if (j is Map) {
      j.forEach((k, v) => m['$k'] = Map<String, dynamic>.from(v as Map));
    }
    return OdontogramState(m);
  }

  Map<String, dynamic> toJson() => teeth;

  Map<String, String> surfacesOf(int fdi) =>
      ((teeth['$fdi']?['surfaces'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v'));
  String? wholeOf(int fdi) => teeth['$fdi']?['whole'] as String?;
  String notesOf(int fdi) => '${teeth['$fdi']?['notes'] ?? ''}';

  /// Aplica (o quita, si ya estaba) una condición en una superficie.
  OdontogramState toggleSurface(int fdi, String surface, String condition) {
    final t = Map<String, dynamic>.from(teeth['$fdi'] ?? {});
    final s = Map<String, dynamic>.from((t['surfaces'] as Map?) ?? {});
    if (s[surface] == condition) {
      s.remove(surface);
    } else {
      s[surface] = condition;
    }
    t['surfaces'] = s;
    return OdontogramState({...teeth, '$fdi': t});
  }

  OdontogramState setWhole(int fdi, String? condition) {
    final t = Map<String, dynamic>.from(teeth['$fdi'] ?? {});
    if (condition == null) {
      t.remove('whole');
    } else {
      t['whole'] = condition;
    }
    return OdontogramState({...teeth, '$fdi': t});
  }

  OdontogramState setNotes(int fdi, String notes) {
    final t = Map<String, dynamic>.from(teeth['$fdi'] ?? {});
    t['notes'] = notes;
    return OdontogramState({...teeth, '$fdi': t});
  }

  /// Resumen de hallazgos legible (para reportes).
  List<String> findings() {
    final out = <String>[];
    final keys = teeth.keys.toList()..sort();
    for (final k in keys) {
      final t = teeth[k]!;
      final parts = <String>[];
      final w = conditionById(t['whole'] as String?);
      if (w != null) parts.add(w.label);
      final s = ((t['surfaces'] as Map?) ?? {});
      final byCond = <String, List<String>>{};
      s.forEach((surf, c) => byCond.putIfAbsent('$c', () => []).add('$surf'));
      byCond.forEach((c, list) => parts.add('${conditionById(c)?.label ?? c} (${list.join('')})'));
      if ('${t['notes'] ?? ''}'.isNotEmpty) parts.add('nota: ${t['notes']}');
      if (parts.isNotEmpty) out.add('$k: ${parts.join(', ')}');
    }
    return out;
  }
}

/// Determina la superficie tocada dentro del cuadro de una pieza.
/// [mesialRight]: true si la cara mesial se dibuja a la derecha (cuadrantes
/// derechos del paciente, que se ven a la izquierda del operador).
/// En la arcada superior la cara vestibular se dibuja arriba; en la
/// inferior, abajo (ambas hacia "afuera" del gráfico).
String surfaceAt(Offset local, Size size, {required bool mesialRight, bool upper = true}) {
  final c = Offset(size.width / 2, size.height / 2);
  final d = local - c;
  final inner = size.width * 0.22;
  if (d.dx.abs() <= inner && d.dy.abs() <= inner) return 'O';
  if (d.dy.abs() >= d.dx.abs()) return (d.dy < 0) == upper ? 'V' : 'L';
  final right = d.dx > 0;
  return right == mesialRight ? 'M' : 'D';
}
