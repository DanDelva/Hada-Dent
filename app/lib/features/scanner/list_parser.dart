/// Analizador de listas de materiales (texto de OCR o pegado).
///
/// Reconoce líneas como:
///   "2 cajas de guantes de nitrilo talla M"
///   "- Resina A2 (1 jeringa)"
///   "Limas K #15-40 x2"
///   "Hipoclorito de sodio 5.25% 1 L"
///   "Materia: Endodoncia I"
library;

import '../materials/materials_logic.dart';

class ParsedItem {
  ParsedItem({required this.name, this.qty = 1, this.unit = 'pza', this.category = 'Otro', this.presentation = ''});
  String name;
  double qty;
  String unit;
  String category;
  String presentation;

  Map<String, dynamic> toListItem() => {'name': name, 'qty': qty, 'unit': unit, 'category': category, 'presentation': presentation, 'have': false};
}

class ParsedList {
  ParsedList({required this.items, this.subject = '', this.title = ''});
  final List<ParsedItem> items;
  final String subject;
  final String title;
}

const _unitWords = <String, String>{
  'caja': 'caja', 'cajas': 'caja',
  'paquete': 'paquete', 'paquetes': 'paquete', 'paq': 'paquete', 'pqt': 'paquete', 'bolsa': 'paquete', 'bolsas': 'paquete',
  'jeringa': 'jeringa', 'jeringas': 'jeringa',
  'frasco': 'frasco', 'frascos': 'frasco', 'botella': 'frasco', 'botellas': 'frasco',
  'kit': 'kit', 'kits': 'kit', 'juego': 'kit', 'juegos': 'kit',
  'pieza': 'pza', 'piezas': 'pza', 'pza': 'pza', 'pzas': 'pza', 'pz': 'pza', 'unidad': 'pza', 'unidades': 'pza',
};

const _categoryHints = <String, List<String>>{
  'Endodoncia': ['lima', 'limas', 'gutapercha', 'cono', 'conos', 'papel', 'hipoclorito', 'edta', 'sellador', 'tiranervios', 'lentulo', 'endo'],
  'Restaurador': ['resina', 'adhesivo', 'ionomero', 'ionómero', 'amalgama', 'acido', 'ácido', 'grabador', 'matriz', 'cuña', 'cuñas', 'composite', 'bond'],
  'Bioseguridad': ['guante', 'guantes', 'cubrebocas', 'mascarilla', 'careta', 'lentes', 'bata', 'gorro', 'campo', 'campos', 'desinfectante', 'bolsa de esterilizar', 'esterilizacion', 'esterilización'],
  'Impresión': ['alginato', 'silicona', 'cubeta', 'cubetas', 'yeso', 'polivinil'],
  'Consumible': ['algodon', 'algodón', 'gasa', 'gasas', 'eyector', 'eyectores', 'rollos', 'torundas', 'babero', 'baberos', 'vaso', 'vasos', 'aguja', 'agujas', 'anestesia', 'anestésico', 'carpule'],
  'Instrumental': ['espejo', 'explorador', 'pinza', 'pinzas', 'excavador', 'cucharilla', 'porta', 'grapa', 'grapas', 'arco', 'perforadora', 'fresa', 'fresas', 'turbina', 'contraangulo', 'contraángulo'],
  'Laboratorio': ['cera', 'mechero', 'loseta', 'espatula', 'espátula', 'taza', 'acrilico', 'acrílico', 'monomero', 'monómero'],
};

String guessCategory(String name) {
  final n = name.toLowerCase();
  for (final e in _categoryHints.entries) {
    for (final w in e.value) {
      if (RegExp('(^|[^a-záéíóúñ])${RegExp.escape(w)}([^a-záéíóúñ]|\$)').hasMatch(n)) {
        return materialCategories.contains(e.key) ? e.key : 'Otro';
      }
    }
  }
  return 'Otro';
}

final _bullet = RegExp(r'^\s*(?:[-•*·▪►>]|\d{1,2}[.)]\s|[a-z][.)]\s|\[\s?[xX ]?\s?\])\s*');
final _subjectRe = RegExp(r'^\s*(materia|asignatura|curso|cl[ií]nica|pr[aá]ctica)\s*[:\-]\s*(.+)$', caseSensitive: false);
final _leadingQty = RegExp(r'^(\d+(?:[.,]\d+)?)\s*(?:x\s*)?([a-záéíóúñ.]+)?\s*(?:de\s+)?(.*)$', caseSensitive: false);
final _trailingQty = RegExp(r'^(.*?)[\s,(]+(?:x\s*)?(\d+(?:[.,]\d+)?)\s*([a-záéíóúñ.]+)?\)?\s*$', caseSensitive: false);
final _paren = RegExp(r'\(([^)]*)\)');

/// Convierte texto libre en una lista estructurada y editable.
ParsedList parseMaterialList(String text) {
  final items = <ParsedItem>[];
  var subject = '';
  var title = '';
  for (var raw in text.split(RegExp(r'\r?\n'))) {
    raw = raw.replaceAll('\t', ' ').trim();
    if (raw.isEmpty) continue;
    final sm = _subjectRe.firstMatch(raw);
    if (sm != null) {
      final key = sm.group(1)!.toLowerCase();
      if (key.startsWith('pr')) {
        title = sm.group(2)!.trim();
      } else {
        subject = sm.group(2)!.trim();
      }
      continue;
    }
    var line = raw.replaceFirst(_bullet, '').trim();
    if (line.length < 3) continue;
    // Encabezados típicos ("Lista de materiales", "Material:") se omiten.
    if (RegExp(r'^(lista de )?materiales?\s*:?\s*$', caseSensitive: false).hasMatch(line)) continue;
    if (title.isEmpty && line.endsWith(':') && items.isEmpty) {
      title = line.substring(0, line.length - 1).trim();
      continue;
    }

    var qty = 1.0;
    var unit = 'pza';
    var presentation = '';

    final par = _paren.firstMatch(line);
    if (par != null) {
      final inner = par.group(1)!.trim();
      final m = RegExp(r'^(\d+(?:[.,]\d+)?)\s*([a-záéíóúñ.]+)?$', caseSensitive: false).firstMatch(inner);
      if (m != null) {
        qty = double.parse(m.group(1)!.replaceAll(',', '.'));
        unit = _unitWords[(m.group(2) ?? '').toLowerCase().replaceAll('.', '')] ?? unit;
        line = line.replaceFirst(par.group(0)!, '').trim();
      } else {
        presentation = inner;
        line = line.replaceFirst(par.group(0)!, '').trim();
      }
    }

    final lead = _leadingQty.firstMatch(line);
    if (lead != null && '${lead.group(2) ?? ''}${lead.group(3) ?? ''}'.trim().isNotEmpty && !_isSpec(line)) {
      qty = double.parse(lead.group(1)!.replaceAll(',', '.'));
      final u = (lead.group(2) ?? '').toLowerCase().replaceAll('.', '');
      if (_unitWords.containsKey(u)) {
        unit = _unitWords[u]!;
        line = lead.group(3)!.trim();
      } else {
        line = '${lead.group(2) ?? ''} ${lead.group(3)}'.trim();
      }
    } else {
      final tr = _trailingQty.firstMatch(line);
      if (tr != null) {
        final u = (tr.group(3) ?? '').toLowerCase().replaceAll('.', '');
        final hasX = RegExp(r'x\s*\d+(?:[.,]\d+)?\s*[a-záéíóúñ.]*\)?\s*$', caseSensitive: false).hasMatch(line);
        if (_unitWords.containsKey(u) || hasX) {
          qty = double.parse(tr.group(2)!.replaceAll(',', '.'));
          if (_unitWords.containsKey(u)) unit = _unitWords[u]!;
          line = tr.group(1)!.trim();
        }
      }
    }
    line = line.replaceAll(RegExp(r'\s{2,}'), ' ').replaceAll(RegExp(r'[,;:.\-]+$'), '').trim();
    if (line.isEmpty) continue;
    final name = line[0].toUpperCase() + line.substring(1);
    items.add(ParsedItem(name: name, qty: qty <= 0 ? 1 : qty, unit: unit, category: guessCategory(name), presentation: presentation));
  }
  return ParsedList(items: items, subject: subject, title: title);
}

/// Evita tomar como cantidad números que son especificación o contenido
/// (p. ej. "5.25 %", "25 mm", "500 ml", "450 g").
bool _isSpec(String line) => RegExp(r'^\d+(?:[.,]\d+)?\s*(%|mm\b|ml\b|g\b|gr\b|l\b|lt\b|#)', caseSensitive: false).hasMatch(line);
