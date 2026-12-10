import '../../core/db/entity_store.dart';
import '../../core/widgets/common.dart';

const materialCategories = ['Consumible', 'Restaurador', 'Endodoncia', 'Impresión', 'Bioseguridad', 'Laboratorio', 'Instrumental', 'Libros', 'Otro'];
const materialUnits = ['pza', 'caja', 'paquete', 'jeringa', 'frasco', 'ml', 'g', 'kit'];

class MaterialItem {
  MaterialItem(this.doc);
  final Doc doc;
  String get id => doc.id;
  String get name => '${doc.data['name'] ?? ''}';
  String get category => '${doc.data['category'] ?? 'Otro'}';
  String get unit => '${doc.data['unit'] ?? 'pza'}';
  double get stock => toDouble(doc.data['stock']);
  double get minStock => toDouble(doc.data['minStock']);
  double get unitCost => toDouble(doc.data['unitCost']);
  String? get subjectId => doc.data['subjectId'] as String?;
  List<Map<String, dynamic>> get usage =>
      ((doc.data['usage'] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();
  bool get low => minStock > 0 && stock <= minStock;
  bool get out => stock <= 0;
  double get totalUsed => usage.fold(0.0, (a, u) => a + toDouble(u['qty']));
}

class Purchase {
  Purchase(this.doc);
  final Doc doc;
  String get id => doc.id;
  String get description => '${doc.data['description'] ?? ''}';
  String? get materialId => doc.data['materialId'] as String?;
  String? get subjectId => doc.data['subjectId'] as String?;
  String get category => '${doc.data['category'] ?? 'Otro'}';
  double get quantity => toDouble(doc.data['quantity'] ?? 1);
  double get amount => toDouble(doc.data['amount']);
  DateTime get date => parseDate(doc.data['date']) ?? doc.createdAt;
  String get store => '${doc.data['store'] ?? ''}';
}

String monthKey(DateTime d) => '${d.toLocal().year}-${two(d.toLocal().month)}';

/// Total gastado por mes (clave yyyy-MM), ordenado cronológicamente.
Map<String, double> monthlyTotals(List<Purchase> ps) {
  final m = <String, double>{};
  for (final p in ps) {
    m[monthKey(p.date)] = (m[monthKey(p.date)] ?? 0) + p.amount;
  }
  final keys = m.keys.toList()..sort();
  return {for (final k in keys) k: m[k]!};
}

Map<String, double> totalsBy(List<Purchase> ps, String Function(Purchase p) key) {
  final m = <String, double>{};
  for (final p in ps) {
    final k = key(p);
    m[k] = (m[k] ?? 0) + p.amount;
  }
  final entries = m.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  return Map.fromEntries(entries);
}

double spentInMonth(List<Purchase> ps, DateTime month) =>
    ps.where((p) => monthKey(p.date) == monthKey(month)).fold(0.0, (a, p) => a + p.amount);

/// Comparación con el mes anterior: (actual, anterior, variación %).
({double current, double previous, double? change}) compareWithPreviousMonth(List<Purchase> ps, DateTime now) {
  final cur = spentInMonth(ps, now);
  final prev = spentInMonth(ps, DateTime(now.year, now.month - 1, 15));
  return (current: cur, previous: prev, change: prev == 0 ? null : (cur - prev) / prev * 100);
}

/// Costo estimado de una lista de materiales (por práctica).
double listCost(List<Map<String, dynamic>> items) =>
    items.fold(0.0, (a, i) => a + toDouble(i['qty'] ?? 1) * toDouble(i['price']));

/// Materiales faltantes de una lista frente al inventario.
List<String> missingFromInventory(List<Map<String, dynamic>> items, List<MaterialItem> inventory) {
  final missing = <String>[];
  for (final i in items) {
    if (i['have'] == true) continue;
    final name = '${i['name']}'.toLowerCase().trim();
    final match = inventory.where((m) => m.name.toLowerCase().trim() == name).firstOrNull;
    if (match == null || match.stock < toDouble(i['qty'] ?? 1)) missing.add('${i['name']}');
  }
  return missing;
}
