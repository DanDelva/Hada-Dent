import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';

part 'database.g.dart';

/// Almacén de documentos local (fuente de verdad del modelo local-first).
///
/// Cada registro de cualquier módulo se guarda como un documento JSON con
/// metadatos de sincronización. Este diseño refleja 1:1 la estructura remota
/// (FastAPI `/sync` y Firestore `users/{uid}/records/{id}`), lo que hace la
/// sincronización genérica y evita migraciones por cada módulo nuevo.
@DataClassName('EntityRow')
class Entities extends Table {
  TextColumn get id => text()();
  TextColumn get type => text()();
  TextColumn get data => text()(); // JSON
  IntColumn get createdAt => integer()(); // epoch ms UTC
  IntColumn get updatedAt => integer()(); // epoch ms UTC
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  IntColumn get version => integer().withDefault(const Constant(1))();
  TextColumn get deviceId => text().withDefault(const Constant(''))();

  @override
  Set<Column> get primaryKey => {id};
}

/// Cola de sincronización. Una sola entrada por entidad (clave primaria =
/// entityId), así que editar diez veces sin conexión envía un solo cambio y
/// nunca se generan duplicados.
@DataClassName('OutboxRow')
class Outbox extends Table {
  TextColumn get entityId => text()();
  TextColumn get type => text()();
  IntColumn get queuedAt => integer()();
  IntColumn get attempts => integer().withDefault(const Constant(0))();
  IntColumn get nextAttemptAt => integer().withDefault(const Constant(0))();
  TextColumn get lastError => text().nullable()();

  @override
  Set<Column> get primaryKey => {entityId};
}

/// Historial de modificaciones (auditoría local).
@DataClassName('HistoryRow')
class EntityHistory extends Table {
  IntColumn get seq => integer().autoIncrement()();
  TextColumn get entityId => text()();
  TextColumn get type => text()();
  TextColumn get op => text()(); // create | update | delete | remote
  TextColumn get data => text()();
  IntColumn get at => integer()();
}

/// Pares clave/valor internos (cursor de sync, id de dispositivo...).
@DataClassName('KvRow')
class KvStore extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column> get primaryKey => {key};
}

/// Archivos binarios locales (fotos de instrumental, radiografías,
/// evidencias, documentos). Se guardan en SQLite para funcionar igual en
/// móvil, escritorio y web. No se sincronizan (ver README: Firebase Storage
/// requiere plan Blaze).
@DataClassName('BlobRow')
class Blobs extends Table {
  TextColumn get id => text()();
  BlobColumn get bytes => blob()();
  TextColumn get mime => text().withDefault(const Constant('application/octet-stream'))();
  TextColumn get name => text().withDefault(const Constant(''))();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

@DriftDatabase(tables: [Entities, Outbox, EntityHistory, KvStore, Blobs])
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.e);

  /// Base de datos persistente en el dispositivo (o IndexedDB/OPFS en web).
  factory AppDatabase.open() => AppDatabase(
        driftDatabase(
          name: 'hada_dent',
          web: DriftWebOptions(
            sqlite3Wasm: Uri.parse('sqlite3.wasm'),
            driftWorker: Uri.parse('drift_worker.js'),
          ),
        ),
      );

  @override
  int get schemaVersion => 1;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
          await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_entities_type ON entities (type, deleted)');
          await customStatement(
              'CREATE INDEX IF NOT EXISTS idx_history_entity ON entity_history (entity_id)');
        },
      );
}
