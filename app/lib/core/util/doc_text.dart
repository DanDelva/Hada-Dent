import 'dart:convert';

import 'package:archive/archive.dart';

/// Extracción de texto local (sin red) para búsqueda y respuestas locales.
///
/// - TXT/MD/CSV: decodificación UTF-8.
/// - DOCX: `word/document.xml` (párrafos `w:p`, texto `w:t`).
/// - PPTX: `ppt/slides/slideN.xml` (texto `a:t`), una sección por diapositiva.
/// - PDF: no se extrae en el dispositivo (no hay librería libre y portable
///   adecuada para todas las plataformas); el servidor lo hace con pypdf.
String? extractText(String fileName, List<int> bytes) {
  final ext = fileName.toLowerCase().split('.').last;
  try {
    switch (ext) {
      case 'txt' || 'md' || 'csv':
        return utf8.decode(bytes, allowMalformed: true);
      case 'docx':
        final zip = ZipDecoder().decodeBytes(bytes);
        final f = zip.findFile('word/document.xml');
        if (f == null) return null;
        final xml = utf8.decode(f.content as List<int>, allowMalformed: true);
        return xmlParagraphs(xml, paragraphTag: 'w:p', textTag: 'w:t');
      case 'pptx':
        final zip = ZipDecoder().decodeBytes(bytes);
        final slides = zip.files.where((f) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(f.name)).toList()
          ..sort((a, b) => _num(a.name).compareTo(_num(b.name)));
        final b = StringBuffer();
        for (final s in slides) {
          final xml = utf8.decode(s.content as List<int>, allowMalformed: true);
          b.writeln('Diapositiva ${_num(s.name)}');
          b.writeln(xmlParagraphs(xml, paragraphTag: 'a:p', textTag: 'a:t'));
          b.writeln();
        }
        return b.toString().trim();
      default:
        return null;
    }
  } catch (_) {
    return null;
  }
}

int _num(String name) => int.tryParse(RegExp(r'(\d+)\.xml$').firstMatch(name)?.group(1) ?? '') ?? 0;

/// Convierte XML de Office en texto plano: un párrafo por línea.
String xmlParagraphs(String xml, {required String paragraphTag, required String textTag}) {
  final paraRe = RegExp('<$paragraphTag[ >].*?</$paragraphTag>', dotAll: true);
  final textRe = RegExp('<$textTag(?: [^>]*)?>(.*?)</$textTag>', dotAll: true);
  final lines = <String>[];
  for (final p in paraRe.allMatches(xml)) {
    final t = textRe.allMatches(p.group(0)!).map((m) => _unescape(m.group(1)!)).join();
    if (t.trim().isNotEmpty) lines.add(t);
  }
  return lines.join('\n\n');
}

String _unescape(String s) => s
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>')
    .replaceAll('&quot;', '"')
    .replaceAll('&apos;', "'")
    .replaceAll('&amp;', '&');
