import 'package:material_ui/material_ui.dart';

import '../util/files.dart';
import '../widgets/common.dart';
import 'exporters.dart';

/// Menú "Exportar" (PDF, Excel, CSV) reutilizable.
class ExportButton extends StatelessWidget {
  const ExportButton({super.key, required this.fileBase, required this.tables});
  final String fileBase;
  final List<ExportTable> Function() tables;

  Future<void> _run(BuildContext context, String fmt) async {
    try {
      final t = tables();
      final stamp = DateTime.now().toIso8601String().substring(0, 10);
      final name = '${fileBase}_$stamp.$fmt';
      final bytes = switch (fmt) {
        'pdf' => await toPdf(t, docTitle: t.first.title),
        'xlsx' => toXlsx(t),
        _ => toCsv(t.first),
      };
      if (!context.mounted) return;
      final ok = await saveOrShare(context, bytes, name);
      if (context.mounted && ok) toast(context, 'Archivo $name generado');
    } catch (e) {
      if (context.mounted) toast(context, 'No se pudo exportar: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: 'Exportar',
      icon: const Icon(Icons.ios_share_rounded),
      onSelected: (f) => _run(context, f),
      itemBuilder: (_) => const [
        PopupMenuItem(value: 'pdf', child: ListTile(leading: Icon(Icons.picture_as_pdf_rounded), title: Text('PDF'))),
        PopupMenuItem(value: 'xlsx', child: ListTile(leading: Icon(Icons.grid_on_rounded), title: Text('Excel (.xlsx)'))),
        PopupMenuItem(value: 'csv', child: ListTile(leading: Icon(Icons.table_rows_rounded), title: Text('CSV'))),
      ],
    );
  }
}
