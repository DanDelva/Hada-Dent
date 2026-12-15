import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hada_dent/core/db/database.dart';
import 'package:hada_dent/core/db/entity_store.dart';
import 'package:hada_dent/core/providers.dart';
import 'package:hada_dent/features/boards/boards_logic.dart';

Doc _doc(String id, String type, Map<String, dynamic> data, {int minute = 0}) => Doc(
      id: id,
      type: type,
      data: data,
      createdAt: DateTime.utc(2026, 1, 1, 12, minute),
      updatedAt: DateTime.utc(2026, 1, 1, 12, minute),
    );

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;

  group('lógica del organizador visual', () {
    final docs = [_doc('d1', T.document, {'name': 'Endodoncia.pdf', 'text': 'Conductos radiculares', 'size': 2048}, minute: 1)];
    final notes = [
      _doc('n1', T.studyNote, {'kind': 'map', 'title': 'Pulpa', 'body': 'Odontoblastos', 'boardId': 'b1'}, minute: 2),
      _doc('n2', T.studyNote, {'kind': 'summary', 'title': 'Caries', 'body': '', 'boardId': 'borrado', 'pinned': true}, minute: 0),
    ];
    final images = [_doc('i1', T.boardImage, {'title': '', 'name': 'pizarron.jpg', 'caption': 'Clase de oclusión', 'boardId': 'b1'}, minute: 3)];
    final items = collectItems(documents: docs, notes: notes, images: images);

    test('reúne los tres orígenes con su tipo y título', () {
      expect(items.map((i) => i.kind), [BoardKind.document, BoardKind.note, BoardKind.note, BoardKind.image]);
      expect(items.first.typeLabel, 'PDF');
      expect(items[1].typeLabel, 'Mapa conceptual');
      expect(items.last.title, 'pizarron.jpg', reason: 'sin título usa el nombre del archivo');
    });

    test('filtra por tipo y por texto (título, contenido o descripción)', () {
      expect(filterItems(items, kind: BoardKind.note).length, 2);
      expect(filterItems(items, query: 'conductos').single.id, 'd1');
      expect(filterItems(items, query: 'OCLUSIÓN').single.id, 'i1');
      expect(filterItems(items, kind: BoardKind.image, query: 'pulpa'), isEmpty);
    });

    test('la bandeja incluye lo que apunta a tableros borrados; las fijadas van primero', () {
      final tray = itemsOf(items, null, {'b1'});
      expect(tray.map((i) => i.id), ['n2', 'd1']);
      expect(itemsOf(items, 'b1', {'b1'}).map((i) => i.id), ['i1', 'n1'], reason: 'lo más reciente primero');
    });

    test('ordena tableros por su campo order', () {
      final boards = [_doc('a', T.board, {'order': 2}), _doc('b', T.board, {'order': 0}), _doc('c', T.board, {})];
      expect(sortBoards(boards).map((b) => b.id), ['b', 'c', 'a']);
    });

    test('withBoard agrega o quita el tablero sin tocar lo demás', () {
      expect(withBoard({'title': 'x', 'boardId': 'b1'}, null), {'title': 'x'});
      expect(withBoard({'title': 'x'}, 'b2'), {'title': 'x', 'boardId': 'b2'});
      expect(extensionOf('apuntes'), 'doc');
      expect(extensionOf('Clase.PPTX'), 'pptx');
    });
  });

  group('cambios guardados', () {
    late AppDatabase db;
    late EntityStore store;
    setUp(() {
      db = AppDatabase(NativeDatabase.memory());
      store = EntityStore(db, deviceId: 'dev-a');
    });
    tearDown(() => db.close());

    test('mover conserva los datos de la nota y borrar un tablero devuelve sus tarjetas a la bandeja', () async {
      final board = await store.put(T.board, {'name': 'Parcial 2', 'order': 0});
      final note = await store.put(T.studyNote, {'kind': 'summary', 'title': 'Caries', 'body': 'Desmineralización', 'color': cardColors[2]});
      await moveItem(store, BoardItem(note, BoardKind.note), board.id);
      var saved = (await store.get(note.id))!;
      expect(saved.data['boardId'], board.id);
      expect(saved.data['body'], 'Desmineralización');
      expect(saved.data['color'], cardColors[2]);

      await setItemField(store, BoardItem(saved, BoardKind.note), 'pinned', true);
      saved = (await store.get(note.id))!;
      expect(saved.data['pinned'], isTrue);

      await deleteBoard(store, board, [BoardItem(saved, BoardKind.note)]);
      saved = (await store.get(note.id))!;
      expect(saved.data.containsKey('boardId'), isFalse);
      expect(saved.data['pinned'], isTrue);
      expect(await store.all(T.board), isEmpty);
      expect((await store.all(T.studyNote)).single.id, note.id, reason: 'la nota no se borra');
    });
  });
}
