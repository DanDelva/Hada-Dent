import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import 'database.dart';

const _uuid = Uuid();

/// Documento genérico persistido localmente.
class Doc {
  Doc({
    required this.id,
    required this.type,
    required this.data,
    required this.createdAt,
    required this.updatedAt,
    this.deleted = false,
    this.version = 1,
    this.deviceId = '',
  });

  final String id;
  final String type;
  final Map<String, dynamic> data;
  final DateTime createdAt;
  final DateTime updatedAt;
  final bool deleted;
  final int version;
  final String deviceId;

  factory Doc.fromRow(EntityRow r) => Doc(
        id: r.id,
        type: r.type,
        data: (jsonDecode(r.data) as Map).cast<String, dynamic>(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(r.createdAt, isUtc: true),
        updatedAt: DateTime.fromMillisecondsSinceEpoch(r.updatedAt, isUtc: true),
        deleted: r.deleted,
        version: r.version,
        deviceId: r.deviceId,
      );
}

/// Cambio intercambiado con un backend de sincronización.
class SyncChange {
  SyncChange({
    required this.id,
    required this.type,
    required this.data,
    required this.updatedAt,
    required this.deleted,
    required this.version,
    required this.deviceId,
    this.createdAt,
  });

  final String id;
  final String type;
  final Map<String, dynamic> data;
  final int updatedAt;
  final int? createdAt;
  final bool deleted;
  final int version;
  final String deviceId;

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type,
        'data': data,
        'updated_at': updatedAt,
        'created_at': createdAt ?? updatedAt,
        'deleted': deleted,
        'version': version,
        'device_id': deviceId,
      };

  factory SyncChange.fromJson(Map<String, dynamic> j) => SyncChange(
        id: j['id'] as String,
        type: j['type'] as String,
        data: ((j['data'] ?? const {}) as Map).cast<String, dynamic>(),
        updatedAt: (j['updated_at'] as num).toInt(),
        createdAt: (j['created_at'] as num?)?.toInt(),
        deleted: j['deleted'] == true,
        version: (j['version'] as num?)?.toInt() ?? 1,
        deviceId: (j['device_id'] as String?) ?? '',
      );

  /// Orden total determinista para "último en escribir gana".
  bool isNewerThan(int otherUpdatedAt, String otherDevice) {
    if (updatedAt != otherUpdatedAt) return updatedAt > otherUpdatedAt;
    return deviceId.compareTo(otherDevice) > 0;
  }
}

typedef Clock = DateTime Function();

/// Repositorio genérico. Toda escritura es inmediata en SQLite y, si el tipo
/// es sincronizable, encola el cambio en la misma transacción.
class EntityStore {
  EntityStore(this.db, {required this.deviceId, Clock? clock, Set<String>? localOnlyTypes})
      : _clock = clock ?? DateTime.now,
        localOnlyTypes = localOnlyTypes ?? <String>{};

  final AppDatabase db;
  final String deviceId;
  final Clock _clock;

  /// Tipos que nunca salen del dispositivo (p. ej. expedientes si el usuario
  /// no habilitó su sincronización).
  Set<String> localOnlyTypes;

  int _now() {
    final n = _clock().toUtc().millisecondsSinceEpoch;
    return n;
  }

  static String newId() => _uuid.v4();

  Stream<List<Doc>> watch(String type) {
    final q = db.select(db.entities)
      ..where((e) => e.type.equals(type) & e.deleted.equals(false))
      ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)]);
    return q.watch().map((rows) => rows.map(Doc.fromRow).toList());
  }

  Stream<Doc?> watchOne(String id) {
    final q = db.select(db.entities)..where((e) => e.id.equals(id) & e.deleted.equals(false));
    return q.watchSingleOrNull().map((r) => r == null ? null : Doc.fromRow(r));
  }

  Future<List<Doc>> all(String type) async {
    final q = db.select(db.entities)
      ..where((e) => e.type.equals(type) & e.deleted.equals(false))
      ..orderBy([(e) => OrderingTerm.desc(e.updatedAt)]);
    return (await q.get()).map(Doc.fromRow).toList();
  }

  Future<List<Doc>> allOfTypes(Iterable<String> types) async {
    final q = db.select(db.entities)
      ..where((e) => e.type.isIn(types) & e.deleted.equals(false));
    return (await q.get()).map(Doc.fromRow).toList();
  }

  Future<Doc?> get(String id) async {
    final r = await (db.select(db.entities)..where((e) => e.id.equals(id))).getSingleOrNull();
    if (r == null || r.deleted) return null;
    return Doc.fromRow(r);
  }

  /// Crea o actualiza un documento. Devuelve el documento persistido.
  Future<Doc> put(String type, Map<String, dynamic> data, {String? id}) {
    return db.transaction(() async {
      final docId = id ?? newId();
      final now = _now();
      final existing =
          await (db.select(db.entities)..where((e) => e.id.equals(docId))).getSingleOrNull();
      // Garantiza que updatedAt sea estrictamente creciente aunque el reloj
      // retroceda, para que LWW respete el orden local de ediciones.
      final updatedAt = existing != null && existing.updatedAt >= now ? existing.updatedAt + 1 : now;
      final json = jsonEncode(data);
      final row = EntitiesCompanion(
        id: Value(docId),
        type: Value(type),
        data: Value(json),
        createdAt: Value(existing?.createdAt ?? now),
        updatedAt: Value(updatedAt),
        deleted: const Value(false),
        version: Value((existing?.version ?? 0) + 1),
        deviceId: Value(deviceId),
      );
      await db.into(db.entities).insertOnConflictUpdate(row);
      await _history(docId, type, existing == null ? 'create' : 'update', json, now);
      await _enqueue(docId, type, now);
      final saved = await (db.select(db.entities)..where((e) => e.id.equals(docId))).getSingle();
      return Doc.fromRow(saved);
    });
  }

  /// Borrado lógico (tombstone) para que el borrado también se sincronice.
  Future<void> delete(String id) {
    return db.transaction(() async {
      final existing = await (db.select(db.entities)..where((e) => e.id.equals(id))).getSingleOrNull();
      if (existing == null || existing.deleted) return;
      final now = _now();
      final updatedAt = existing.updatedAt >= now ? existing.updatedAt + 1 : now;
      await (db.update(db.entities)..where((e) => e.id.equals(id))).write(EntitiesCompanion(
        deleted: const Value(true),
        updatedAt: Value(updatedAt),
        version: Value(existing.version + 1),
        deviceId: Value(deviceId),
      ));
      await _history(id, existing.type, 'delete', existing.data, now);
      await _enqueue(id, existing.type, now);
    });
  }

  Future<void> _history(String id, String type, String op, String data, int at) {
    return db.into(db.entityHistory).insert(EntityHistoryCompanion.insert(
          entityId: id,
          type: type,
          op: op,
          data: data,
          at: at,
        ));
  }

  Future<void> _enqueue(String id, String type, int now) async {
    if (localOnlyTypes.contains(type)) return;
    await db.into(db.outbox).insertOnConflictUpdate(OutboxCompanion(
          entityId: Value(id),
          type: Value(type),
          queuedAt: Value(now),
          attempts: const Value(0),
          nextAttemptAt: const Value(0),
          lastError: const Value(null),
        ));
  }

  Future<List<HistoryRow>> history(String entityId) {
    return (db.select(db.entityHistory)
          ..where((h) => h.entityId.equals(entityId))
          ..orderBy([(h) => OrderingTerm.desc(h.seq)]))
        .get();
  }

  // ---------------------------------------------------------------- Sync API

  Stream<int> watchPendingCount() {
    final c = db.outbox.entityId.count();
    final q = db.selectOnly(db.outbox)..addColumns([c]);
    return q.watchSingle().map((r) => r.read(c) ?? 0);
  }

  Future<int> pendingCount() async {
    final c = db.outbox.entityId.count();
    final q = db.selectOnly(db.outbox)..addColumns([c]);
    return (await q.getSingle()).read(c) ?? 0;
  }

  /// Cambios listos para enviar (respetando el backoff de reintentos).
  Future<List<SyncChange>> pendingChanges({int limit = 200}) async {
    final now = _now();
    final pending = await (db.select(db.outbox)
          ..where((o) => o.nextAttemptAt.isSmallerOrEqualValue(now))
          ..orderBy([(o) => OrderingTerm.asc(o.queuedAt)])
          ..limit(limit))
        .get();
    final out = <SyncChange>[];
    for (final p in pending) {
      if (localOnlyTypes.contains(p.type)) {
        await (db.delete(db.outbox)..where((o) => o.entityId.equals(p.entityId))).go();
        continue;
      }
      final r = await (db.select(db.entities)..where((e) => e.id.equals(p.entityId))).getSingleOrNull();
      if (r == null) {
        await (db.delete(db.outbox)..where((o) => o.entityId.equals(p.entityId))).go();
        continue;
      }
      out.add(SyncChange(
        id: r.id,
        type: r.type,
        data: (jsonDecode(r.data) as Map).cast<String, dynamic>(),
        updatedAt: r.updatedAt,
        createdAt: r.createdAt,
        deleted: r.deleted,
        version: r.version,
        deviceId: r.deviceId,
      ));
    }
    return out;
  }

  /// Marca como enviados. Solo se borra de la cola si la entidad no cambió
  /// después de leerla (evita perder ediciones hechas durante el envío).
  Future<void> markSynced(List<SyncChange> sent) {
    return db.transaction(() async {
      for (final s in sent) {
        final r = await (db.select(db.entities)..where((e) => e.id.equals(s.id))).getSingleOrNull();
        if (r != null && r.updatedAt != s.updatedAt) continue;
        await (db.delete(db.outbox)..where((o) => o.entityId.equals(s.id))).go();
      }
    });
  }

  /// Registra un fallo con backoff exponencial (máx. 30 min).
  Future<void> markFailed(Iterable<String> ids, String error) {
    return db.transaction(() async {
      final now = _now();
      for (final id in ids) {
        final o = await (db.select(db.outbox)..where((o) => o.entityId.equals(id))).getSingleOrNull();
        if (o == null) continue;
        final attempts = o.attempts + 1;
        final delayMs = (1000 * (1 << attempts.clamp(0, 11))).clamp(2000, 30 * 60 * 1000);
        await (db.update(db.outbox)..where((x) => x.entityId.equals(id))).write(OutboxCompanion(
          attempts: Value(attempts),
          nextAttemptAt: Value(now + delayMs),
          lastError: Value(error.length > 300 ? error.substring(0, 300) : error),
        ));
      }
    });
  }

  /// Reinicia el backoff (por ejemplo, cuando vuelve la conexión).
  Future<void> resetBackoff() =>
      db.update(db.outbox).write(const OutboxCompanion(nextAttemptAt: Value(0)));

  /// Aplica cambios remotos con resolución de conflictos LWW.
  /// Devuelve cuántos cambios se aplicaron.
  Future<int> applyRemote(List<SyncChange> changes) {
    return db.transaction(() async {
      var applied = 0;
      for (final c in changes) {
        if (localOnlyTypes.contains(c.type)) continue;
        final local = await (db.select(db.entities)..where((e) => e.id.equals(c.id))).getSingleOrNull();
        if (local != null && !c.isNewerThan(local.updatedAt, local.deviceId)) {
          continue; // la versión local es igual o más reciente: se conserva
        }
        final json = jsonEncode(c.data);
        await db.into(db.entities).insertOnConflictUpdate(EntitiesCompanion(
              id: Value(c.id),
              type: Value(c.type),
              data: Value(json),
              createdAt: Value(local?.createdAt ?? c.createdAt ?? c.updatedAt),
              updatedAt: Value(c.updatedAt),
              deleted: Value(c.deleted),
              version: Value(c.version),
              deviceId: Value(c.deviceId),
            ));
        // La versión remota ganó: cualquier cambio local pendiente quedó obsoleto.
        await (db.delete(db.outbox)..where((o) => o.entityId.equals(c.id))).go();
        await _history(c.id, c.type, 'remote', json, _now());
        applied++;
      }
      return applied;
    });
  }

  /// Encola todas las entidades existentes de un tipo (al habilitar su sync).
  Future<void> enqueueAllOfType(String type) async {
    final rows = await (db.select(db.entities)..where((e) => e.type.equals(type))).get();
    final now = _now();
    for (final r in rows) {
      await _enqueue(r.id, r.type, now);
    }
  }

  Future<String?> kvGet(String key) async =>
      (await (db.select(db.kvStore)..where((k) => k.key.equals(key))).getSingleOrNull())?.value;

  Future<void> kvSet(String key, String value) =>
      db.into(db.kvStore).insertOnConflictUpdate(KvStoreCompanion(key: Value(key), value: Value(value)));

  /// Exporta todo (copia de seguridad local).
  Future<Map<String, dynamic>> exportAll() async {
    final rows = await db.select(db.entities).get();
    return {
      'format': 'hada-dent-backup',
      'version': 1,
      'exported_at': _now(),
      'records': rows
          .map((r) => SyncChange(
                id: r.id,
                type: r.type,
                data: (jsonDecode(r.data) as Map).cast<String, dynamic>(),
                updatedAt: r.updatedAt,
                createdAt: r.createdAt,
                deleted: r.deleted,
                version: r.version,
                deviceId: r.deviceId,
              ).toJson())
          .toList(),
    };
  }

  /// Restaura una copia de seguridad respetando LWW (no pisa datos más nuevos).
  Future<int> importAll(Map<String, dynamic> backup) async {
    if (backup['format'] != 'hada-dent-backup') {
      throw const FormatException('El archivo no es una copia de seguridad de HaDa Dent');
    }
    final records = (backup['records'] as List)
        .map((e) => SyncChange.fromJson((e as Map).cast<String, dynamic>()))
        .toList();
    final applied = await applyRemote(records);
    // Lo restaurado debe llegar también al backend.
    final now = _now();
    for (final r in records) {
      await _enqueue(r.id, r.type, now);
    }
    return applied;
  }
}
