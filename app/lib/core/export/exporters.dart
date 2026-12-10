import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart';
import 'package:excel/excel.dart' as xl;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Tabla genérica exportable a CSV, Excel y PDF.
class ExportTable {
  ExportTable({required this.title, required this.headers, required this.rows, this.subtitle});
  final String title;
  final String? subtitle;
  final List<String> headers;
  final List<List<Object?>> rows;
}

String _cell(Object? v) => v == null ? '' : '$v';

/// CSV compatible con Excel (BOM UTF-8 y separador ';').
Uint8List toCsv(ExportTable t) {
  final s = Csv.excel().encode([t.headers, ...t.rows.map((r) => r.map(_cell).toList())]);
  return Uint8List.fromList(utf8.encode(s));
}

Uint8List toXlsx(List<ExportTable> tables) {
  final book = xl.Excel.createExcel();
  final defaultSheet = book.getDefaultSheet();
  for (final t in tables) {
    final name = t.title.length > 30 ? t.title.substring(0, 30) : t.title;
    final sheet = book[name];
    sheet.appendRow([for (final h in t.headers) xl.TextCellValue(h)]);
    for (final r in t.rows) {
      sheet.appendRow([
        for (final c in r)
          c is int
              ? xl.IntCellValue(c)
              : c is double
                  ? xl.DoubleCellValue(c)
                  : xl.TextCellValue(_cell(c)),
      ]);
    }
  }
  if (defaultSheet != null && !tables.any((t) => t.title == defaultSheet)) book.delete(defaultSheet);
  return Uint8List.fromList(book.encode()!);
}

Future<Uint8List> toPdf(List<ExportTable> tables, {required String docTitle, String? author}) async {
  final doc = pw.Document(title: docTitle, author: author ?? 'HaDa Dent', creator: 'HaDa Dent');
  final blue = PdfColor.fromInt(0xFF2563EB);
  doc.addPage(pw.MultiPage(
    pageFormat: PdfPageFormat.a4,
    margin: const pw.EdgeInsets.all(32),
    header: (c) => pw.Container(
      padding: const pw.EdgeInsets.only(bottom: 8),
      decoration: pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: blue, width: 2))),
      child: pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
        pw.Text('HaDa Dent', style: pw.TextStyle(color: blue, fontWeight: pw.FontWeight.bold)),
        pw.Text(docTitle, style: const pw.TextStyle(fontSize: 10)),
      ]),
    ),
    footer: (c) => pw.Align(
      alignment: pw.Alignment.centerRight,
      child: pw.Text('Página ${c.pageNumber} de ${c.pagesCount} · Generado ${DateTime.now().toLocal().toString().substring(0, 16)}',
          style: const pw.TextStyle(fontSize: 8)),
    ),
    build: (c) => [
      for (final t in tables) ...[
        pw.SizedBox(height: 12),
        pw.Text(t.title, style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold)),
        if (t.subtitle != null) pw.Text(t.subtitle!, style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 6),
        if (t.rows.isEmpty)
          pw.Text('Sin registros.', style: const pw.TextStyle(fontSize: 10))
        else
          pw.TableHelper.fromTextArray(
            headers: t.headers,
            data: [for (final r in t.rows) r.map(_cell).toList()],
            headerStyle: pw.TextStyle(color: PdfColors.white, fontWeight: pw.FontWeight.bold, fontSize: 9),
            headerDecoration: pw.BoxDecoration(color: blue),
            cellStyle: const pw.TextStyle(fontSize: 8.5),
            cellAlignment: pw.Alignment.centerLeft,
            oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF1F5F9)),
          ),
      ],
    ],
  ));
  return doc.save();
}
