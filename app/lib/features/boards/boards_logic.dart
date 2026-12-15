import '../../core/db/entity_store.dart';
import '../../core/providers.dart';

/// Organizador visual: reúne documentos de la Biblioteca, notas de estudio e
/// imágenes en tableros de colores. Los documentos y las notas siguen siendo
/// de su módulo; aquí solo se guarda en su registro el tablero (`boardId`),
/// si están fijados (`pinned`) y un color opcional.
enum BoardKind { document, note, image }

const boardKindLabels = {BoardKind.document: 'Documentos', BoardKind.note: 'Notas', BoardKind.image: 'Imágenes'};

/// Colores de los tableros (cabecera y punto).
const boardColors = [0xFF2563EB, 0xFF0D9488, 0xFF7C3AED, 0xFFDB2777, 0xFFF59E0B, 0xFF10B981, 0xFFEF4444, 0xFF64748B];

/// Colores pastel de notas e imágenes (texto oscuro encima en ambos modos).
const cardColors = [0xFFFDE68A, 0xFFBFDBFE, 0xFFBBF7D0, 0xFFFBCFE8, 0xFFDDD6FE, 0xFFFED7AA];

const _noteKindLabels = {'summary': 'Resumen', 'map': 'Mapa conceptual', 'open': 'Pregunta abierta'};

class BoardItem {
  BoardItem(this.doc, this.kind);
  final Doc doc;
  final BoardKind kind;

  String get id => doc.id;
  Map<String, dynamic> get data => doc.data;

  String get title {
    final t = switch (kind) {
      BoardKind.document => data['name'],
      BoardKind.note => data['title'],
      BoardKind.image => (data['title'] ?? '').toString().trim().isEmpty ? data['name'] : data['title'],
    };
    final s = '${t ?? ''}'.trim();
    return s.isEmpty ? 'Sin título' : s;
  }

  /// Texto corto para la tarjeta.
  String get preview {
    final raw = switch (kind) {
      BoardKind.document => data['text'],
      BoardKind.note => data['body'],
      BoardKind.image => data['caption'],
    };
    final s = '${raw ?? ''}'.replaceAll(RegExp(r'\s+'), ' ').trim();
    return s.length > 220 ? '${s.substring(0, 220)}…' : s;
  }

  String get typeLabel => switch (kind) {
        BoardKind.document => extensionOf('${data['name']}').toUpperCase(),
        BoardKind.note => _noteKindLabels['${data['kind']}'] ?? 'Nota',
        BoardKind.image => 'Imagen',
      };

  String? get boardId {
    final b = data['boardId'];
    return b is String && b.isNotEmpty ? b : null;
  }

  bool get pinned => data['pinned'] == true;
  int? get color => data['color'] is num ? (data['color'] as num).toInt() : null;
  String? get blobId => data['blobId'] is String ? data['blobId'] as String : null;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return [title, preview, typeLabel, data['caption'] ?? ''].any((s) => '$s'.toLowerCase().contains(q));
  }
}

String extensionOf(String name) {
  final i = name.lastIndexOf('.');
  return i < 0 || i == name.length - 1 ? 'doc' : name.substring(i + 1).toLowerCase();
}

/// Une los tres orígenes en una sola lista de tarjetas.
List<BoardItem> collectItems({List<Doc> documents = const [], List<Doc> notes = const [], List<Doc> images = const []}) => [
      for (final d in documents) BoardItem(d, BoardKind.document),
      for (final d in notes) BoardItem(d, BoardKind.note),
      for (final d in images) BoardItem(d, BoardKind.image),
    ];

List<BoardItem> filterItems(List<BoardItem> items, {BoardKind? kind, String query = ''}) =>
    items.where((i) => (kind == null || i.kind == kind) && i.matches(query)).toList();

/// Fijadas primero; después lo más reciente.
List<BoardItem> sortItems(Iterable<BoardItem> items) {
  final list = items.toList();
  list.sort((a, b) {
    if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
    return b.doc.updatedAt.compareTo(a.doc.updatedAt);
  });
  return list;
}

/// Tarjetas de un tablero. Con [boardId] null devuelve la bandeja: lo que no
/// tiene tablero o apunta a uno que ya no existe.
List<BoardItem> itemsOf(List<BoardItem> items, String? boardId, Set<String> boardIds) => sortItems(items.where((i) {
      final b = i.boardId;
      if (boardId == null) return b == null || !boardIds.contains(b);
      return b == boardId;
    }));

/// Tableros ordenados por su campo `order` (y por fecha si empatan).
List<Doc> sortBoards(List<Doc> boards) {
  final list = boards.toList();
  list.sort((a, b) {
    final oa = (a.data['order'] as num?)?.toDouble() ?? 0, ob = (b.data['order'] as num?)?.toDouble() ?? 0;
    if (oa != ob) return oa.compareTo(ob);
    return a.createdAt.compareTo(b.createdAt);
  });
  return list;
}

/// Datos de una tarjeta movida a [boardId] (null = bandeja).
Map<String, dynamic> withBoard(Map<String, dynamic> data, String? boardId) {
  final out = {...data};
  if (boardId == null) {
    out.remove('boardId');
  } else {
    out['boardId'] = boardId;
  }
  return out;
}

/// Tipo de registro de cada clase de tarjeta.
String typeOf(BoardKind kind) => switch (kind) {
      BoardKind.document => T.document,
      BoardKind.note => T.studyNote,
      BoardKind.image => T.boardImage,
    };

/// Mueve una tarjeta de tablero.
Future<void> moveItem(EntityStore store, BoardItem item, String? boardId) =>
    store.put(typeOf(item.kind), withBoard(item.data, boardId), id: item.id);

Future<void> setItemField(EntityStore store, BoardItem item, String key, Object? value) {
  final data = {...item.data};
  if (value == null) {
    data.remove(key);
  } else {
    data[key] = value;
  }
  return store.put(typeOf(item.kind), data, id: item.id);
}

/// Borra un tablero y devuelve sus tarjetas a la bandeja.
Future<void> deleteBoard(EntityStore store, Doc board, List<BoardItem> items) async {
  for (final i in items.where((i) => i.boardId == board.id)) {
    await moveItem(store, i, null);
  }
  await store.delete(board.id);
}
