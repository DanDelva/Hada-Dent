import 'dart:math' as math;
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/glass.dart';
import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/util/files.dart';
import '../../core/widgets/common.dart';
import '../library/library_screen.dart';
import '../study/study_screen.dart';
import 'boards_logic.dart';

/// Tamaño máximo de una imagen del organizador.
const maxBoardImageBytes = 15 * 1024 * 1024;

const _ink = Color(0xFF1F2937);
const _trayColor = Color(0xFF64748B);

String _size(num bytes) {
  if (bytes >= 1024 * 1024) return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  if (bytes >= 1024) return '${(bytes / 1024).round()} KB';
  return '$bytes B';
}

Color _docColor(String ext) => switch (ext) {
  'pdf' => HadaColors.red,
  'docx' || 'doc' => HadaColors.blue,
  'pptx' => HadaColors.amber,
  'csv' => HadaColors.green,
  _ => HadaColors.teal,
};

IconData _docIcon(String ext) => switch (ext) {
  'pdf' => Icons.picture_as_pdf_rounded,
  'pptx' => Icons.slideshow_rounded,
  'csv' => Icons.table_chart_rounded,
  'md' || 'txt' => Icons.notes_rounded,
  _ => Icons.description_rounded,
};

/// Color pastel de una nota según su tipo, si no tiene uno propio.
int _noteDefault(BoardItem i) => switch ('${i.data['kind']}') {
  'map' => cardColors[1],
  'open' => cardColors[2],
  _ => cardColors[0],
};

/// Organizador visual: tableros con los documentos de la Biblioteca, las
/// notas de Estudio y las imágenes que subas. Todo local.
class VisualBoardScreen extends ConsumerStatefulWidget {
  const VisualBoardScreen({super.key});

  @override
  ConsumerState<VisualBoardScreen> createState() => _VisualBoardScreenState();
}

class _VisualBoardScreenState extends ConsumerState<VisualBoardScreen> {
  BoardKind? _kind;
  String _query = '';
  bool _mosaic = false;
  bool _searching = false;
  String? _lastTarget;

  EntityStore get _store => ref.read(storeProvider);

  @override
  Widget build(BuildContext context) {
    final boards = sortBoards(ref.watch(docsProvider(T.board)).value ?? const []);
    final all = collectItems(
      documents: ref.watch(docsProvider(T.document)).value ?? const [],
      notes: ref.watch(docsProvider(T.studyNote)).value ?? const [],
      images: ref.watch(docsProvider(T.boardImage)).value ?? const [],
    );
    final items = filterItems(all, kind: _kind, query: _query);
    final ids = {for (final b in boards) b.id};

    return Scaffold(
      appBar: AppBar(
        title: _searching
            ? TextField(
                autofocus: true,
                decoration: const InputDecoration(hintText: 'Buscar en tus tableros', border: InputBorder.none, filled: false),
                onChanged: (v) => setState(() => _query = v),
              )
            : const Text('Organizador visual'),
        actions: [
          IconButton(
            tooltip: _searching ? 'Cerrar búsqueda' : 'Buscar',
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) _query = '';
            }),
          ),
          IconButton(
            tooltip: _mosaic ? 'Ver en columnas' : 'Ver en mosaico',
            icon: Icon(_mosaic ? Icons.view_week_rounded : Icons.grid_view_rounded),
            onPressed: () => setState(() => _mosaic = !_mosaic),
          ),
          IconButton(tooltip: 'Nuevo tablero', icon: const Icon(Icons.dashboard_customize_rounded), onPressed: () => _editBoard(boards)),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(onPressed: () => _add(boards), icon: const Icon(Icons.add_rounded), label: const Text('Agregar')),
      body: Column(
        children: [
          _filters(filterItems(all, query: _query)),
          Expanded(
            child: all.isEmpty && boards.isEmpty
                ? _empty(boards)
                : _mosaic
                ? _mosaicView(items, boards, ids)
                : _columnsView(all, items, boards, ids),
          ),
        ],
      ),
    );
  }

  // ───────────────────────── Filtros y estados ─────────────────────────

  Widget _filters(List<BoardItem> base) {
    Widget chip(BoardKind? k, String label, IconData icon) {
      final n = k == null ? base.length : base.where((i) => i.kind == k).length;
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(avatar: Icon(icon, size: 18), label: Text('$label · $n'), selected: _kind == k, onSelected: (_) => setState(() => _kind = k)),
      );
    }

    return Align(
      alignment: Alignment.centerLeft,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Row(
          children: [
            chip(null, 'Todo', Icons.apps_rounded),
            chip(BoardKind.document, boardKindLabels[BoardKind.document]!, Icons.description_rounded),
            chip(BoardKind.note, boardKindLabels[BoardKind.note]!, Icons.sticky_note_2_rounded),
            chip(BoardKind.image, boardKindLabels[BoardKind.image]!, Icons.image_rounded),
          ],
        ),
      ),
    );
  }

  Widget _empty(List<Doc> boards) => PageBody(
    children: [
      EmptyState(
        icon: Icons.dashboard_customize_rounded,
        title: 'Organiza tus materiales a la vista',
        message:
            'Sube documentos, imágenes o escribe notas y acomódalos en tableros por materia, '
            'tema o examen. Mantén pulsada una tarjeta para arrastrarla a otro tablero.',
        action: Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.icon(onPressed: () => _add(boards), icon: const Icon(Icons.add_rounded), label: const Text('Agregar')),
            OutlinedButton.icon(onPressed: () => _editBoard(boards), icon: const Icon(Icons.dashboard_customize_rounded), label: const Text('Crear tablero')),
          ],
        ),
      ),
      const DisclaimerBanner(
        'Las imágenes y los documentos se guardan solo en este dispositivo. '
        'No subas fotos que permitan identificar a un paciente.',
      ),
    ],
  );

  // ───────────────────────── Vista en columnas ─────────────────────────

  Widget _columnsView(List<BoardItem> all, List<BoardItem> items, List<Doc> boards, Set<String> ids) {
    return LayoutBuilder(
      builder: (context, c) {
        final w = math.min(320.0, c.maxWidth * 0.82);
        return ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.fromLTRB(16, 0, 4, 88),
          children: [
            _column(null, 'Bandeja', _trayColor, itemsOf(items, null, ids), all, boards, ids, w),
            for (var i = 0; i < boards.length; i++)
              _column(
                boards[i],
                '${boards[i].data['name'] ?? 'Tablero'}',
                _boardColor(boards[i]),
                itemsOf(items, boards[i].id, ids),
                all,
                boards,
                ids,
                w,
                index: i,
              ),
            SizedBox(
              width: math.min(200.0, w * 0.7),
              child: Padding(
                padding: const EdgeInsets.only(right: 12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(26),
                  onTap: () => _editBoard(boards),
                  child: Glass(
                    shadow: false,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.add_circle_outline_rounded, size: 36, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(height: 8),
                          const Text('Nuevo tablero', style: TextStyle(fontWeight: FontWeight.w700)),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Color _boardColor(Doc b) => Color((b.data['color'] as num?)?.toInt() ?? boardColors.first);

  Widget _column(
    Doc? board,
    String title,
    Color color,
    List<BoardItem> list,
    List<BoardItem> all,
    List<Doc> boards,
    Set<String> ids,
    double width, {
    int index = 0,
  }) {
    final byId = {for (final i in all) i.id: i};
    String? current(BoardItem i) => ids.contains(i.boardId) ? i.boardId : null;
    return SizedBox(
      width: width,
      child: Padding(
        padding: const EdgeInsets.only(right: 12),
        child: DragTarget<String>(
          onWillAcceptWithDetails: (d) {
            final it = byId[d.data];
            return it != null && current(it) != board?.id;
          },
          onAcceptWithDetails: (d) async {
            final it = byId[d.data];
            if (it == null) return;
            await moveItem(_store, it, board?.id);
            if (mounted) toast(context, 'Movido a $title');
          },
          builder: (context, candidate, _) {
            final hover = candidate.isNotEmpty;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              foregroundDecoration: BoxDecoration(
                borderRadius: BorderRadius.circular(26),
                border: Border.all(color: hover ? color : Colors.transparent, width: 2),
              ),
              child: Glass(
                shadow: false,
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 4, 6),
                      child: Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          Text('${list.length}', style: Theme.of(context).textTheme.labelMedium),
                          if (board != null)
                            IconButton(
                              tooltip: 'Opciones del tablero',
                              icon: const Icon(Icons.more_vert_rounded, size: 20),
                              onPressed: () => _boardMenu(board, index, boards, all),
                            )
                          else
                            const SizedBox(width: 12, height: 48),
                        ],
                      ),
                    ),
                    Container(
                      height: 3,
                      margin: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(2)),
                    ),
                    Expanded(
                      child: list.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(20),
                                child: Text(
                                  hover ? 'Suelta aquí' : (board == null ? 'Lo nuevo llega aquí.\nToca Agregar.' : 'Arrastra tarjetas aquí'),
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ),
                            )
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
                              itemCount: list.length,
                              separatorBuilder: (_, _) => const SizedBox(height: 10),
                              itemBuilder: (context, i) => _draggable(list[i], boards, width - 32),
                            ),
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _draggable(BoardItem item, List<Doc> boards, double width) {
    final card = _card(item, boards, imageHeight: 150);
    return LongPressDraggable<String>(
      data: item.id,
      feedback: Material(
        color: Colors.transparent,
        child: SizedBox(
          width: width,
          child: Transform.rotate(angle: -0.03, child: Opacity(opacity: 0.92, child: _card(item, boards, imageHeight: 150))),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.3, child: card),
      child: card,
    );
  }

  // ───────────────────────── Vista mosaico ─────────────────────────

  Widget _mosaicView(List<BoardItem> items, List<Doc> boards, Set<String> ids) {
    final groups = <(String, Color, List<BoardItem>)>[
      ('Bandeja', _trayColor, itemsOf(items, null, ids)),
      for (final b in boards) ('${b.data['name'] ?? 'Tablero'}', _boardColor(b), itemsOf(items, b.id, ids)),
    ].where((g) => g.$3.isNotEmpty).toList();
    if (groups.isEmpty) {
      return PageBody(
        children: [EmptyState(icon: Icons.search_off_rounded, title: 'Nada coincide', message: 'Prueba con otra palabra o quita el filtro.')],
      );
    }
    return LayoutBuilder(
      builder: (context, c) {
        final inner = math.min(c.maxWidth, 1100.0) - 32;
        final cols = (inner / 190).floor().clamp(2, 5);
        final w = (inner - 12 * (cols - 1)) / cols;
        return PageBody(
          children: [
            for (final (title, color, list) in groups) ...[
              Padding(
                padding: const EdgeInsets.only(top: 12, bottom: 10),
                child: Row(
                  children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(title, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                    ),
                    Text('${list.length}', style: Theme.of(context).textTheme.labelMedium),
                  ],
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final it in list)
                    SizedBox(
                      width: w,
                      child: _card(it, boards, imageHeight: w * 0.75),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }

  // ───────────────────────── Tarjetas ─────────────────────────

  Widget _card(BoardItem item, List<Doc> boards, {required double imageHeight}) {
    final scheme = Theme.of(context).colorScheme;
    final radius = BorderRadius.circular(18);
    Widget menu(Color color) => SizedBox(
      width: 32,
      height: 32,
      child: IconButton(
        padding: EdgeInsets.zero,
        tooltip: 'Opciones',
        iconSize: 20,
        color: color,
        icon: const Icon(Icons.more_horiz_rounded),
        onPressed: () => _itemMenu(item, boards),
      ),
    );
    final pin = item.pinned ? const Padding(padding: EdgeInsets.only(right: 2), child: Icon(Icons.push_pin_rounded, size: 16)) : null;

    final Widget body = switch (item.kind) {
      BoardKind.note => Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 12),
        decoration: BoxDecoration(color: Color(item.color ?? _noteDefault(item)), borderRadius: radius),
        child: IconTheme(
          data: const IconThemeData(color: _ink),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.typeLabel.toUpperCase(),
                      style: TextStyle(color: _ink.withValues(alpha: 0.65), fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: 0.6),
                    ),
                  ),
                  ?pin,
                  menu(_ink),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(right: 6),
                child: Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: _ink, fontSize: 16, fontWeight: FontWeight.w800),
                ),
              ),
              if (item.preview.isNotEmpty) ...[
                const SizedBox(height: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Text(
                    item.preview,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _ink.withValues(alpha: 0.82), fontSize: 13, height: 1.3),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      BoardKind.image => Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
          borderRadius: radius,
          border: item.color == null ? null : Border.all(color: Color(item.color!), width: 3),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: imageHeight,
              child: BlobImage(item.blobId, fit: BoxFit.cover),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 6, 4, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (item.preview.isNotEmpty)
                          Text(item.preview, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                      ],
                    ),
                  ),
                  ?pin,
                  menu(scheme.onSurface),
                ],
              ),
            ),
          ],
        ),
      ),
      BoardKind.document => () {
        final ext = extensionOf('${item.data['name']}');
        final color = _docColor(ext);
        final size = item.data['size'] is num ? _size(item.data['size'] as num) : '';
        return Container(
          padding: const EdgeInsets.fromLTRB(10, 10, 4, 10),
          decoration: BoxDecoration(color: scheme.surfaceContainerHighest.withValues(alpha: 0.7), borderRadius: radius),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 56,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(12)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(_docIcon(ext), color: color, size: 24),
                    Text(
                      ext.toUpperCase(),
                      style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      [size, if (item.data['text'] != null) 'con texto'].where((s) => s.isNotEmpty).join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              ?pin,
              menu(scheme.onSurface),
            ],
          ),
        );
      }(),
    };

    return Semantics(
      button: true,
      label: '${boardKindLabels[item.kind]}: ${item.title}',
      child: Material(
        color: Colors.transparent,
        borderRadius: radius,
        child: InkWell(borderRadius: radius, onTap: () => _open(item), child: body),
      ),
    );
  }

  // ───────────────────────── Acciones de tarjetas ─────────────────────────

  Future<void> _open(BoardItem item) async {
    switch (item.kind) {
      case BoardKind.note:
        await viewNote(context, ref, item.doc);
      case BoardKind.image:
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => _ImageViewer(item: item)));
      case BoardKind.document:
        final blob = item.blobId == null ? null : await ref.read(blobStoreProvider).get(item.blobId!);
        if (!mounted) return;
        if (blob == null) return toast(context, 'El archivo no está en este dispositivo.');
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => DocumentViewer(name: '${item.data['name']}', bytes: blob.bytes, text: item.data['text'] as String?),
          ),
        );
    }
  }

  Future<void> _itemMenu(BoardItem item, List<Doc> boards) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Glass(
            strong: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(
                  title: Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                  subtitle: Text(item.typeLabel),
                ),
                ListTile(leading: const Icon(Icons.open_in_full_rounded), title: const Text('Abrir'), onTap: () => Navigator.pop(c, 'open')),
                ListTile(leading: const Icon(Icons.drive_file_move_rounded), title: const Text('Mover a…'), onTap: () => Navigator.pop(c, 'move')),
                ListTile(
                  leading: Icon(item.pinned ? Icons.push_pin_outlined : Icons.push_pin_rounded),
                  title: Text(item.pinned ? 'Quitar de fijados' : 'Fijar arriba'),
                  onTap: () => Navigator.pop(c, 'pin'),
                ),
                if (item.kind != BoardKind.document) ...[
                  ListTile(leading: const Icon(Icons.palette_rounded), title: const Text('Color'), onTap: () => Navigator.pop(c, 'color')),
                  ListTile(leading: const Icon(Icons.edit_rounded), title: const Text('Editar'), onTap: () => Navigator.pop(c, 'edit')),
                ],
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: HadaColors.red),
                  title: const Text('Eliminar', style: TextStyle(color: HadaColors.red)),
                  onTap: () => Navigator.pop(c, 'delete'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'open':
        await _open(item);
      case 'move':
        final target = await _pickBoard(boards, title: 'Mover a…');
        if (target == null) return;
        await moveItem(_store, item, target.$1);
        if (mounted) toast(context, 'Movido a ${target.$2}');
      case 'pin':
        await setItemField(_store, item, 'pinned', item.pinned ? null : true);
      case 'color':
        final color = await _pickColor(cardColors, item.color, allowNone: true);
        if (color == null) return;
        await setItemField(_store, item, 'color', color == 0 ? null : color);
      case 'edit':
        if (item.kind == BoardKind.note) {
          await editNote(context, ref, kind: '${item.data['kind'] ?? 'summary'}', existing: item.doc);
        } else {
          await _editImage(item);
        }
      case 'delete':
        final where = switch (item.kind) {
          BoardKind.document => 'También se quitará de la Biblioteca.',
          BoardKind.note => 'También se quitará de Estudio.',
          BoardKind.image => 'La imagen se borra de este dispositivo.',
        };
        if (!await confirm(context, '¿Eliminar "${item.title}"?', message: where)) return;
        if (item.kind != BoardKind.note && item.blobId != null) await ref.read(blobStoreProvider).delete(item.blobId!);
        await _store.delete(item.id);
    }
  }

  /// Devuelve (id del tablero o null para la bandeja, nombre).
  Future<(String?, String)?> _pickBoard(List<Doc> boards, {required String title}) => showModalBottomSheet<(String?, String)>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Glass(
          strong: true,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.of(c).size.height * 0.7),
            child: ListView(
              shrinkWrap: true,
              children: [
                ListTile(
                  title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                ListTile(
                  leading: const Icon(Icons.inbox_rounded, color: _trayColor),
                  title: const Text('Bandeja'),
                  onTap: () => Navigator.pop(c, (null, 'Bandeja')),
                ),
                for (final b in boards)
                  ListTile(
                    leading: Icon(Icons.circle, color: _boardColor(b)),
                    title: Text('${b.data['name'] ?? 'Tablero'}'),
                    onTap: () => Navigator.pop(c, (b.id, '${b.data['name'] ?? 'Tablero'}')),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );

  /// Selector de color. Devuelve 0 para "sin color".
  Future<int?> _pickColor(List<int> colors, int? current, {bool allowNone = false}) => showModalBottomSheet<int>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (c) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Glass(
          strong: true,
          padding: const EdgeInsets.all(20),
          child: Wrap(
            spacing: 14,
            runSpacing: 14,
            alignment: WrapAlignment.center,
            children: [
              if (allowNone) _ColorDot(color: null, selected: current == null, onTap: () => Navigator.pop(c, 0)),
              for (final col in colors) _ColorDot(color: Color(col), selected: current == col, onTap: () => Navigator.pop(c, col)),
            ],
          ),
        ),
      ),
    ),
  );

  Future<void> _editImage(BoardItem item) async {
    final title = TextEditingController(text: '${item.data['title'] ?? ''}');
    final caption = TextEditingController(text: '${item.data['caption'] ?? ''}');
    await showFormSheet(
      context,
      title: 'Editar imagen',
      builder: (c) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox(height: 180, child: BlobImage(item.blobId, fit: BoxFit.cover)),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: title,
              decoration: const InputDecoration(labelText: 'Título'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: caption,
              minLines: 2,
              maxLines: 5,
              decoration: const InputDecoration(labelText: 'Descripción o apuntes'),
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(
                onPressed: () async {
                  await _store.put(T.boardImage, {...item.data, 'title': title.text.trim(), 'caption': caption.text.trim()}, id: item.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Guardar'),
              ),
            ),
          ],
        );
      },
    );
  }

  // ───────────────────────── Tableros ─────────────────────────

  Future<void> _editBoard(List<Doc> boards, {Doc? existing}) async {
    final name = TextEditingController(text: '${existing?.data['name'] ?? ''}');
    var color = (existing?.data['color'] as num?)?.toInt() ?? boardColors[boards.length % boardColors.length];
    await showFormSheet(
      context,
      title: existing == null ? 'Nuevo tablero' : 'Editar tablero',
      builder: (c) {
        return StatefulBuilder(
          builder: (c, set) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: name,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(labelText: 'Nombre', hintText: 'Ej.: Endodoncia, Parcial 2, Casos'),
                ),
                const SizedBox(height: 16),
                const Text('Color', style: TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [for (final col in boardColors) _ColorDot(color: Color(col), selected: col == color, onTap: () => set(() => color = col))],
                ),
                const SizedBox(height: 20),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () async {
                      if (name.text.trim().isEmpty) return toast(c, 'Escribe un nombre');
                      final order =
                          (existing?.data['order'] as num?) ?? (boards.isEmpty ? 0 : boards.map((b) => (b.data['order'] as num?) ?? 0).reduce(math.max) + 1);
                      await _store.put(T.board, {...?existing?.data, 'name': name.text.trim(), 'color': color, 'order': order}, id: existing?.id);
                      if (c.mounted) Navigator.pop(c);
                    },
                    child: const Text('Guardar'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _boardMenu(Doc board, int index, List<Doc> boards, List<BoardItem> all) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Glass(
            strong: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ListTile(leading: const Icon(Icons.edit_rounded), title: const Text('Renombrar o cambiar color'), onTap: () => Navigator.pop(c, 'edit')),
                if (index > 0)
                  ListTile(leading: const Icon(Icons.arrow_back_rounded), title: const Text('Mover a la izquierda'), onTap: () => Navigator.pop(c, 'left')),
                if (index < boards.length - 1)
                  ListTile(leading: const Icon(Icons.arrow_forward_rounded), title: const Text('Mover a la derecha'), onTap: () => Navigator.pop(c, 'right')),
                ListTile(
                  leading: const Icon(Icons.delete_outline_rounded, color: HadaColors.red),
                  title: const Text('Eliminar tablero', style: TextStyle(color: HadaColors.red)),
                  onTap: () => Navigator.pop(c, 'delete'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (!mounted || choice == null) return;
    switch (choice) {
      case 'edit':
        await _editBoard(boards, existing: board);
      case 'left':
        await _reorder(boards, index, index - 1);
      case 'right':
        await _reorder(boards, index, index + 1);
      case 'delete':
        if (!await confirm(context, '¿Eliminar el tablero "${board.data['name']}"?', message: 'Sus tarjetas no se borran: vuelven a la Bandeja.')) {
          return;
        }
        await deleteBoard(_store, board, all);
    }
  }

  Future<void> _reorder(List<Doc> boards, int from, int to) async {
    final list = [...boards];
    list.insert(to, list.removeAt(from));
    for (var i = 0; i < list.length; i++) {
      if ((list[i].data['order'] as num?) != i) await _store.put(T.board, {...list[i].data, 'order': i}, id: list[i].id);
    }
  }

  // ───────────────────────── Agregar ─────────────────────────

  Future<void> _add(List<Doc> boards) async {
    String? target = boards.any((b) => b.id == _lastTarget) ? _lastTarget : null;
    final action = await showFormSheet<String>(
      context,
      title: 'Agregar al organizador',
      builder: (c) {
        return StatefulBuilder(
          builder: (c, set) {
            Widget option(String id, IconData icon, Color color, String title, String subtitle) => ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: color.withValues(alpha: 0.16),
                child: Icon(icon, color: color),
              ),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(subtitle),
              onTap: () => Navigator.pop(c, id),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                DropdownButtonFormField<String?>(
                  initialValue: target,
                  decoration: const InputDecoration(labelText: 'Guardar en'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Bandeja')),
                    for (final b in boards) DropdownMenuItem(value: b.id, child: Text('${b.data['name'] ?? 'Tablero'}')),
                  ],
                  onChanged: (v) => set(() => target = v),
                ),
                const SizedBox(height: 8),
                option('images', Icons.photo_library_rounded, HadaColors.pink, 'Imágenes', 'Elige una o varias de tu galería o archivos'),
                option('camera', Icons.photo_camera_rounded, HadaColors.violet, 'Tomar foto', 'Apuntes del pizarrón, esquemas, modelos'),
                option(
                  'document',
                  Icons.upload_file_rounded,
                  HadaColors.blue,
                  'Documento',
                  'PDF, DOCX, PPTX, TXT, CSV o Markdown (también queda en la Biblioteca)',
                ),
                option('note', Icons.sticky_note_2_rounded, HadaColors.amber, 'Nota', 'Escribe una nota rápida (también queda en Estudio)'),
                const SizedBox(height: 8),
                const DisclaimerBanner(
                  'Las imágenes y los documentos se guardan solo en este dispositivo. '
                  'No subas fotos que permitan identificar a un paciente.',
                ),
              ],
            );
          },
        );
      },
    );
    if (!mounted || action == null) return;
    _lastTarget = target;
    switch (action) {
      case 'images':
        await _addImages(target);
      case 'camera':
        await _addImages(target, camera: true);
      case 'document':
        await _addDocument(target);
      case 'note':
        await editNote(context, ref, kind: 'summary', extra: {'boardId': ?target});
    }
  }

  Future<void> _addImages(String? boardId, {bool camera = false}) async {
    final picked = <(Uint8List, String)>[];
    try {
      if (camera) {
        final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1800, imageQuality: 82);
        if (x != null) picked.add((await x.readAsBytes(), x.name));
      } else {
        for (final x in await ImagePicker().pickMultiImage(maxWidth: 1800, imageQuality: 82)) {
          picked.add((await x.readAsBytes(), x.name));
        }
      }
    } catch (_) {
      if (camera) {
        if (mounted) toast(context, 'La cámara no está disponible en este dispositivo.');
        return;
      }
      // Plataformas sin galería (p. ej. escritorio): selector de archivos.
      for (final f in await FilePicker.pickFiles(type: FileType.image)) {
        picked.add((await f.xFile.readAsBytes(), f.name));
      }
    }
    if (picked.isEmpty) return;
    final blobs = ref.read(blobStoreProvider);
    var saved = 0, skipped = 0;
    for (final (bytes, name) in picked) {
      if (bytes.length > maxBoardImageBytes) {
        skipped++;
        continue;
      }
      final mime = mimeFor(name);
      final blobId = await blobs.save(bytes, mime: mime, name: name);
      final dot = name.lastIndexOf('.');
      await _store.put(T.boardImage, {
        'title': dot > 0 ? name.substring(0, dot) : name,
        'name': name,
        'blobId': blobId,
        'mime': mime,
        'size': bytes.length,
        'caption': '',
        'boardId': ?boardId,
      });
      saved++;
    }
    if (mounted) {
      toast(
        context,
        [if (saved > 0) saved == 1 ? '1 imagen guardada' : '$saved imágenes guardadas', if (skipped > 0) '$skipped omitida(s): superan 15 MB'].join(' · '),
      );
    }
  }

  Future<void> _addDocument(String? boardId) async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: libraryExtensions);
    if (f == null) return;
    final bytes = await f.xFile.readAsBytes();
    if (bytes.length > maxDocBytes) {
      if (mounted) toast(context, 'El archivo supera 25 MB.');
      return;
    }
    await saveLibraryDocument(ref, f.name, bytes, boardId: boardId);
    if (mounted) toast(context, 'Documento guardado');
  }
}

class _ColorDot extends StatelessWidget {
  const _ColorDot({required this.color, required this.selected, required this.onTap});
  final Color? color;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final on = Theme.of(context).colorScheme.onSurface;
    return Semantics(
      button: true,
      selected: selected,
      label: color == null ? 'Sin color' : 'Color',
      child: InkResponse(
        onTap: onTap,
        radius: 24,
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(color: selected ? on : on.withValues(alpha: 0.2), width: selected ? 3 : 1),
          ),
          child: color == null
              ? Icon(Icons.format_color_reset_rounded, size: 20, color: on)
              : selected
              ? const Icon(Icons.check_rounded, size: 20, color: _ink)
              : null,
        ),
      ),
    );
  }
}

/// Imagen a pantalla completa con zoom.
class _ImageViewer extends StatelessWidget {
  const _ImageViewer({required this.item});
  final BoardItem item;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(backgroundColor: Colors.black, foregroundColor: Colors.white, title: Text(item.title)),
      body: Column(
        children: [
          Expanded(
            child: InteractiveViewer(
              maxScale: 6,
              child: Center(child: BlobImage(item.blobId, fit: BoxFit.contain)),
            ),
          ),
          if ('${item.data['caption'] ?? ''}'.trim().isNotEmpty)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text('${item.data['caption']}', style: const TextStyle(color: Colors.white)),
              ),
            ),
        ],
      ),
    );
  }
}
