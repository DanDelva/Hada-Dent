import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/google_auth.dart';
import '../auth/session.dart';
import '../settings.dart';

/// Archivo o carpeta de Google Drive.
class DriveFile {
  const DriveFile({required this.id, required this.name, required this.mimeType, this.size, this.modified});

  factory DriveFile.fromJson(Map<String, dynamic> j) => DriveFile(
        id: j['id'] as String,
        name: (j['name'] as String?) ?? 'Sin nombre',
        mimeType: (j['mimeType'] as String?) ?? '',
        size: int.tryParse('${j['size'] ?? ''}'),
        modified: DateTime.tryParse('${j['modifiedTime'] ?? ''}'),
      );

  final String id;
  final String name;
  final String mimeType;

  /// Tamaño en bytes (Drive no lo informa para Documentos/Presentaciones de Google).
  final int? size;
  final DateTime? modified;

  static const folderMime = 'application/vnd.google-apps.folder';

  /// Formatos de Google que se exportan a un archivo que la biblioteca entiende.
  static const exports = {
    'application/vnd.google-apps.document': ('application/vnd.openxmlformats-officedocument.wordprocessingml.document', 'docx'),
    'application/vnd.google-apps.presentation': ('application/vnd.openxmlformats-officedocument.presentationml.presentation', 'pptx'),
    'application/vnd.google-apps.spreadsheet': ('text/csv', 'csv'),
  };

  /// Archivos normales que la biblioteca puede guardar, con su extensión.
  static const direct = {
    'application/pdf': 'pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document': 'docx',
    'application/vnd.openxmlformats-officedocument.presentationml.presentation': 'pptx',
    'text/plain': 'txt',
    'text/markdown': 'md',
    'text/csv': 'csv',
  };

  bool get isFolder => mimeType == folderMime;
  bool get isGoogleFormat => exports.containsKey(mimeType);
  bool get importable => !isFolder && (isGoogleFormat || direct.containsKey(mimeType));

  /// Nombre con el que se guarda en la biblioteca (con la extensión correcta).
  String get importName {
    final ext = exports[mimeType]?.$2 ?? direct[mimeType];
    if (ext == null || name.toLowerCase().endsWith('.$ext')) return name;
    return '$name.$ext';
  }
}

/// Página de resultados de Drive.
class DrivePage {
  const DrivePage(this.files, this.nextPageToken);
  final List<DriveFile> files;
  final String? nextPageToken;
}

enum DriveView { myDrive, sharedWithMe }

/// Escapa un texto para usarlo entre comillas simples en una consulta de Drive.
String driveQuoted(String s) => "'${s.replaceAll(r'\', r'\\').replaceAll("'", r"\'")}'";

/// Consulta de la API de Drive v3 para listar una carpeta, una vista o una búsqueda.
String driveQuery({String folderId = 'root', DriveView view = DriveView.myDrive, String? search}) {
  final mimes = [DriveFile.folderMime, ...DriveFile.exports.keys, ...DriveFile.direct.keys]
      .map((m) => 'mimeType = ${driveQuoted(m)}')
      .join(' or ');
  final where = <String>['trashed = false', '($mimes)'];
  final q = search?.trim() ?? '';
  if (q.isNotEmpty) {
    where.add('name contains ${driveQuoted(q)}');
  } else if (view == DriveView.sharedWithMe && folderId == 'root') {
    where.add('sharedWithMe = true');
  } else {
    where.add('${driveQuoted(folderId)} in parents');
  }
  return where.join(' and ');
}

/// Cliente mínimo y de solo lectura de Google Drive (REST v3, sin costo).
///
/// El token de acceso lo da [token]; si Drive responde 401 se pide uno nuevo una vez.
class DriveApi {
  DriveApi(this._token, {Dio? dio})
      : _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 15), receiveTimeout: const Duration(minutes: 2)));

  final Future<String> Function({required bool interactive, bool refresh}) _token;
  final Dio _dio;
  static const _base = 'https://www.googleapis.com/drive/v3';
  static const maxBytes = 25 * 1024 * 1024;

  /// Pide al usuario el permiso de Drive (debe llamarse desde un toque).
  Future<void> connect() => _token(interactive: true);

  Future<Response<T>> _get<T>(String path, {Map<String, dynamic>? query, ResponseType? type}) async {
    Future<Response<T>> call(String t) => _dio.get<T>('$_base$path',
        queryParameters: query, options: Options(headers: {'Authorization': 'Bearer $t'}, responseType: type));
    try {
      try {
        return await call(await _token(interactive: false));
      } on DioException catch (e) {
        if (e.response?.statusCode != 401) rethrow;
        return await call(await _token(interactive: false, refresh: true));
      }
    } on DioException catch (e) {
      throw AuthException(driveErrorEs(e));
    }
  }

  Future<DrivePage> list({String folderId = 'root', DriveView view = DriveView.myDrive, String? search, String? pageToken}) async {
    final r = await _get<Map<String, dynamic>>('/files', query: {
      'q': driveQuery(folderId: folderId, view: view, search: search),
      'fields': 'nextPageToken,files(id,name,mimeType,size,modifiedTime)',
      'pageSize': 100,
      if ((search ?? '').trim().isEmpty) 'orderBy': 'folder,name_natural',
      'pageToken': ?pageToken,
    });
    final d = r.data ?? const {};
    final files = [for (final f in (d['files'] as List? ?? const [])) DriveFile.fromJson((f as Map).cast<String, dynamic>())];
    return DrivePage(files, d['nextPageToken'] as String?);
  }

  /// Descarga el archivo (o lo exporta, si es un formato de Google).
  Future<Uint8List> download(DriveFile f) async {
    if (!f.importable) throw AuthException('Ese formato no se puede importar.');
    if ((f.size ?? 0) > maxBytes) throw AuthException('El archivo supera 25 MB.');
    final export = DriveFile.exports[f.mimeType];
    final r = export != null
        ? await _get<List<int>>('/files/${f.id}/export', query: {'mimeType': export.$1}, type: ResponseType.bytes)
        : await _get<List<int>>('/files/${f.id}', query: {'alt': 'media'}, type: ResponseType.bytes);
    final bytes = Uint8List.fromList(r.data ?? const []);
    if (bytes.length > maxBytes) throw AuthException('El archivo supera 25 MB.');
    return bytes;
  }
}

/// Errores de la API de Drive en español.
String driveErrorEs(DioException e) {
  final data = e.response?.data;
  var reason = '';
  var message = '';
  if (data is Map && data['error'] is Map) {
    final err = data['error'] as Map;
    message = '${err['message'] ?? ''}';
    final errors = err['errors'];
    if (errors is List && errors.isNotEmpty && errors.first is Map) reason = '${(errors.first as Map)['reason'] ?? ''}';
  }
  return switch (e.response?.statusCode) {
    null => 'No hay conexión con Google Drive. Revisa tu internet.',
    401 => 'El permiso de Google Drive expiró. Vuelve a conectar Drive.',
    403 when reason == 'accessNotConfigured' || message.contains('has not been used') || message.contains('disabled') =>
      'Habilita la "Google Drive API" en Google Cloud Console para tu proyecto (es gratis).',
    403 when reason.contains('RateLimit') || reason == 'userRateLimitExceeded' => 'Demasiadas solicitudes a Drive. Espera un momento.',
    403 when reason == 'exportSizeLimitExceeded' => 'Google no permite exportar un documento tan grande; descárgalo como PDF desde Drive.',
    403 => 'Google Drive negó el acceso a ese archivo.',
    404 => 'El archivo ya no existe en tu Drive.',
    _ => 'Error de Google Drive (${e.response?.statusCode}).',
  };
}

final driveApiProvider = Provider<DriveApi>((ref) {
  final google = ref.watch(googleAuthProvider);
  return DriveApi(({required bool interactive, bool refresh = false}) =>
      google.driveToken(ref.read(settingsProvider).googleClientId, interactive: interactive, refresh: refresh));
});
