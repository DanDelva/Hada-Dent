import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:printing/printing.dart';

import '../../app/theme.dart';
import '../../app/glass.dart';
import '../../core/ai/ai_service.dart';
import '../../core/auth/google_auth.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/util/doc_text.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';

const libraryExtensions = ['pdf', 'txt', 'md', 'docx', 'pptx', 'csv'];
const maxDocBytes = 25 * 1024 * 1024;

/// Guarda un documento en la biblioteca local y extrae su texto para búsqueda.
/// Si [driveId] coincide con un documento ya importado de Drive, lo actualiza.
/// Devuelve `true` si se pudo extraer texto.
Future<bool> saveLibraryDocument(WidgetRef ref, String name, Uint8List bytes, {String? driveId, String? boardId}) async {
  final store = ref.read(storeProvider);
  final blobs = ref.read(blobStoreProvider);
  final existing = driveId == null
      ? null
      : (await store.all(T.document)).where((d) => d.data['driveId'] == driveId).firstOrNull;
  final blob = await blobs.save(bytes, mime: mimeFor(name), name: name);
  final text = extractText(name, bytes);
  await store.put(
    T.document,
    {
      ...?existing?.data,
      'name': name,
      'blobId': blob,
      'mime': mimeFor(name),
      'size': bytes.length,
      'text': text,
      'indexed': false,
      'tags': existing?.data['tags'] ?? <String>[],
      if (driveId != null) ...{'source': 'drive', 'driveId': driveId},
      'boardId': ?boardId,
    },
    id: existing?.id,
  );
  if (existing != null && existing.data['blobId'] != null && existing.data['blobId'] != blob) {
    await blobs.delete('${existing.data['blobId']}');
  }
  return text != null;
}

/// Biblioteca personal: documentos guardados en el dispositivo y, si se
/// desea, indexados en el servidor para el Mentor IA (RAG).
class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  Future<void> _importFromDevice(BuildContext context, WidgetRef ref) async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: libraryExtensions);
    if (f == null) return;
    final bytes = await f.xFile.readAsBytes();
    if (bytes.length > maxDocBytes) {
      if (context.mounted) toast(context, 'El archivo supera 25 MB.');
      return;
    }
    final hasText = await saveLibraryDocument(ref, f.name, bytes);
    if (context.mounted) {
      toast(context, hasText ? 'Documento guardado y disponible para búsqueda local.' : 'Documento guardado. Para búsqueda en PDF, indéxalo en el servidor.');
    }
  }

  /// Elige el origen: este dispositivo o Google Drive (Android y web).
  Future<void> _import(BuildContext context, WidgetRef ref) async {
    if (!GoogleAuth.platformSupported) return _importFromDevice(context, ref);
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Glass(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              ListTile(
                leading: const Icon(Icons.phone_android_rounded),
                title: const Text('Desde este dispositivo'),
                subtitle: const Text('Archivos, descargas o la nube del sistema'),
                onTap: () => Navigator.pop(c, 'device'),
              ),
              ListTile(
                leading: const Icon(Icons.add_to_drive_rounded),
                title: const Text('Desde Google Drive'),
                subtitle: const Text('Explora tu Drive y elige documentos'),
                onTap: () => Navigator.pop(c, 'drive'),
              ),
            ]),
          ),
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 'device':
        await _importFromDevice(context, ref);
      case 'drive':
        context.go('/learn/library/drive');
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ai = ref.watch(aiProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Biblioteca')),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _import(context, ref), icon: const Icon(Icons.upload_file_rounded), label: const Text('Importar')),
      body: DocsBuilder(
        type: T.document,
        builder: (context, docs) => PageBody(children: [
          const Text('PDF, DOCX, PPTX, TXT, CSV o Markdown (también desde Google Drive). Se guardan en tu dispositivo y funcionan sin conexión. '
              'Respeta los derechos de autor: importa solo material que puedas usar.'),
          const SizedBox(height: 8),
          if (!ai.usable)
            const DisclaimerBanner('El Mentor IA no está disponible: los documentos se usan para búsqueda local. Puedes indexarlos en el servidor cuando haya conexión.'),
          if (docs.isEmpty)
            EmptyState(
              icon: Icons.local_library_outlined,
              title: 'Tu biblioteca está vacía',
              message: 'Importa apuntes, guías o artículos para consultarlos y preguntarle al Mentor.',
              action: FilledButton.icon(onPressed: () => _import(context, ref), icon: const Icon(Icons.upload_file_rounded), label: const Text('Importar documento')),
            ),
          for (final d in docs)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(_iconFor('${d.data['name']}'), color: HadaColors.blue),
                title: Text('${d.data['name']}'),
                subtitle: Text([
                  '${(toInt(d.data['size']) / 1024).toStringAsFixed(0)} KB',
                  d.data['text'] != null ? 'búsqueda local' : 'sin texto local',
                  if (d.data['source'] == 'drive') 'de Google Drive',
                  if (d.data['indexed'] == true) 'indexado para IA',
                ].join(' · ')),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) => _action(context, ref, d, v),
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'open', child: Text('Abrir')),
                    PopupMenuItem(value: 'index', enabled: ai.usable, child: const Text('Indexar para el Mentor IA')),
                    const PopupMenuItem(value: 'share', child: Text('Exportar / compartir')),
                    const PopupMenuItem(value: 'delete', child: Text('Eliminar')),
                  ],
                ),
                onTap: () => _action(context, ref, d, 'open'),
              ),
            ),
        ]),
      ),
    );
  }

  IconData _iconFor(String name) => switch (name.toLowerCase().split('.').last) {
        'pdf' => Icons.picture_as_pdf_rounded,
        'docx' => Icons.description_rounded,
        'pptx' => Icons.slideshow_rounded,
        'csv' => Icons.table_chart_rounded,
        _ => Icons.article_rounded,
      };

  Future<void> _action(BuildContext context, WidgetRef ref, Doc d, String v) async {
    final blob = await ref.read(blobStoreProvider).get('${d.data['blobId']}');
    if (!context.mounted) return;
    switch (v) {
      case 'open':
        if (blob == null) return toast(context, 'Archivo no disponible en este dispositivo.');
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => DocumentViewer(name: '${d.data['name']}', bytes: blob.bytes, text: d.data['text'] as String?)));
      case 'index':
        if (blob == null) return toast(context, 'Archivo no disponible en este dispositivo.');
        final client = ref.read(aiProvider.notifier).client();
        if (client == null) return toast(context, 'Configura el servidor y activa la IA en Ajustes.');
        toast(context, 'Enviando al servidor…');
        try {
          final r = await client.uploadDocument('${d.data['name']}', blob.bytes);
          await ref.read(storeProvider).put(T.document, {...d.data, 'indexed': true, 'serverId': r['id'], 'chunks': r['chunks']}, id: d.id);
          if (context.mounted) toast(context, 'Indexado: ${r['chunks'] ?? '?'} fragmentos.');
        } on AiUnavailable catch (e) {
          ref.read(aiProvider.notifier).report(e);
          if (context.mounted) toast(context, e.message);
        }
      case 'share':
        if (blob == null) return;
        await saveOrShare(context, blob.bytes, '${d.data['name']}');
      case 'delete':
        if (await confirm(context, '¿Eliminar "${d.data['name']}"?')) {
          await ref.read(blobStoreProvider).delete('${d.data['blobId']}');
          await ref.read(storeProvider).delete(d.id);
        }
    }
  }
}

/// Visor: PDF rasterizado página por página (pdfium/pdf.js vía `printing`)
/// o texto plano extraído.
class DocumentViewer extends StatelessWidget {
  const DocumentViewer({super.key, required this.name, required this.bytes, this.text});
  final String name;
  final Uint8List bytes;
  final String? text;

  @override
  Widget build(BuildContext context) {
    final isPdf = name.toLowerCase().endsWith('.pdf');
    return Scaffold(
      appBar: AppBar(title: Text(name, overflow: TextOverflow.ellipsis)),
      body: isPdf
          ? _PdfPages(bytes: bytes)
          : PageBody(children: [
              SelectableText(text ?? 'No se pudo extraer texto de este archivo. Usa "Exportar / compartir" para abrirlo con otra aplicación.'),
            ]),
    );
  }
}

class _PdfPages extends StatefulWidget {
  const _PdfPages({required this.bytes});
  final Uint8List bytes;
  @override
  State<_PdfPages> createState() => _PdfPagesState();
}

class _PdfPagesState extends State<_PdfPages> {
  final _pages = <Uint8List>[];
  Object? _error;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    _render();
  }

  Future<void> _render() async {
    try {
      await for (final page in Printing.raster(widget.bytes, dpi: 110)) {
        final png = await page.toPng();
        if (!mounted) return;
        setState(() => _pages.add(png));
      }
    } catch (e) {
      _error = e;
    }
    if (mounted) setState(() => _done = true);
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null && _pages.isEmpty) {
      return EmptyState(icon: Icons.error_outline_rounded, title: 'No se pudo mostrar el PDF', message: '$_error');
    }
    return InteractiveViewer(
      maxScale: 5,
      child: ListView.builder(
        padding: const EdgeInsets.all(12),
        itemCount: _pages.length + (_done ? 0 : 1),
        itemBuilder: (c, i) => i == _pages.length
            ? const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
            : Center(
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  constraints: const BoxConstraints(maxWidth: 900),
                  decoration: BoxDecoration(boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 8)]),
                  child: Image.memory(_pages[i]),
                ),
              ),
      ),
    );
  }
}
