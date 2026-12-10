import 'dart:convert';

import 'package:dio/dio.dart';

import '../db/entity_store.dart';

class PushResult {
  PushResult({required this.accepted, required this.conflicts});

  /// Cambios aceptados por el servidor.
  final List<SyncChange> accepted;

  /// Versiones del servidor más recientes que las locales (se aplican localmente).
  final List<SyncChange> conflicts;
}

class PullResult {
  PullResult({required this.changes, required this.cursor, required this.hasMore});
  final List<SyncChange> changes;
  final String? cursor;
  final bool hasMore;
}

/// Contrato de un backend de sincronización. Cambiar de proveedor no afecta
/// a ningún módulo de la app.
abstract class SyncBackend {
  String get name;
  Future<PushResult> push(List<SyncChange> changes);
  Future<PullResult> pull(String? cursor, {int limit = 200});
}

/// Servidor propio HaDa Dent (FastAPI + PostgreSQL).
class FastApiSyncBackend implements SyncBackend {
  FastApiSyncBackend({required String baseUrl, required String token, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: baseUrl.replaceAll(RegExp(r'/+$'), ''),
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            )) {
    _dio.options.headers['Authorization'] = 'Bearer $token';
  }

  final Dio _dio;

  @override
  String get name => 'Servidor HaDa Dent';

  @override
  Future<PushResult> push(List<SyncChange> changes) async {
    final r = await _dio.post<Map<String, dynamic>>('/sync/push',
        data: {'changes': changes.map((c) => c.toJson()).toList()});
    final d = r.data!;
    final acceptedIds = (d['accepted'] as List).cast<String>().toSet();
    return PushResult(
      accepted: changes.where((c) => acceptedIds.contains(c.id)).toList(),
      conflicts: (d['conflicts'] as List)
          .map((e) => SyncChange.fromJson((e as Map).cast<String, dynamic>()))
          .toList(),
    );
  }

  @override
  Future<PullResult> pull(String? cursor, {int limit = 200}) async {
    final r = await _dio.get<Map<String, dynamic>>('/sync/pull',
        queryParameters: {'cursor': ?cursor, 'limit': limit});
    final d = r.data!;
    return PullResult(
      changes: (d['changes'] as List).map((e) => SyncChange.fromJson((e as Map).cast<String, dynamic>())).toList(),
      cursor: d['cursor'] as String?,
      hasMore: d['has_more'] == true,
    );
  }
}

/// Firebase (plan Spark) mediante la API REST de Firestore: sin plugins
/// nativos, funciona en móvil, web y escritorio.
///
/// Estructura: `users/{uid}/records/{entityId}` con campos
/// `type, data (JSON), updated_at, created_at, deleted, version, device_id,
/// server_time (REQUEST_TIME)`. `server_time` es el cursor de descarga, así
/// que el reloj del dispositivo no afecta qué cambios se descargan.
class FirestoreSyncBackend implements SyncBackend {
  FirestoreSyncBackend({required this.projectId, required this.uid, required String idToken, Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 30),
            )) {
    _dio.options.headers['Authorization'] = 'Bearer $idToken';
  }

  final String projectId;
  final String uid;
  final Dio _dio;

  @override
  String get name => 'Firebase ($projectId)';

  String get _db => 'projects/$projectId/databases/(default)';
  String get _base => 'https://firestore.googleapis.com/v1/$_db/documents';
  String _docName(String id) => '$_db/documents/users/$uid/records/$id';

  static Map<String, dynamic> encodeFields(SyncChange c) => {
        'type': {'stringValue': c.type},
        'data': {'stringValue': jsonEncode(c.data)},
        'updated_at': {'integerValue': '${c.updatedAt}'},
        'created_at': {'integerValue': '${c.createdAt ?? c.updatedAt}'},
        'deleted': {'booleanValue': c.deleted},
        'version': {'integerValue': '${c.version}'},
        'device_id': {'stringValue': c.deviceId},
      };

  static SyncChange decodeDoc(Map<String, dynamic> doc) {
    final f = (doc['fields'] as Map).cast<String, dynamic>();
    String s(String k) => ((f[k] as Map?)?['stringValue'] as String?) ?? '';
    int i(String k) => int.tryParse('${(f[k] as Map?)?['integerValue'] ?? 0}') ?? 0;
    final name = doc['name'] as String;
    return SyncChange(
      id: name.substring(name.lastIndexOf('/') + 1),
      type: s('type'),
      data: (jsonDecode(s('data').isEmpty ? '{}' : s('data')) as Map).cast<String, dynamic>(),
      updatedAt: i('updated_at'),
      createdAt: i('created_at'),
      deleted: (f['deleted'] as Map?)?['booleanValue'] == true,
      version: i('version'),
      deviceId: s('device_id'),
    );
  }

  @override
  Future<PushResult> push(List<SyncChange> changes) async {
    if (changes.isEmpty) return PushResult(accepted: [], conflicts: []);
    // 1. Leer versiones remotas para aplicar "último en escribir gana".
    final remote = <String, SyncChange>{};
    final got = await _dio.post<List<dynamic>>('$_base:batchGet',
        data: {'documents': changes.map((c) => _docName(c.id)).toList()});
    for (final e in got.data!) {
      final m = (e as Map).cast<String, dynamic>();
      if (m['found'] != null) {
        final rc = decodeDoc((m['found'] as Map).cast<String, dynamic>());
        remote[rc.id] = rc;
      }
    }
    final toWrite = <SyncChange>[];
    final conflicts = <SyncChange>[];
    for (final c in changes) {
      final r = remote[c.id];
      if (r == null || c.isNewerThan(r.updatedAt, r.deviceId)) {
        toWrite.add(c);
      } else if (r.updatedAt != c.updatedAt || r.deviceId != c.deviceId) {
        conflicts.add(r);
      } else {
        toWrite.add(c); // idéntico: idempotente
      }
    }
    // 2. Escritura atómica (máx. 500 escrituras por commit).
    for (var i = 0; i < toWrite.length; i += 400) {
      final chunk = toWrite.sublist(i, (i + 400).clamp(0, toWrite.length));
      await _dio.post('$_base:commit', data: {
        'writes': [
          for (final c in chunk)
            {
              'update': {'name': _docName(c.id), 'fields': encodeFields(c)},
              'updateTransforms': [
                {'fieldPath': 'server_time', 'setToServerValue': 'REQUEST_TIME'}
              ],
            }
        ]
      });
    }
    return PushResult(accepted: toWrite, conflicts: conflicts);
  }

  @override
  Future<PullResult> pull(String? cursor, {int limit = 200}) async {
    // cursor = "<timestamp>|<docName>"
    String? ts, docName;
    if (cursor != null && cursor.contains('|')) {
      final i = cursor.indexOf('|');
      ts = cursor.substring(0, i);
      docName = cursor.substring(i + 1);
    }
    final query = <String, dynamic>{
      'from': [
        {'collectionId': 'records'}
      ],
      'orderBy': [
        {'field': {'fieldPath': 'server_time'}, 'direction': 'ASCENDING'},
        {'field': {'fieldPath': '__name__'}, 'direction': 'ASCENDING'},
      ],
      'limit': limit,
      if (ts != null)
        'startAt': {
          'values': [
            {'timestampValue': ts},
            {'referenceValue': docName},
          ],
          'before': false,
        },
    };
    final r = await _dio.post<List<dynamic>>('$_base/users/$uid:runQuery', data: {'structuredQuery': query});
    final changes = <SyncChange>[];
    String? next = cursor;
    for (final e in r.data!) {
      final m = (e as Map).cast<String, dynamic>();
      final doc = (m['document'] as Map?)?.cast<String, dynamic>();
      if (doc == null) continue;
      changes.add(decodeDoc(doc));
      final f = (doc['fields'] as Map).cast<String, dynamic>();
      final st = (f['server_time'] as Map?)?['timestampValue'] as String?;
      if (st != null) next = '$st|${doc['name']}';
    }
    return PullResult(changes: changes, cursor: next, hasMore: changes.length >= limit);
  }
}
