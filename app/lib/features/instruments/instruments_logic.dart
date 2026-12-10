import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/widgets/common.dart';

const instrumentCategories = [
  'Diagnóstico',
  'Operatoria',
  'Endodoncia',
  'Periodoncia',
  'Cirugía',
  'Prótesis',
  'Ortodoncia',
  'Aislamiento',
  'Rotatorio',
  'Otro',
];

const instrumentConditions = {'good': 'Buen estado', 'worn': 'Desgastado', 'damaged': 'Dañado'};
const instrumentStatuses = {'available': 'Disponible', 'loaned': 'Prestado', 'maintenance': 'Mantenimiento', 'lost': 'Perdido'};

class Instrument {
  Instrument(this.doc);
  final Doc doc;
  String get id => doc.id;
  String get name => '${doc.data['name'] ?? ''}';
  String get category => '${doc.data['category'] ?? 'Otro'}';
  int get quantity => toInt(doc.data['quantity'] ?? 1);
  double get price => toDouble(doc.data['price']);
  String get condition => '${doc.data['condition'] ?? 'good'}';
  String get status => '${doc.data['status'] ?? 'available'}';
  String? get photo => doc.data['photo'] as String?;
  DateTime? get acquiredAt => parseDate(doc.data['acquiredAt']);
  DateTime? get nextMaintenance => parseDate(doc.data['nextMaintenance']);
  String get notes => '${doc.data['notes'] ?? ''}';
  List<Map<String, dynamic>> get history =>
      ((doc.data['history'] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
}

class Loan {
  Loan(this.doc);
  final Doc doc;
  String get id => doc.id;
  String get instrumentId => '${doc.data['instrumentId']}';
  String get borrower => '${doc.data['borrower'] ?? ''}';
  int get quantity => toInt(doc.data['quantity'] ?? 1);
  DateTime? get loanedAt => parseDate(doc.data['loanedAt']);
  DateTime? get dueAt => parseDate(doc.data['dueAt']);
  DateTime? get returnedAt => parseDate(doc.data['returnedAt']);
  bool get active => returnedAt == null;
}

/// Semáforo del préstamo: verde a tiempo, amarillo vence en ≤ 2 días,
/// rojo vencido.
Signal loanSignal(Loan l, {DateTime? now}) {
  final n = now ?? DateTime.now();
  if (!l.active) return Signal.green;
  if (l.dueAt == null) return Signal.green;
  if (l.dueAt!.isBefore(n)) return Signal.red;
  if (l.dueAt!.difference(n).inHours <= 48) return Signal.amber;
  return Signal.green;
}

/// Semáforo del instrumento según su estado y sus préstamos activos.
Signal instrumentSignal(Instrument i, List<Loan> loans, {DateTime? now}) {
  if (i.status == 'lost' || i.condition == 'damaged') return Signal.red;
  final mine = loans.where((l) => l.instrumentId == i.id && l.active).toList();
  if (mine.any((l) => loanSignal(l, now: now) == Signal.red)) return Signal.red;
  if (mine.any((l) => loanSignal(l, now: now) == Signal.amber)) return Signal.amber;
  final n = now ?? DateTime.now();
  if (i.nextMaintenance != null && i.nextMaintenance!.isBefore(n)) return Signal.amber;
  if (i.status == 'maintenance') return Signal.amber;
  return Signal.green;
}

/// Unidades disponibles descontando préstamos activos.
int availableUnits(Instrument i, List<Loan> loans) {
  if (i.status == 'lost') return 0;
  final out = loans.where((l) => l.instrumentId == i.id && l.active).fold<int>(0, (a, l) => a + l.quantity);
  return (i.quantity - out).clamp(0, 1 << 30);
}
