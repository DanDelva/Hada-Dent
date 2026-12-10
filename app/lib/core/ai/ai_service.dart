import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/session.dart';
import '../settings.dart';

/// Estados del servicio de IA. Solo afectan al módulo de IA.
enum AiStatus { available, connecting, disconnected, error, quotaExceeded, disabled }

String aiStatusLabel(AiStatus s) => switch (s) {
      AiStatus.available => 'Disponible',
      AiStatus.connecting => 'Conectando…',
      AiStatus.disconnected => 'Desconectado',
      AiStatus.error => 'Error',
      AiStatus.quotaExceeded => 'Límite de uso alcanzado',
      AiStatus.disabled => 'Desactivado',
    };

class AiSource {
  AiSource({required this.title, required this.snippet, this.page});
  final String title;
  final String snippet;
  final int? page;
  Map<String, dynamic> toJson() => {'title': title, 'snippet': snippet, 'page': page};
  factory AiSource.fromJson(Map<String, dynamic> j) =>
      AiSource(title: '${j['title']}', snippet: '${j['snippet'] ?? ''}', page: (j['page'] as num?)?.toInt());
}

class AiReply {
  AiReply({required this.text, this.sources = const [], this.grounded = false, this.provider = ''});
  final String text;
  final List<AiSource> sources;

  /// true si la respuesta se basó en documentos recuperados.
  final bool grounded;
  final String provider;
}

class AiUnavailable implements Exception {
  AiUnavailable(this.status, this.message);
  final AiStatus status;
  final String message;
  @override
  String toString() => message;
}

/// Cliente del proxy de IA del backend. Las claves de los proveedores viven
/// en el servidor; la app nunca las conoce.
class AiClient {
  AiClient({required this.baseUrl, required this.tokenProvider, Dio? dio, this.timeout = const Duration(seconds: 45)})
      : _dio = dio ?? Dio();

  final String baseUrl;
  final Future<String?> Function() tokenProvider;
  final Dio _dio;
  final Duration timeout;

  String get _base => baseUrl.trim().replaceAll(RegExp(r'/+$'), '');

  Future<Options> _opts({Duration? t}) async {
    final token = await tokenProvider();
    return Options(
      headers: {if (token != null) 'Authorization': 'Bearer $token'},
      sendTimeout: const Duration(seconds: 10),
      receiveTimeout: t ?? timeout,
    );
  }

  AiUnavailable _map(DioException e) {
    final code = e.response?.statusCode;
    final detail = e.response?.data is Map ? '${(e.response!.data as Map)['detail'] ?? ''}' : '';
    if (code == 429) return AiUnavailable(AiStatus.quotaExceeded, 'Límite de uso de IA alcanzado. $detail'.trim());
    if (code == 401) return AiUnavailable(AiStatus.error, 'Inicia sesión en el servidor HaDa Dent para usar la IA.');
    if (code == 503) return AiUnavailable(AiStatus.disconnected, 'El proveedor de IA no está disponible. $detail'.trim());
    if (e.type == DioExceptionType.receiveTimeout || e.type == DioExceptionType.sendTimeout) {
      return AiUnavailable(AiStatus.error, 'La IA tardó demasiado en responder.');
    }
    if (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout) {
      return AiUnavailable(AiStatus.disconnected, 'Sin conexión con el servidor de IA.');
    }
    return AiUnavailable(AiStatus.error, 'Error del servicio de IA ($code). $detail'.trim());
  }

  Future<Map<String, dynamic>> status() async {
    try {
      final r = await _dio.get<Map<String, dynamic>>('$_base/ai/status',
          options: await _opts(t: const Duration(seconds: 8)));
      return r.data!;
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  Future<AiReply> chat(List<Map<String, String>> messages, {bool useDocuments = true}) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('$_base/ai/chat',
          data: {'messages': messages, 'use_documents': useDocuments}, options: await _opts());
      final d = r.data!;
      return AiReply(
        text: '${d['answer']}',
        grounded: d['grounded'] == true,
        provider: '${d['provider'] ?? ''}',
        sources: ((d['sources'] as List?) ?? const [])
            .map((e) => AiSource.fromJson((e as Map).cast<String, dynamic>()))
            .toList(),
      );
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  /// Generación estructurada (flashcards, quiz, plan de estudio, resumen,
  /// lista de materiales). Devuelve JSON validado por el servidor.
  Future<Map<String, dynamic>> generate(String kind, {String? topic, String? text, Map<String, dynamic>? extra}) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('$_base/ai/generate',
          data: {'kind': kind, 'topic': ?topic, 'text': ?text, 'extra': ?extra}, options: await _opts());
      return r.data!;
    } on DioException catch (e) {
      throw _map(e);
    }
  }

  Future<Map<String, dynamic>> uploadDocument(String filename, List<int> bytes) async {
    try {
      final form = FormData.fromMap({'file': MultipartFile.fromBytes(bytes, filename: filename)});
      final r = await _dio.post<Map<String, dynamic>>('$_base/documents', data: form, options: await _opts());
      return r.data!;
    } on DioException catch (e) {
      throw _map(e);
    }
  }
}

class AiState {
  const AiState(this.status, {this.message, this.provider});
  final AiStatus status;
  final String? message;
  final String? provider;
  bool get usable => status == AiStatus.available;
}

/// Controlador de disponibilidad. Comprueba en segundo plano, nunca en el
/// camino crítico de otras pantallas.
class AiController extends Notifier<AiState> {
  @override
  AiState build() {
    final s = ref.watch(settingsProvider);
    if (!s.aiEnabled) return const AiState(AiStatus.disabled, message: 'La IA está desactivada en Ajustes.');
    if (!s.hasBackend) {
      return const AiState(AiStatus.disconnected,
          message: 'Configura el servidor HaDa Dent en Ajustes para usar el Mentor IA.');
    }
    Future.microtask(refresh);
    return const AiState(AiStatus.connecting);
  }

  AiClient? client() {
    final s = ref.read(settingsProvider);
    if (!s.aiEnabled || !s.hasBackend) return null;
    return AiClient(
      baseUrl: s.backendUrl,
      tokenProvider: () async {
        try {
          return (await ref.read(authServiceProvider).validSession())?.token;
        } catch (_) {
          return null;
        }
      },
    );
  }

  Future<void> refresh() async {
    final c = client();
    if (c == null) return;
    state = AiState(AiStatus.connecting, provider: state.provider);
    try {
      final st = await c.status();
      final ok = st['available'] == true;
      state = AiState(
        ok ? AiStatus.available : AiStatus.disconnected,
        provider: '${st['provider'] ?? ''}',
        message: ok ? null : '${st['detail'] ?? 'Sin proveedor de IA configurado en el servidor.'}',
      );
    } on AiUnavailable catch (e) {
      state = AiState(e.status, message: e.message);
    } catch (e) {
      state = AiState(AiStatus.error, message: '$e');
    }
  }

  /// Registra el resultado de una llamada para reflejar el estado real.
  void report(AiUnavailable? e) {
    if (e == null) {
      if (state.status != AiStatus.available) state = AiState(AiStatus.available, provider: state.provider);
    } else {
      state = AiState(e.status, message: e.message, provider: state.provider);
    }
  }
}

final aiProvider = NotifierProvider<AiController, AiState>(AiController.new);
