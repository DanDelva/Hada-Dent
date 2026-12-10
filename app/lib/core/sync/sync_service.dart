import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import '../db/entity_store.dart';
import '../providers.dart';
import '../settings.dart';
import 'backends.dart';

enum SyncPhase { disabled, signedOut, idle, syncing, offline, error }

class SyncState {
  const SyncState({this.phase = SyncPhase.disabled, this.lastSyncAt, this.message, this.pushed = 0, this.pulled = 0});
  final SyncPhase phase;
  final DateTime? lastSyncAt;
  final String? message;
  final int pushed;
  final int pulled;

  SyncState copyWith({SyncPhase? phase, DateTime? lastSyncAt, String? message, int? pushed, int? pulled}) => SyncState(
        phase: phase ?? this.phase,
        lastSyncAt: lastSyncAt ?? this.lastSyncAt,
        message: message,
        pushed: pushed ?? this.pushed,
        pulled: pulled ?? this.pulled,
      );
}

/// Motor de sincronización independiente: un fallo aquí nunca bloquea la UI
/// ni el guardado local.
class SyncEngine {
  SyncEngine(this.store, this.backend, {this.cursorKey = 'sync_cursor'});
  final EntityStore store;
  final SyncBackend backend;
  final String cursorKey;

  /// Ejecuta un ciclo completo: subir pendientes y descargar novedades.
  Future<({int pushed, int pulled})> run() async {
    var pushed = 0, pulled = 0;
    // Subida por lotes
    for (var guard = 0; guard < 50; guard++) {
      final batch = await store.pendingChanges(limit: 200);
      if (batch.isEmpty) break;
      try {
        final r = await backend.push(batch);
        await store.markSynced(r.accepted);
        if (r.conflicts.isNotEmpty) {
          await store.applyRemote(r.conflicts);
          // Si el servidor ganó, el cambio local se descartó en applyRemote.
          await store.markSynced(
              batch.where((b) => r.conflicts.any((c) => c.id == b.id)).toList());
        }
        pushed += r.accepted.length;
        final handled = {...r.accepted.map((e) => e.id), ...r.conflicts.map((e) => e.id)};
        final rejected = batch.where((b) => !handled.contains(b.id)).map((b) => b.id);
        if (rejected.isNotEmpty) await store.markFailed(rejected, 'Rechazado por el servidor');
        if (r.accepted.isEmpty && r.conflicts.isEmpty) break;
      } catch (e) {
        await store.markFailed(batch.map((b) => b.id), e.toString());
        rethrow;
      }
    }
    // Descarga incremental
    var cursor = await store.kvGet(cursorKey);
    for (var guard = 0; guard < 200; guard++) {
      final r = await backend.pull(cursor);
      pulled += await store.applyRemote(r.changes);
      if (r.cursor != null) {
        cursor = r.cursor;
        await store.kvSet(cursorKey, cursor!);
      }
      if (!r.hasMore) break;
    }
    return (pushed: pushed, pulled: pulled);
  }
}

class SyncNotifier extends Notifier<SyncState> {
  Timer? _timer;
  StreamSubscription<List<ConnectivityResult>>? _conn;
  bool _running = false;

  @override
  SyncState build() {
    final settings = ref.watch(settingsProvider);
    ref.onDispose(() {
      _timer?.cancel();
      _conn?.cancel();
    });
    if (settings.syncProvider == SyncProvider.none) return const SyncState(phase: SyncPhase.disabled);
    _timer = Timer.periodic(const Duration(minutes: 3), (_) => syncNow());
    try {
      _conn = Connectivity().onConnectivityChanged.listen((r) {
        if (!r.contains(ConnectivityResult.none)) {
          ref.read(storeProvider).resetBackoff().then((_) => syncNow());
        }
      });
    } catch (_) {
      // Plataforma sin soporte de conectividad: se usa solo el temporizador.
    }
    Future.microtask(syncNow);
    return const SyncState(phase: SyncPhase.idle);
  }

  Future<SyncBackend?> _backend() async {
    final settings = ref.read(settingsProvider);
    final session = await ref.read(authServiceProvider).validSession();
    if (session == null || session.provider != settings.syncProvider) return null;
    return switch (settings.syncProvider) {
      SyncProvider.fastapi => FastApiSyncBackend(baseUrl: settings.backendUrl, token: session.token),
      SyncProvider.firebase =>
        FirestoreSyncBackend(projectId: settings.firebaseProjectId.trim(), uid: session.userId, idToken: session.token),
      SyncProvider.none => null,
    };
  }

  Future<void> syncNow() async {
    if (_running) return;
    final settings = ref.read(settingsProvider);
    if (settings.syncProvider == SyncProvider.none) {
      state = const SyncState(phase: SyncPhase.disabled);
      return;
    }
    _running = true;
    state = state.copyWith(phase: SyncPhase.syncing);
    try {
      final backend = await _backend();
      if (backend == null) {
        state = state.copyWith(phase: SyncPhase.signedOut, message: 'Inicia sesión para sincronizar.');
        return;
      }
      final engine = SyncEngine(ref.read(storeProvider), backend,
          cursorKey: 'sync_cursor_${settings.syncProvider.name}');
      final r = await engine.run();
      state = SyncState(phase: SyncPhase.idle, lastSyncAt: DateTime.now(), pushed: r.pushed, pulled: r.pulled);
    } on AuthException catch (e) {
      state = state.copyWith(phase: SyncPhase.signedOut, message: e.message);
    } on DioException catch (e) {
      final offline = e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout;
      state = state.copyWith(
        phase: offline ? SyncPhase.offline : SyncPhase.error,
        message: offline
            ? 'Sin conexión. Tus datos están guardados en el dispositivo.'
            : 'Error del servidor (${e.response?.statusCode ?? '-'}). Se reintentará automáticamente.',
      );
    } catch (e) {
      state = state.copyWith(phase: SyncPhase.error, message: 'Error de sincronización: $e');
    } finally {
      _running = false;
    }
  }
}

final syncProvider = NotifierProvider<SyncNotifier, SyncState>(SyncNotifier.new);

final pendingSyncCountProvider = StreamProvider<int>((ref) => ref.watch(storeProvider).watchPendingCount());
