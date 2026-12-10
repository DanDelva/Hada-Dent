import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/auth/google_auth.dart';
import '../../core/auth/session.dart';
import '../../core/db/entity_store.dart';
import '../../core/drive/drive_api.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/widgets/common.dart';
import 'library_screen.dart';

/// Explorador de Google Drive (solo lectura) para importar documentos a la
/// biblioteca local. Los archivos importados quedan disponibles sin conexión.
class DriveScreen extends ConsumerStatefulWidget {
  const DriveScreen({super.key});
  @override
  ConsumerState<DriveScreen> createState() => _DriveScreenState();
}

class _DriveScreenState extends ConsumerState<DriveScreen> {
  final _clientId = TextEditingController();
  final _search = TextEditingController();
  final _path = <DriveFile>[]; // carpetas abiertas
  DriveView _view = DriveView.myDrive;
  String _query = '';
  bool _connected = false;
  bool _loading = false;
  String? _importing;
  String? _error;
  List<DriveFile> _files = [];
  String? _next;

  @override
  void initState() {
    super.initState();
    final s = ref.read(settingsProvider);
    _clientId.text = s.googleClientId;
    // Si ya se vinculó antes, se intenta sin mostrar nada (Android lo recuerda).
    if (s.driveLinked && s.hasGoogleClient) {
      _load(interactive: false);
    } else if (s.hasGoogleClient && ref.read(googleAuthProvider).usesOfficialButton) {
      // Web: se prepara Google antes del toque para que el navegador no bloquee
      // la ventana de permiso (debe abrirse justo después del clic).
      ref.read(googleAuthProvider).ensureInitialized(s.googleClientId).catchError((Object _) {});
    }
  }

  @override
  void dispose() {
    _clientId.dispose();
    _search.dispose();
    super.dispose();
  }

  String get _folderId => _path.isEmpty ? 'root' : _path.last.id;

  Future<void> _load({bool interactive = false, bool more = false}) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    final api = ref.read(driveApiProvider);
    try {
      if (interactive) {
        await api.connect();
        await ref.read(settingsProvider.notifier).update((x) => x.copyWith(driveLinked: true));
      }
      final page = await api.list(folderId: _folderId, view: _view, search: _query, pageToken: more ? _next : null);
      if (!mounted) return;
      setState(() {
        _connected = true;
        _files = more ? [..._files, ...page.files] : page.files;
        _next = page.nextPageToken;
      });
    } on DriveNotLinked {
      if (mounted) setState(() => _connected = false);
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = describeGoogleError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(DriveFile folder) {
    _path.add(folder);
    _load();
  }

  void _goTo(int depth) {
    _path.removeRange(depth, _path.length);
    _load();
  }

  Future<void> _import(DriveFile f) async {
    setState(() => _importing = f.id);
    try {
      final bytes = await ref.read(driveApiProvider).download(f);
      final hasText = await saveLibraryDocument(ref, f.importName, bytes, driveId: f.id);
      if (mounted) {
        toast(context, hasText ? '"${f.importName}" se agregó a tu biblioteca.' : '"${f.importName}" se agregó. Para buscar en el PDF, indéxalo en el servidor.');
      }
    } on AuthException catch (e) {
      if (mounted) toast(context, e.message);
    } finally {
      if (mounted) setState(() => _importing = null);
    }
  }

  Future<void> _unlink() async {
    await ref.read(googleAuthProvider).unlinkDrive();
    await ref.read(settingsProvider.notifier).update((x) => x.copyWith(driveLinked: false));
    if (!mounted) return;
    setState(() {
      _connected = false;
      _files = [];
      _path.clear();
    });
    toast(context, 'Google Drive desvinculado. Tus documentos importados siguen en la biblioteca.');
  }

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(settingsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Google Drive'),
        actions: [
          if (_connected)
            PopupMenuButton<String>(
              onSelected: (_) => _unlink(),
              itemBuilder: (_) => const [PopupMenuItem(value: 'unlink', child: Text('Desvincular Google Drive'))],
            ),
        ],
      ),
      body: !GoogleAuth.platformSupported
          ? const EmptyState(
              icon: Icons.add_to_drive_rounded,
              title: 'Disponible en Android y en la web',
              message: 'En este equipo usa "Importar → Desde este dispositivo" y elige la carpeta de Google Drive para escritorio.',
            )
          : !s.hasGoogleClient
              ? _setup(context)
              : !_connected
                  ? _connect(context)
                  : _browser(context),
    );
  }

  /// Falta el Client ID web de Google: se explica cómo obtenerlo (gratis).
  Widget _setup(BuildContext context) => PageBody(children: [
        const Text('Para leer tu Google Drive, HaDa Dent necesita el ID de cliente web de tu proyecto de Google '
            '(el mismo de "Continuar con Google"). Todo es gratuito.'),
        const SizedBox(height: 8),
        const Text('1. En Google Cloud Console (el proyecto de tu Firebase) habilita "Google Drive API".\n'
            '2. Copia el ID de cliente web: Firebase → Authentication → Google → Configuración del SDK web.\n'
            '3. Pégalo aquí. Detalles en docs/INSTALL.md.'),
        const SizedBox(height: 12),
        TextField(
          controller: _clientId,
          decoration: const InputDecoration(labelText: 'Client ID web de Google', helperText: 'Termina en .apps.googleusercontent.com'),
        ),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton(
            onPressed: () async {
              final id = _clientId.text.trim();
              if (!id.endsWith('.apps.googleusercontent.com')) {
                return toast(context, 'Ese no parece un ID de cliente de Google.');
              }
              await ref.read(settingsProvider.notifier).update((x) => x.copyWith(googleClientId: id));
            },
            child: const Text('Guardar'),
          ),
        ),
      ]);

  Widget _connect(BuildContext context) => PageBody(children: [
        EmptyState(
          icon: Icons.add_to_drive_rounded,
          title: 'Vincula tu Google Drive',
          message: 'Podrás explorar tus carpetas e importar PDF, Word, PowerPoint, Documentos, Presentaciones y Hojas '
              'de Google. HaDa Dent solo pide permiso de lectura: nunca modifica ni borra nada en tu Drive.',
          action: FilledButton.icon(
            onPressed: _loading ? null : () => _load(interactive: true),
            icon: _loading
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.link_rounded),
            label: const Text('Conectar Google Drive'),
          ),
        ),
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: HadaColors.red))),
        const DisclaimerBanner('El permiso se guarda solo en memoria mientras usas la app. Puedes desvincularlo cuando quieras.'),
      ]);

  Widget _browser(BuildContext context) {
    final imported = {
      for (final d in ref.watch(docsProvider(T.document)).value ?? const <Doc>[])
        if (d.data['driveId'] != null) '${d.data['driveId']}',
    };
    return RefreshIndicator(
      onRefresh: () => _load(),
      child: PageBody(children: [
        TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: 'Buscar en tu Drive',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Limpiar',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _search.clear();
                      _query = '';
                      _load();
                    },
                  ),
          ),
          onSubmitted: (v) {
            _query = v.trim();
            _load();
          },
        ),
        const SizedBox(height: 10),
        if (_query.isEmpty)
          SegmentedButton<DriveView>(
            segments: const [
              ButtonSegment(value: DriveView.myDrive, label: Text('Mi unidad'), icon: Icon(Icons.folder_rounded)),
              ButtonSegment(value: DriveView.sharedWithMe, label: Text('Compartidos'), icon: Icon(Icons.people_rounded)),
            ],
            selected: {_view},
            onSelectionChanged: (v) {
              _view = v.first;
              _path.clear();
              _load();
            },
          ),
        if (_query.isEmpty && _path.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
              TextButton(onPressed: () => _goTo(0), child: Text(_view == DriveView.myDrive ? 'Mi unidad' : 'Compartidos')),
              for (var i = 0; i < _path.length; i++) ...[
                const Icon(Icons.chevron_right_rounded, size: 18),
                TextButton(onPressed: i == _path.length - 1 ? null : () => _goTo(i + 1), child: Text(_path[i].name)),
              ],
            ]),
          ),
        if (_query.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 4), child: Text('Resultados para "$_query"')),
        if (_error != null) Padding(padding: const EdgeInsets.all(8), child: Text(_error!, style: const TextStyle(color: HadaColors.red))),
        if (_loading && _files.isEmpty) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
        if (!_loading && _files.isEmpty && _error == null)
          const EmptyState(icon: Icons.folder_open_rounded, title: 'Nada por aquí', message: 'No hay documentos compatibles en esta carpeta.'),
        for (final f in _files) _tile(f, imported.contains(f.id)),
        if (_next != null)
          Center(
            child: TextButton(onPressed: _loading ? null : () => _load(more: true), child: const Text('Cargar más')),
          ),
      ]),
    );
  }

  Widget _tile(DriveFile f, bool imported) {
    final busy = _importing == f.id;
    final tooBig = (f.size ?? 0) > DriveApi.maxBytes;
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(_icon(f), color: f.isFolder ? HadaColors.amber : HadaColors.blue),
        title: Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis),
        subtitle: f.isFolder
            ? const Text('Carpeta')
            : Text([
                _kind(f),
                if (f.size != null) '${(f.size! / 1024).toStringAsFixed(0)} KB',
                if (f.modified != null) fmtDate(f.modified!.toLocal()),
                if (tooBig) 'supera 25 MB',
                if (imported) 'en tu biblioteca',
              ].join(' · ')),
        trailing: f.isFolder
            ? const Icon(Icons.chevron_right_rounded)
            : busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
                : IconButton(
                    tooltip: imported ? 'Actualizar desde Drive' : 'Importar a la biblioteca',
                    icon: Icon(imported ? Icons.sync_rounded : Icons.download_rounded),
                    onPressed: tooBig || _importing != null ? null : () => _import(f),
                  ),
        onTap: f.isFolder ? () => _open(f) : (tooBig || _importing != null ? null : () => _import(f)),
      ),
    );
  }

  static IconData _icon(DriveFile f) => switch (f.mimeType) {
        DriveFile.folderMime => Icons.folder_rounded,
        'application/pdf' => Icons.picture_as_pdf_rounded,
        'application/vnd.google-apps.presentation' ||
        'application/vnd.openxmlformats-officedocument.presentationml.presentation' =>
          Icons.slideshow_rounded,
        'application/vnd.google-apps.spreadsheet' || 'text/csv' => Icons.table_chart_rounded,
        _ => Icons.description_rounded,
      };

  static String _kind(DriveFile f) => switch (f.mimeType) {
        'application/vnd.google-apps.document' => 'Documento de Google → Word',
        'application/vnd.google-apps.presentation' => 'Presentación de Google → PowerPoint',
        'application/vnd.google-apps.spreadsheet' => 'Hoja de Google → CSV',
        _ => f.importName.split('.').last.toUpperCase(),
      };
}
