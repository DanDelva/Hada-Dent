import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/ai/ai_service.dart';
import '../../core/widgets/common.dart';
import '../materials/materials_logic.dart';
import '../materials/materials_screen.dart';
import 'list_parser.dart';

/// OCR en el dispositivo disponible solo en Android/iOS (ML Kit). En web y
/// escritorio se pega el texto (p. ej. copiado del PDF de la lista).
bool get ocrSupported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

class ScannerScreen extends ConsumerStatefulWidget {
  const ScannerScreen({super.key});
  @override
  ConsumerState<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends ConsumerState<ScannerScreen> {
  final _text = TextEditingController();
  final _name = TextEditingController();
  List<ParsedItem> _items = [];
  bool _busy = false;

  @override
  void dispose() {
    _text.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _scan(ImageSource src) async {
    final img = await ImagePicker().pickImage(source: src, maxWidth: 2400, imageQuality: 90);
    if (img == null) return;
    setState(() => _busy = true);
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final r = await recognizer.processImage(InputImage.fromFilePath(img.path));
      _text.text = r.blocks.map((b) => b.lines.map((l) => l.text).join('\n')).join('\n');
      _parse();
    } catch (e) {
      if (mounted) toast(context, 'No se pudo leer la imagen: $e');
    } finally {
      await recognizer.close();
      if (mounted) setState(() => _busy = false);
    }
  }

  void _parse() {
    final p = parseMaterialList(_text.text);
    setState(() {
      _items = p.items;
      if (_name.text.isEmpty) _name.text = [p.title, p.subject].where((e) => e.isNotEmpty).join(' · ');
    });
    if (p.items.isEmpty) toast(context, 'No se detectaron materiales. Revisa el texto.');
  }

  Future<void> _improveWithAi() async {
    final client = ref.read(aiProvider.notifier).client();
    if (client == null) return toast(context, 'IA no disponible. El análisis local sigue funcionando.');
    setState(() => _busy = true);
    try {
      final r = await client.generate('material_list', text: _text.text);
      ref.read(aiProvider.notifier).report(null);
      final items = ((r['items'] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).map((m) {
        final name = '${m['name'] ?? ''}'.trim();
        final unit = '${m['unit'] ?? 'pza'}';
        return ParsedItem(
          name: name,
          qty: toDouble(m['qty']) <= 0 ? 1 : toDouble(m['qty']),
          unit: materialUnits.contains(unit) ? unit : 'pza',
          category: materialCategories.contains(m['category']) ? '${m['category']}' : guessCategory(name),
          presentation: '${m['presentation'] ?? ''}',
        );
      }).where((i) => i.name.isNotEmpty).toList();
      if (items.isNotEmpty) setState(() => _items = items);
    } on AiUnavailable catch (e) {
      ref.read(aiProvider.notifier).report(e);
      if (mounted) toast(context, '${e.message} Se conserva el análisis local.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ai = ref.watch(aiProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Escáner de listas')),
      body: PageBody(children: [
        Text(ocrSupported
            ? 'Toma una foto de la lista de materiales o pega el texto. Revisa y corrige antes de guardar.'
            : 'En esta plataforma no hay OCR en el dispositivo: pega el texto de la lista (por ejemplo, copiado del PDF o del correo).'),
        const SizedBox(height: 12),
        if (ocrSupported)
          Row(children: [
            Expanded(child: FilledButton.icon(onPressed: _busy ? null : () => _scan(ImageSource.camera), icon: const Icon(Icons.photo_camera_rounded), label: const Text('Cámara'))),
            const SizedBox(width: 8),
            Expanded(child: OutlinedButton.icon(onPressed: _busy ? null : () => _scan(ImageSource.gallery), icon: const Icon(Icons.photo_library_rounded), label: const Text('Galería'))),
          ]),
        const SizedBox(height: 12),
        TextField(
          controller: _text,
          minLines: 5,
          maxLines: 14,
          decoration: const InputDecoration(labelText: 'Texto de la lista', hintText: 'Materia: Endodoncia I\n- 2 cajas de guantes\n- Limas K #15-40 x2\n- Hipoclorito de sodio 5.25%'),
        ),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          FilledButton.tonalIcon(onPressed: _busy ? null : _parse, icon: const Icon(Icons.auto_fix_high_rounded), label: const Text('Analizar')),
          if (ai.usable)
            OutlinedButton.icon(onPressed: _busy || _text.text.trim().isEmpty ? null : _improveWithAi, icon: const Icon(Icons.auto_awesome_rounded), label: const Text('Mejorar con IA')),
        ]),
        if (_busy) const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
        if (_items.isNotEmpty) ...[
          SectionTitle('Materiales detectados (${_items.length})'),
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'Nombre de la lista / práctica')),
          const SizedBox(height: 8),
          for (var i = 0; i < _items.length; i++)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                title: Text(_items[i].name),
                subtitle: Text('×${_fmtQty(_items[i].qty)} ${_items[i].unit} · ${_items[i].category}${_items[i].presentation.isEmpty ? '' : ' · ${_items[i].presentation}'}'),
                onTap: () => _editItem(i),
                trailing: IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => setState(() => _items.removeAt(i))),
              ),
            ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: () async {
              await editMaterialList(context, ref,
                  presetItems: [for (final it in _items) it.toListItem()], presetName: _name.text.trim().isEmpty ? 'Lista escaneada' : _name.text.trim());
            },
            icon: const Icon(Icons.playlist_add_check_rounded),
            label: const Text('Crear lista de materiales'),
          ),
        ],
      ]),
    );
  }

  String _fmtQty(double q) => q == q.roundToDouble() ? q.toInt().toString() : q.toString();

  Future<void> _editItem(int i) async {
    final it = _items[i];
    final name = TextEditingController(text: it.name);
    final qty = TextEditingController(text: _fmtQty(it.qty));
    var unit = materialUnits.contains(it.unit) ? it.unit : 'pza';
    var cat = materialCategories.contains(it.category) ? it.category : 'Otro';
    await showFormSheet<void>(context, title: 'Editar material', builder: (c) {
      return StatefulBuilder(builder: (c, set) {
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextField(controller: name, decoration: const InputDecoration(labelText: 'Nombre')),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(child: TextField(controller: qty, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Cantidad'))),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: unit,
                decoration: const InputDecoration(labelText: 'Unidad'),
                items: [for (final u in materialUnits) DropdownMenuItem(value: u, child: Text(u))],
                onChanged: (v) => set(() => unit = v ?? unit),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: cat,
            decoration: const InputDecoration(labelText: 'Categoría'),
            items: [for (final u in materialCategories) DropdownMenuItem(value: u, child: Text(u))],
            onChanged: (v) => set(() => cat = v ?? cat),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () {
              setState(() {
                it
                  ..name = name.text.trim().isEmpty ? it.name : name.text.trim()
                  ..qty = toDouble(qty.text) <= 0 ? 1 : toDouble(qty.text)
                  ..unit = unit
                  ..category = cat;
              });
              Navigator.pop(c);
            },
            child: const Text('Aplicar'),
          ),
        ]);
      });
    });
  }
}
