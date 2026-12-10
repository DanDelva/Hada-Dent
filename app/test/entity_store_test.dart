import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hada_dent/core/db/database.dart';
import 'package:hada_dent/core/db/entity_store.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late EntityStore store;
  var now = DateTime.utc(2026, 1, 1, 12);

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    now = DateTime.utc(2026, 1, 1, 12);
    store = EntityStore(db, deviceId: 'dev-a', clock: () => now);
  });
  tearDown(() => db.close());

  test('put persiste de inmediato, encola y registra historial', () async {
    final d = await store.put('task', {'title': 'Examen'});
    expect((await store.get(d.id))!.data['title'], 'Examen');
    expect(await store.pendingCount(), 1);
    final pending = await store.pendingChanges();
    expect(pending.single.id, d.id);
    expect(pending.single.deviceId, 'dev-a');
    expect((await store.history(d.id)).single.op, 'create');
  });

  test('updatedAt es estrictamente creciente aunque el reloj no avance', () async {
    final a = await store.put('task', {'v': 1});
    final b = await store.put('task', {'v': 2}, id: a.id);
    expect(b.updatedAt.isAfter(a.updatedAt), isTrue);
    expect(b.version, 2);
    expect(await store.pendingCount(), 1, reason: 'una fila de outbox por entidad (dedupe)');
  });

  test('delete es lógico (tombstone) y se sincroniza', () async {
    final d = await store.put('task', {'v': 1});
    await store.markSynced(await store.pendingChanges());
    await store.delete(d.id);
    expect(await store.get(d.id), isNull);
    final p = await store.pendingChanges();
    expect(p.single.deleted, isTrue);
  });

  test('watch emite cambios reactivos', () async {
    final stream = store.watch('note');
    final future = expectLater(stream.map((l) => l.length), emitsThrough(1));
    await store.put('note', {'t': 'x'});
    await future;
  });

  test('markSynced no descarta ediciones hechas durante el envío', () async {
    final d = await store.put('task', {'v': 1});
    final sent = await store.pendingChanges();
    now = now.add(const Duration(seconds: 1));
    await store.put('task', {'v': 2}, id: d.id); // edición concurrente
    await store.markSynced(sent);
    expect(await store.pendingCount(), 1);
  });

  test('applyRemote: gana el más reciente (LWW) con desempate por dispositivo', () async {
    final d = await store.put('task', {'v': 'local'});
    final local = (await store.pendingChanges()).single;
    // Remoto más antiguo: se ignora.
    expect(
        await store.applyRemote([
          SyncChange(id: d.id, type: 'task', data: {'v': 'old'}, updatedAt: local.updatedAt - 10, deleted: false, version: 1, deviceId: 'dev-b')
        ]),
        0);
    expect((await store.get(d.id))!.data['v'], 'local');
    // Mismo instante: desempate determinista por deviceId ('dev-z' > 'dev-a').
    expect(
        await store.applyRemote([
          SyncChange(id: d.id, type: 'task', data: {'v': 'tie'}, updatedAt: local.updatedAt, deleted: false, version: 2, deviceId: 'dev-z')
        ]),
        1);
    expect((await store.get(d.id))!.data['v'], 'tie');
    expect(await store.pendingCount(), 0, reason: 'el cambio local perdedor sale de la cola');
  });

  test('tipos solo-locales nunca se encolan ni aceptan remotos', () async {
    store.localOnlyTypes = {'clinical_record'};
    final d = await store.put('clinical_record', {'anonCode': 'PAC-1'});
    expect(await store.pendingCount(), 0);
    final applied = await store.applyRemote([
      SyncChange(id: d.id, type: 'clinical_record', data: {'x': 1}, updatedAt: d.updatedAt.millisecondsSinceEpoch + 1000, deleted: false, version: 9, deviceId: 'z')
    ]);
    expect(applied, 0);
    // Al habilitar la sincronización se encolan los existentes.
    store.localOnlyTypes = {};
    await store.enqueueAllOfType('clinical_record');
    expect(await store.pendingCount(), 1);
  });

  test('markFailed aplica backoff y resetBackoff lo reinicia', () async {
    final d = await store.put('task', {'v': 1});
    await store.markFailed([d.id], 'timeout');
    expect(await store.pendingChanges(), isEmpty);
    now = now.add(const Duration(minutes: 1));
    expect((await store.pendingChanges()).length, 1);
    await store.markFailed([d.id], 'timeout');
    await store.resetBackoff();
    expect((await store.pendingChanges()).length, 1);
  });

  test('copia de seguridad exporta e importa sin pisar datos más nuevos', () async {
    await store.put('task', {'title': 'A'});
    final backup = await store.exportAll();
    final db2 = AppDatabase(NativeDatabase.memory());
    final other = EntityStore(db2, deviceId: 'dev-b', clock: () => now);
    expect(await other.importAll(backup), 1);
    expect((await other.all('task')).single.data['title'], 'A');
    expect(() => other.importAll({'format': 'otra'}), throwsFormatException);
    await db2.close();
  });

  test('kv store', () async {
    expect(await store.kvGet('k'), isNull);
    await store.kvSet('k', 'v');
    expect(await store.kvGet('k'), 'v');
  });
}
