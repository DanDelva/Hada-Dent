import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hada_dent/core/db/database.dart';
import 'package:hada_dent/core/db/entity_store.dart';
import 'package:hada_dent/core/sync/backends.dart';
import 'package:hada_dent/core/sync/sync_service.dart';

/// Servidor en memoria con la misma semántica que el backend FastAPI:
/// LWW, devuelve conflictos cuando su versión es más nueva y un cursor
/// monótono por secuencia de servidor.
class FakeServer {
  final records = <String, SyncChange>{};
  final seqOf = <String, int>{};
  var seq = 0;
  bool offline = false;

  PushResult push(List<SyncChange> changes) {
    if (offline) throw Exception('offline');
    final accepted = <SyncChange>[], conflicts = <SyncChange>[];
    for (final c in changes) {
      final cur = records[c.id];
      if (cur != null && !c.isNewerThan(cur.updatedAt, cur.deviceId)) {
        if (cur.updatedAt == c.updatedAt && cur.deviceId == c.deviceId) {
          accepted.add(c);
        } else {
          conflicts.add(cur);
        }
        continue;
      }
      records[c.id] = c;
      seqOf[c.id] = ++seq;
      accepted.add(c);
    }
    return PushResult(accepted: accepted, conflicts: conflicts);
  }

  PullResult pull(String? cursor, int limit) {
    if (offline) throw Exception('offline');
    final from = int.tryParse(cursor ?? '') ?? 0;
    final ids = seqOf.entries.where((e) => e.value > from).toList()..sort((a, b) => a.value.compareTo(b.value));
    final page = ids.take(limit).toList();
    return PullResult(
      changes: [for (final e in page) records[e.key]!],
      cursor: page.isEmpty ? cursor : '${page.last.value}',
      hasMore: ids.length > page.length,
    );
  }
}

class FakeBackend implements SyncBackend {
  FakeBackend(this.server);
  final FakeServer server;
  @override
  String get name => 'fake';
  @override
  Future<PushResult> push(List<SyncChange> changes) async => server.push(changes);
  @override
  Future<PullResult> pull(String? cursor, {int limit = 200}) async => server.pull(cursor, limit);
}

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late FakeServer server;
  late AppDatabase dbA, dbB;
  late EntityStore a, b;
  var t = DateTime.utc(2026, 3, 1);

  setUp(() {
    server = FakeServer();
    t = DateTime.utc(2026, 3, 1);
    dbA = AppDatabase(NativeDatabase.memory());
    dbB = AppDatabase(NativeDatabase.memory());
    a = EntityStore(dbA, deviceId: 'device-a', clock: () => t);
    b = EntityStore(dbB, deviceId: 'device-b', clock: () => t);
  });
  tearDown(() async {
    await dbA.close();
    await dbB.close();
  });

  Future<void> sync(EntityStore s) => SyncEngine(s, FakeBackend(server)).run();

  test('dos dispositivos convergen', () async {
    final d = await a.put('task', {'title': 'Parcial'});
    await sync(a);
    await sync(b);
    expect((await b.get(d.id))!.data['title'], 'Parcial');
    expect(await a.pendingCount(), 0);
  });

  test('conflicto: gana la edición más reciente en ambos dispositivos', () async {
    final d = await a.put('task', {'title': 'v1'});
    await sync(a);
    await sync(b);
    t = t.add(const Duration(seconds: 5));
    await a.put('task', {'title': 'A edita'}, id: d.id);
    t = t.add(const Duration(seconds: 5));
    await b.put('task', {'title': 'B edita después'}, id: d.id);
    await sync(a);
    await sync(b); // B es más reciente: el servidor lo acepta
    await sync(a); // A recibe la versión de B
    expect((await a.get(d.id))!.data['title'], 'B edita después');
    expect((await b.get(d.id))!.data['title'], 'B edita después');
  });

  test('push con versión vieja recibe conflicto y aplica la del servidor', () async {
    final d = await a.put('task', {'title': 'v1'});
    await sync(a);
    await sync(b);
    t = t.add(const Duration(seconds: 10));
    await a.put('task', {'title': 'nueva'}, id: d.id);
    await sync(a);
    // B edita con un reloj atrasado y sin haber recibido el cambio.
    t = t.subtract(const Duration(seconds: 5));
    await b.put('task', {'title': 'vieja'}, id: d.id);
    await sync(b);
    expect((await b.get(d.id))!.data['title'], 'nueva');
    expect(await b.pendingCount(), 0);
  });

  test('borrados se propagan', () async {
    final d = await a.put('task', {'title': 'x'});
    await sync(a);
    await sync(b);
    t = t.add(const Duration(seconds: 1));
    await b.delete(d.id);
    await sync(b);
    await sync(a);
    expect(await a.get(d.id), isNull);
  });

  test('sin conexión: los datos quedan locales y se reintenta después', () async {
    server.offline = true;
    final d = await a.put('task', {'title': 'offline'});
    await expectLater(sync(a), throwsException);
    expect((await a.get(d.id))!.data['title'], 'offline');
    expect(await a.pendingCount(), 1);
    server.offline = false;
    await a.resetBackoff();
    await sync(a);
    expect(await a.pendingCount(), 0);
    expect(server.records.containsKey(d.id), isTrue);
  });

  test('pull pagina con cursor', () async {
    for (var i = 0; i < 450; i++) {
      await a.put('flashcard', {'i': i});
    }
    await sync(a);
    await sync(b);
    expect((await b.all('flashcard')).length, 450);
    expect(await b.kvGet('sync_cursor'), '450');
  });
}
