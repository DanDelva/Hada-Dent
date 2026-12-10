import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/content/local_search.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';

/// Búsqueda universal: contenido educativo + datos del usuario. 100 % local.
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key, this.initial = ''});
  final String initial;
  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  late final _ctrl = TextEditingController(text: widget.initial);
  Timer? _debounce;
  List<SearchHit> _content = [];
  List<SearchHit> _mine = [];
  List<Doc>? _docs;
  String? _kind;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final docs = await ref.read(storeProvider).allOfTypes(searchableTypes.keys);
    if (!mounted) return;
    _docs = docs;
    _run();
  }

  void _run() {
    final q = _ctrl.text;
    setState(() {
      _content = searchContent(q);
      _mine = searchDocs(q, _docs ?? const []);
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final all = [..._mine, ..._content];
    final kinds = {for (final h in all) h.kind.split(' · ').first}.toList()..sort();
    final shown = _kind == null ? all : all.where((h) => h.kind.startsWith(_kind!)).toList();
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _ctrl,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'Buscar en HaDa Dent', border: InputBorder.none, filled: false, enabledBorder: InputBorder.none),
          onChanged: (_) {
            _debounce?.cancel();
            _debounce = Timer(const Duration(milliseconds: 200), _run);
          },
          onSubmitted: (_) => _run(),
        ),
        actions: [
          if (_ctrl.text.isNotEmpty)
            IconButton(
                onPressed: () {
                  _ctrl.clear();
                  _run();
                },
                icon: const Icon(Icons.clear_rounded)),
        ],
      ),
      body: PageBody(children: [
        if (_ctrl.text.trim().isEmpty) ...[
          const SizedBox(height: 8),
          const Text('Busca protocolos, pasos, dientes por número FDI o nombre, preguntas, guías de bioseguridad y tus propios registros.'),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final s in ['conductometría', 'molar inferior', 'aislamiento', 'Spaulding', 'hipoclorito', '36', 'obturación'])
              ActionChip(
                  label: Text(s),
                  onPressed: () {
                    _ctrl.text = s;
                    _run();
                  }),
          ]),
        ] else ...[
          if (kinds.length > 1)
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                Padding(padding: const EdgeInsets.only(right: 6), child: ChoiceChip(label: Text('Todo (${all.length})'), selected: _kind == null, onSelected: (_) => setState(() => _kind = null))),
                for (final k in kinds)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: ChoiceChip(label: Text(k), selected: _kind == k, onSelected: (_) => setState(() => _kind = _kind == k ? null : k)),
                  ),
              ]),
            ),
          if (shown.isEmpty)
            const EmptyState(icon: Icons.search_off_rounded, title: 'Sin resultados', message: 'Prueba con otras palabras o revisa la ortografía.'),
          for (final h in shown.take(80))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(h.title),
                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const SizedBox(height: 4),
                  Pill(h.kind),
                  const SizedBox(height: 4),
                  Text(h.snippet, maxLines: 3, overflow: TextOverflow.ellipsis),
                ]),
                onTap: () => context.push(h.route),
              ),
            ),
        ],
      ]),
    );
  }
}
