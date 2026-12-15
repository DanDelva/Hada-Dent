import '../../features/biosafety/biosafety_screen.dart' show biosafetyGuides;
import '../../features/checklists/templates.dart';
import '../../features/endolimpro/protocols.dart';
import '../../features/simulations/scenarios.dart';
import '../../features/study/bank.dart';
import '../db/entity_store.dart';
import '../providers.dart';
import 'teeth.dart';

/// Resultado de búsqueda local (sin red ni IA).
class SearchHit {
  SearchHit({required this.kind, required this.title, required this.snippet, required this.route, required this.score, this.source = ''});
  final String kind;
  final String title;
  final String snippet;
  final String route;
  final double score;

  /// Referencia bibliográfica del contenido, si existe.
  final String source;
}

const _accents = {'á': 'a', 'é': 'e', 'í': 'i', 'ó': 'o', 'ú': 'u', 'ü': 'u', 'ñ': 'n'};

/// Minúsculas y sin acentos para comparar.
String normalize(String s) {
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    b.write(_accents[ch] ?? ch);
  }
  return b.toString();
}

const _stop = {
  'el', 'la', 'los', 'las', 'de', 'del', 'y', 'o', 'en', 'un', 'una', 'que', 'por', 'para', 'con', 'se', 'es', 'al',
  'lo', 'como', 'cual', 'cuales', 'cuantos', 'cuantas', 'mi', 'me', 'su', 'sus', 'a', 'e', 'son', 'hay',
};

List<String> terms(String q) =>
    normalize(q).split(RegExp(r'[^a-z0-9]+')).where((w) => w.length > 1 && !_stop.contains(w)).toList();

/// Puntuación simple: fracción de términos presentes, con bonus por título.
double scoreText(List<String> qTerms, String title, String body) {
  if (qTerms.isEmpty) return 0;
  final t = normalize(title), b = normalize(body);
  var hits = 0.0;
  for (final w in qTerms) {
    if (t.contains(w)) {
      hits += 1.5;
    } else if (b.contains(w)) {
      hits += 1;
    }
  }
  return hits / qTerms.length;
}

String snippetFor(String body, List<String> qTerms, {int len = 180}) {
  final n = normalize(body);
  var idx = -1;
  for (final w in qTerms) {
    idx = n.indexOf(w);
    if (idx >= 0) break;
  }
  if (idx < 0 || body.length <= len) return body.length <= len ? body : '${body.substring(0, len)}…';
  final start = (idx - 50).clamp(0, body.length);
  final end = (start + len).clamp(0, body.length);
  return '${start > 0 ? '…' : ''}${body.substring(start, end)}${end < body.length ? '…' : ''}';
}

/// Busca en el contenido educativo incluido en la app.
List<SearchHit> searchContent(String query, {double minScore = 0.5}) {
  final q = terms(query);
  if (q.isEmpty) return [];
  final out = <SearchHit>[];
  void add(String kind, String title, String body, String route, {String source = ''}) {
    final s = scoreText(q, title, body);
    if (s >= minScore) out.add(SearchHit(kind: kind, title: title, snippet: snippetFor(body, q), route: route, score: s, source: source));
  }

  for (final p in endoProtocols) {
    add('Protocolo', p.title, '${p.objective} ${p.explanation} ${p.instruments.join(', ')} ${p.materials.join(', ')}', '/learn/endo/protocol/${p.id}',
        source: p.references.isEmpty ? '' : p.references.first);
    for (final st in p.steps) {
      add('Paso · ${p.title}', st.title, '${st.detail} ${st.checklist.join('. ')}', '/learn/endo/protocol/${p.id}',
          source: p.references.isEmpty ? '' : p.references.first);
    }
    if (p.commonErrors.isNotEmpty) add('Errores comunes · ${p.title}', 'Errores comunes en ${p.title}', p.commonErrors.join('. '), '/learn/endo/protocol/${p.id}');
  }
  for (final t in allTeeth) {
    add('Diente', '${t.fdi} · ${t.name}', 'Raíces: ${t.roots}. Conductos: ${t.canals}. ${t.notes.join(' ')} ${t.accessOutline}', '/learn/anatomy/${t.fdi}',
        source: anatomyReferences.isEmpty ? '' : anatomyReferences.first);
  }
  for (final qn in questionBank) {
    add('Pregunta · ${qn.topic}', qn.prompt, '${qn.options[qn.answer]}. ${qn.explanation}', '/learn/study/quiz?topic=${Uri.encodeComponent(qn.topic)}',
        source: qn.source);
  }
  for (final g in biosafetyGuides) {
    add('Bioseguridad', g.$1, g.$3.join(' '), '/clinic/biosafety', source: biosafetyReferences.isEmpty ? '' : biosafetyReferences.first);
  }
  for (final c in checklistTemplates) {
    add('Checklist', c.title, c.allItems.map((k) => k.split('::').last).join('. '), '/clinic/checklists');
  }
  for (final s in scenarios) {
    add('Simulación', s.title, '${s.description} ${s.objectives.join(' ')}', '/learn/simulations');
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  return out;
}

/// Título visible de un documento del usuario según su tipo.
String docTitle(Doc d) {
  final m = d.data;
  return '${m['title'] ?? m['name'] ?? m['description'] ?? m['code'] ?? m['front'] ?? m['label'] ?? m['borrower'] ?? d.type}';
}

const searchableTypes = <String, (String, String)>{
  T.task: ('Pendiente', '/organizer?tab=1'),
  T.subject: ('Materia', '/organizer?tab=3'),
  T.instrument: ('Instrumento', '/clinic/instruments'),
  T.material: ('Material', '/clinic/materials'),
  T.purchase: ('Compra', '/clinic/materials?tab=1'),
  T.materialList: ('Lista de materiales', '/clinic/materials?tab=3'),
  T.flashcard: ('Flashcard', '/learn/study'),
  T.studyNote: ('Nota', '/learn/study'),
  T.clinicalRecord: ('Expediente', '/clinic/records'),
  T.radiograph: ('Radiografía', '/clinic/radiology'),
  T.portfolio: ('Portafolio', '/clinic/portfolio'),
  T.document: ('Documento', '/learn/library'),
  T.boardImage: ('Imagen', '/learn/boards'),
  T.board: ('Tablero', '/learn/boards'),
  T.odontogram: ('Odontograma', '/clinic/odontogram'),
};

/// Busca en los datos del usuario (documentos locales).
List<SearchHit> searchDocs(String query, List<Doc> docs) {
  final q = terms(query);
  if (q.isEmpty) return [];
  final out = <SearchHit>[];
  for (final d in docs) {
    final meta = searchableTypes[d.type];
    if (meta == null) continue;
    final title = docTitle(d);
    final body = d.data.values.whereType<String>().where((v) => v.length < 4000).join(' ');
    final s = scoreText(q, title, body);
    if (s < 0.5) continue;
    var route = meta.$2;
    if (d.type == T.clinicalRecord) route = '/clinic/records/${d.id}';
    if (d.type == T.radiograph) route = '/clinic/radiology/${d.id}';
    if (d.type == T.odontogram) route = '/clinic/odontogram/${d.id}';
    out.add(SearchHit(kind: meta.$1, title: title, snippet: snippetFor(body, q), route: route, score: s + 0.1));
  }
  out.sort((a, b) => b.score.compareTo(a.score));
  return out;
}
