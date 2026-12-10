import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../app/glass.dart';
import '../db/database.dart';
import '../db/entity_store.dart';
import '../providers.dart';

/// Archivos binarios locales.
class BlobStore {
  BlobStore(this.db);
  final AppDatabase db;

  Future<String> save(Uint8List bytes, {String mime = 'application/octet-stream', String name = ''}) async {
    final id = EntityStore.newId();
    await db.into(db.blobs).insert(BlobsCompanion.insert(
          id: id,
          bytes: bytes,
          mime: Value(mime),
          name: Value(name),
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ));
    return id;
  }

  Future<BlobRow?> get(String id) => (db.select(db.blobs)..where((b) => b.id.equals(id))).getSingleOrNull();
  Future<void> delete(String id) => (db.delete(db.blobs)..where((b) => b.id.equals(id))).go();
}

final blobStoreProvider = Provider<BlobStore>((ref) => BlobStore(ref.watch(databaseProvider)));
final blobProvider = FutureProvider.family<BlobRow?, String>((ref, id) => ref.watch(blobStoreProvider).get(id));

String mimeFor(String name) {
  final n = name.toLowerCase();
  if (n.endsWith('.png')) return 'image/png';
  if (n.endsWith('.jpg') || n.endsWith('.jpeg')) return 'image/jpeg';
  if (n.endsWith('.webp')) return 'image/webp';
  if (n.endsWith('.pdf')) return 'application/pdf';
  if (n.endsWith('.txt') || n.endsWith('.md')) return 'text/plain';
  if (n.endsWith('.docx')) return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
  if (n.endsWith('.pptx')) return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
  if (n.endsWith('.csv')) return 'text/csv';
  if (n.endsWith('.xlsx')) return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
  if (n.endsWith('.json')) return 'application/json';
  return 'application/octet-stream';
}

/// Elige una imagen (cámara o galería) y la guarda comprimida. Devuelve el
/// id del blob o null si se canceló.
Future<String?> pickImageBlob(BuildContext context, WidgetRef ref, {bool allowCamera = true}) async {
  ImageSource? src = ImageSource.gallery;
  if (allowCamera) {
    src = await showModalBottomSheet<ImageSource>(
      context: context,
      builder: (c) => Glass(
        strong: true,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        child: SafeArea(
        child: Wrap(children: [
          ListTile(
              leading: const Icon(Icons.photo_camera_rounded),
              title: const Text('Cámara'),
              onTap: () => Navigator.pop(c, ImageSource.camera)),
          ListTile(
              leading: const Icon(Icons.photo_library_rounded),
              title: const Text('Galería / archivo'),
              onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ]),
      )),
    );
    if (src == null) return null;
  }
  try {
    final x = await ImagePicker().pickImage(source: src, maxWidth: 1800, imageQuality: 82);
    if (x == null) return null;
    final bytes = await x.readAsBytes();
    return await ref.read(blobStoreProvider).save(bytes, mime: mimeFor(x.name), name: x.name);
  } catch (e) {
    // Plataformas sin cámara/galería (p. ej. Linux): selector de archivos.
    final f = await FilePicker.pickFile(type: FileType.image);
    if (f == null) return null;
    final bytes = await f.xFile.readAsBytes();
    return ref.read(blobStoreProvider).save(bytes, mime: mimeFor(f.name), name: f.name);
  }
}

/// Guarda o comparte un archivo generado. En escritorio/web abre "Guardar
/// como"; en móvil usa la hoja de compartir del sistema.
Future<bool> saveOrShare(BuildContext context, Uint8List bytes, String fileName) async {
  final mime = mimeFor(fileName);
  final platform = Theme.of(context).platform;
  final mobile = platform == TargetPlatform.android || platform == TargetPlatform.iOS;
  try {
    if (!mobile) {
      final uri = await FilePicker.saveFile(fileName: fileName, bytes: bytes, mimeType: mime, dialogTitle: 'Guardar archivo');
      return uri != null;
    }
    final r = await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: fileName, mimeType: mime)], fileNameOverrides: [fileName]));
    return r.status != ShareResultStatus.unavailable;
  } catch (_) {
    final r = await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: fileName, mimeType: mime)], fileNameOverrides: [fileName]));
    return r.status != ShareResultStatus.unavailable;
  }
}

/// Miniatura de un blob de imagen.
class BlobImage extends ConsumerWidget {
  const BlobImage(this.blobId, {super.key, this.fit = BoxFit.cover, this.width, this.height});
  final String? blobId;
  final BoxFit fit;
  final double? width;
  final double? height;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final placeholder = Container(
      width: width,
      height: height,
      color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.08),
      child: const Icon(Icons.image_outlined),
    );
    if (blobId == null) return placeholder;
    final b = ref.watch(blobProvider(blobId!));
    return b.when(
      data: (row) => row == null ? placeholder : Image.memory(row.bytes, fit: fit, width: width, height: height, gaplessPlayback: true),
      loading: () => SizedBox(width: width, height: height),
      error: (_, _) => placeholder,
    );
  }
}
