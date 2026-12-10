import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/export/export_button.dart';
import '../../core/export/exporters.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/widgets/common.dart';
import '../organizer/organizer_logic.dart';
import 'materials_logic.dart';

const chartPalette = [HadaColors.blue, HadaColors.green, HadaColors.amber, HadaColors.red, HadaColors.violet, HadaColors.teal, HadaColors.pink, Color(0xFF64748B)];

class MaterialsScreen extends ConsumerWidget {
  const MaterialsScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final materials = (ref.watch(docsProvider(T.material)).value ?? []).map(MaterialItem.new).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final purchases = (ref.watch(docsProvider(T.purchase)).value ?? []).map(Purchase.new).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final subjects = {for (final d in ref.watch(docsProvider(T.subject)).value ?? <Doc>[]) d.id: SubjectItem(d).name};
    return DefaultTabController(
      length: 4,
      initialIndex: initialTab.clamp(0, 3),
      child: Builder(builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Materiales y gastos'),
            actions: [
              IconButton(
                tooltip: 'Escanear lista',
                icon: const Icon(Icons.document_scanner_rounded),
                onPressed: () => context.push('/clinic/scanner'),
              ),
              ExportButton(
                fileBase: 'materiales_gastos',
                tables: () => [
                  ExportTable(
                    title: 'Compras',
                    headers: ['Fecha', 'Descripción', 'Categoría', 'Materia', 'Cantidad', 'Importe', 'Tienda'],
                    rows: [
                      for (final p in purchases)
                        [fmtDate(p.date), p.description, p.category, subjects[p.subjectId] ?? '', p.quantity, p.amount, p.store]
                    ],
                  ),
                  ExportTable(
                    title: 'Existencias',
                    headers: ['Material', 'Categoría', 'Existencia', 'Mínimo', 'Unidad', 'Costo unitario', 'Usado'],
                    rows: [
                      for (final m in materials) [m.name, m.category, m.stock, m.minStock, m.unit, m.unitCost, m.totalUsed]
                    ],
                  ),
                ],
              ),
            ],
            bottom: const TabBar(isScrollable: true, tabs: [
              Tab(text: 'Existencias'),
              Tab(text: 'Compras'),
              Tab(text: 'Estadísticas'),
              Tab(text: 'Listas por práctica'),
            ]),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {
              final i = DefaultTabController.of(context).index;
              if (i == 0) {
                editMaterial(context, ref);
              } else if (i == 3) {
                editMaterialList(context, ref);
              } else {
                editPurchase(context, ref);
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Agregar'),
          ),
          body: TabBarView(children: [
            _StockTab(materials: materials),
            _PurchasesTab(purchases: purchases, subjects: subjects),
            _StatsTab(purchases: purchases, materials: materials, subjects: subjects),
            _ListsTab(materials: materials),
          ]),
        );
      }),
    );
  }
}

class _StockTab extends ConsumerWidget {
  const _StockTab({required this.materials});
  final List<MaterialItem> materials;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final low = materials.where((m) => m.low || m.out).toList();
    return PageBody(children: [
      const SizedBox(height: 8),
      if (low.isNotEmpty)
        DisclaimerBanner('Faltantes o por agotarse: ${low.map((m) => m.name).join(', ')}'),
      if (materials.isEmpty)
        EmptyState(
          icon: Icons.inventory_2_outlined,
          title: 'Sin materiales registrados',
          message: 'Registra existencias con un mínimo para recibir alertas de faltantes.',
          action: FilledButton.icon(onPressed: () => editMaterial(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Material')),
        ),
      const SizedBox(height: 8),
      for (final m in materials)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              onTap: () => editMaterial(context, ref, existing: m),
              leading: SignalDot(m.out ? Signal.red : (m.low ? Signal.amber : Signal.green), size: 12),
              title: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600)),
              subtitle: Text('${m.category} · mínimo ${_n(m.minStock)} ${m.unit} · usado ${_n(m.totalUsed)}'),
              trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${_n(m.stock)} ${m.unit}', style: const TextStyle(fontWeight: FontWeight.w700)),
                IconButton(
                  tooltip: 'Registrar consumo',
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                  onPressed: m.stock <= 0 ? null : () => registerUsage(context, ref, m),
                ),
              ]),
            ),
          ),
        ),
    ]);
  }
}

String _n(double v) => v == v.roundToDouble() ? v.toInt().toString() : v.toStringAsFixed(2);

class _PurchasesTab extends ConsumerWidget {
  const _PurchasesTab({required this.purchases, required this.subjects});
  final List<Purchase> purchases;
  final Map<String, String> subjects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cur = ref.watch(settingsProvider.select((s) => s.currency));
    return PageBody(children: [
      const SizedBox(height: 8),
      if (purchases.isEmpty)
        EmptyState(
          icon: Icons.receipt_long_outlined,
          title: 'Sin compras registradas',
          message: 'Registra cada compra para conocer tus gastos por materia y por mes.',
          action: FilledButton.icon(onPressed: () => editPurchase(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Compra')),
        ),
      for (final p in purchases)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Card(
            child: ListTile(
              onTap: () => editPurchase(context, ref, existing: p),
              leading: const Icon(Icons.shopping_bag_outlined),
              title: Text(p.description),
              subtitle: Text([fmtDate(p.date), p.category, if (subjects[p.subjectId] != null) subjects[p.subjectId]!].join(' · ')),
              trailing: Text(fmtMoney(p.amount, '$cur '), style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        ),
    ]);
  }
}

class _StatsTab extends ConsumerWidget {
  const _StatsTab({required this.purchases, required this.materials, required this.subjects});
  final List<Purchase> purchases;
  final List<MaterialItem> materials;
  final Map<String, String> subjects;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final now = DateTime.now();
    final cmp = compareWithPreviousMonth(purchases, now);
    final budget = settings.monthlyBudget;
    final remaining = budget - cmp.current;
    final monthly = monthlyTotals(purchases);
    final last6 = monthly.entries.toList().reversed.take(6).toList().reversed.toList();
    final bySubject = totalsBy(purchases, (p) => subjects[p.subjectId] ?? 'Sin materia');
    final byCategory = totalsBy(purchases, (p) => p.category);
    final mostUsed = [...materials]..sort((a, b) => b.totalUsed.compareTo(a.totalUsed));
    final cur = '${settings.currency} ';
    return PageBody(children: [
      const SizedBox(height: 8),
      ResponsiveGrid(minItemWidth: 170, children: [
        StatCard(label: 'Gasto de este mes', value: fmtMoney(cmp.current, cur), icon: Icons.calendar_month_rounded),
        StatCard(
          label: cmp.change == null ? 'Mes anterior' : 'Mes anterior (${cmp.change! >= 0 ? '+' : ''}${cmp.change!.toStringAsFixed(0)}%)',
          value: fmtMoney(cmp.previous, cur),
          icon: Icons.compare_arrows_rounded,
          color: HadaColors.violet,
        ),
        StatCard(
          label: budget == 0 ? 'Define tu presupuesto' : 'Presupuesto restante',
          value: budget == 0 ? '—' : fmtMoney(remaining, cur),
          icon: Icons.savings_rounded,
          color: remaining < 0 ? HadaColors.red : HadaColors.green,
          onTap: () => _editBudget(context, ref, budget),
        ),
      ]),
      const SectionTitle('Gasto mensual'),
      Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 20, 16, 8),
          child: SizedBox(
            height: 220,
            child: last6.isEmpty
                ? const Center(child: Text('Registra compras para ver la gráfica.'))
                : BarChart(BarChartData(
                    borderData: FlBorderData(show: false),
                    gridData: const FlGridData(drawVerticalLine: false),
                    titlesData: FlTitlesData(
                      topTitles: const AxisTitles(),
                      rightTitles: const AxisTitles(),
                      leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: true, reservedSize: 48)),
                      bottomTitles: AxisTitles(
                        sideTitles: SideTitles(
                          showTitles: true,
                          getTitlesWidget: (v, meta) {
                            final i = v.toInt();
                            if (i < 0 || i >= last6.length) return const SizedBox();
                            final m = int.parse(last6[i].key.split('-')[1]);
                            return SideTitleWidget(meta: meta, child: Text(monthsLong[m - 1].substring(0, 3)));
                          },
                        ),
                      ),
                    ),
                    barGroups: [
                      for (var i = 0; i < last6.length; i++)
                        BarChartGroupData(x: i, barRods: [
                          BarChartRodData(
                            toY: last6[i].value,
                            width: 22,
                            color: HadaColors.blue,
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ]),
                    ],
                  )),
          ),
        ),
      ),
      ResponsiveGrid(minItemWidth: 340, children: [
        _PieCard(title: 'Por materia', data: bySubject, currency: cur),
        _PieCard(title: 'Por categoría', data: byCategory, currency: cur),
      ]),
      const SectionTitle('Materiales más utilizados'),
      if (mostUsed.where((m) => m.totalUsed > 0).isEmpty) const Text('Registra consumos desde "Existencias".'),
      for (final m in mostUsed.where((m) => m.totalUsed > 0).take(5))
        ListTile(
          leading: const Icon(Icons.trending_up_rounded),
          title: Text(m.name),
          trailing: Text('${_n(m.totalUsed)} ${m.unit}'),
        ),
    ]);
  }

  Future<void> _editBudget(BuildContext context, WidgetRef ref, double current) async {
    final c = TextEditingController(text: current == 0 ? '' : '$current');
    final v = await showDialog<double>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Presupuesto mensual'),
        content: TextField(controller: c, keyboardType: const TextInputType.numberWithOptions(decimal: true), autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.pop(d, toDouble(c.text)), child: const Text('Guardar')),
        ],
      ),
    );
    if (v != null) await ref.read(settingsProvider.notifier).update((s) => s.copyWith(monthlyBudget: v));
  }
}

class _PieCard extends StatelessWidget {
  const _PieCard({required this.title, required this.data, required this.currency});
  final String title;
  final Map<String, double> data;
  final String currency;

  @override
  Widget build(BuildContext context) {
    final entries = data.entries.take(8).toList();
    final total = data.values.fold(0.0, (a, b) => a + b);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          if (entries.isEmpty)
            const Padding(padding: EdgeInsets.all(16), child: Text('Sin datos'))
          else
            Row(children: [
              SizedBox(
                width: 130,
                height: 130,
                child: PieChart(PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 30,
                  sections: [
                    for (var i = 0; i < entries.length; i++)
                      PieChartSectionData(value: entries[i].value, color: chartPalette[i % chartPalette.length], title: '', radius: 30),
                  ],
                )),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (var i = 0; i < entries.length; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(children: [
                        Container(width: 10, height: 10, color: chartPalette[i % chartPalette.length]),
                        const SizedBox(width: 6),
                        Expanded(child: Text(entries[i].key, overflow: TextOverflow.ellipsis)),
                        Text('${(entries[i].value / total * 100).toStringAsFixed(0)}%'),
                      ]),
                    ),
                ]),
              ),
            ]),
        ]),
      ),
    );
  }
}

class _ListsTab extends ConsumerWidget {
  const _ListsTab({required this.materials});
  final List<MaterialItem> materials;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lists = ref.watch(docsProvider(T.materialList)).value ?? [];
    final cur = ref.watch(settingsProvider.select((s) => '${s.currency} '));
    return PageBody(children: [
      const SizedBox(height: 8),
      if (lists.isEmpty)
        EmptyState(
          icon: Icons.checklist_rtl_rounded,
          title: 'Sin listas de materiales',
          message: 'Crea la lista de cada práctica para calcular su costo y detectar faltantes. También puedes escanear una lista impresa.',
          action: Wrap(spacing: 8, children: [
            FilledButton.icon(onPressed: () => editMaterialList(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Nueva lista')),
            OutlinedButton.icon(
                onPressed: () => context.push('/clinic/scanner'),
                icon: const Icon(Icons.document_scanner_rounded),
                label: const Text('Escanear')),
          ]),
        ),
      for (final l in lists)
        Builder(builder: (context) {
          final items = ((l.data['items'] as List?) ?? []).map((e) => (e as Map).cast<String, dynamic>()).toList();
          final missing = missingFromInventory(items, materials);
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Card(
              child: ListTile(
                onTap: () => editMaterialList(context, ref, existing: l),
                leading: const Icon(Icons.list_alt_rounded),
                title: Text('${l.data['name']}'),
                subtitle: Text('${items.length} materiales · costo estimado ${fmtMoney(listCost(items), cur)}'
                    '${missing.isEmpty ? '' : '\nFaltan: ${missing.join(', ')}'}'),
                isThreeLine: missing.isNotEmpty,
                trailing: SignalDot(missing.isEmpty ? Signal.green : Signal.amber),
              ),
            ),
          );
        }),
    ]);
  }
}

// ------------------------------------------------------------------- Forms

Future<void> editMaterial(BuildContext context, WidgetRef ref, {MaterialItem? existing}) async {
  final name = TextEditingController(text: existing?.name ?? '');
  final stock = TextEditingController(text: existing == null ? '' : _n(existing.stock));
  final min = TextEditingController(text: existing == null ? '' : _n(existing.minStock));
  final cost = TextEditingController(text: existing == null || existing.unitCost == 0 ? '' : '${existing.unitCost}');
  var cat = existing?.category ?? materialCategories.first;
  var unit = existing?.unit ?? materialUnits.first;
  var subjectId = existing?.subjectId;
  final subjects = (ref.read(docsProvider(T.subject)).value ?? []).map(SubjectItem.new).toList();
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: existing == null ? 'Nuevo material' : 'Editar material', builder: (c) {
    return Form(
      key: key,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextFormField(controller: name, decoration: const InputDecoration(labelText: 'Nombre'), validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: materialCategories.contains(cat) ? cat : 'Otro',
              decoration: const InputDecoration(labelText: 'Categoría'),
              items: [for (final x in materialCategories) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: (v) => cat = v ?? cat,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: DropdownButtonFormField<String>(
              initialValue: materialUnits.contains(unit) ? unit : 'pza',
              decoration: const InputDecoration(labelText: 'Unidad'),
              items: [for (final x in materialUnits) DropdownMenuItem(value: x, child: Text(x))],
              onChanged: (v) => unit = v ?? unit,
            ),
          ),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: _numField(stock, 'Existencia')),
          const SizedBox(width: 12),
          Expanded(child: _numField(min, 'Mínimo (alerta)')),
          const SizedBox(width: 12),
          Expanded(child: _numField(cost, 'Costo unitario')),
        ]),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: subjects.any((s) => s.id == subjectId) ? subjectId : null,
          decoration: const InputDecoration(labelText: 'Materia'),
          items: [
            const DropdownMenuItem(value: null, child: Text('General')),
            for (final s in subjects) DropdownMenuItem(value: s.id, child: Text(s.name)),
          ],
          onChanged: (v) => subjectId = v,
        ),
        const SizedBox(height: 16),
        Row(children: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                if (!await confirm(c, '¿Eliminar material?')) return;
                await ref.read(storeProvider).delete(existing.id);
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Eliminar'),
            ),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              if (!key.currentState!.validate()) return;
              await ref.read(storeProvider).put(T.material, {
                ...?existing?.doc.data,
                'name': name.text.trim(),
                'category': cat,
                'unit': unit,
                'stock': toDouble(stock.text),
                'minStock': toDouble(min.text),
                'unitCost': toDouble(cost.text),
                'subjectId': subjectId,
              }, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]),
    );
  });
}

Widget _numField(TextEditingController c, String label) => TextFormField(
      controller: c,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label),
      validator: (v) => (v ?? '').isNotEmpty && double.tryParse(v!.replaceAll(',', '.')) == null ? 'Número' : null,
    );

Future<void> registerUsage(BuildContext context, WidgetRef ref, MaterialItem m) async {
  final qty = TextEditingController(text: '1');
  final note = TextEditingController();
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('Consumo de ${m.name}'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        TextField(controller: qty, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: InputDecoration(labelText: 'Cantidad (${m.unit})')),
        TextField(controller: note, decoration: const InputDecoration(labelText: 'Práctica / nota')),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
        FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Registrar')),
      ],
    ),
  );
  if (ok != true) return;
  final q = toDouble(qty.text);
  if (q <= 0) return;
  await ref.read(storeProvider).put(T.material, {
    ...m.doc.data,
    'stock': (m.stock - q) < 0 ? 0 : m.stock - q,
    'usage': [...m.usage, {'qty': q, 'note': note.text.trim(), 'at': DateTime.now().toUtc().toIso8601String()}],
  }, id: m.id);
}

Future<void> editPurchase(BuildContext context, WidgetRef ref, {Purchase? existing}) async {
  final desc = TextEditingController(text: existing?.description ?? '');
  final amount = TextEditingController(text: existing == null ? '' : '${existing.amount}');
  final qty = TextEditingController(text: existing == null ? '1' : _n(existing.quantity));
  final store = TextEditingController(text: existing?.store ?? '');
  var date = existing?.date ?? DateTime.now();
  var cat = existing?.category ?? materialCategories.first;
  var subjectId = existing?.subjectId;
  var materialId = existing?.materialId;
  final subjects = (ref.read(docsProvider(T.subject)).value ?? []).map(SubjectItem.new).toList();
  final materials = (ref.read(docsProvider(T.material)).value ?? []).map(MaterialItem.new).toList();
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: existing == null ? 'Nueva compra' : 'Editar compra', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Form(
        key: key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(controller: desc, decoration: const InputDecoration(labelText: 'Descripción'), validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Importe total'),
                validator: (v) => (double.tryParse((v ?? '').replaceAll(',', '.')) ?? -1) < 0 ? 'Importe válido' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(child: _numField(qty, 'Cantidad')),
          ]),
          const SizedBox(height: 12),
          DateField(label: 'Fecha', value: date, onChanged: (d) => set(() => date = d ?? date)),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: materialCategories.contains(cat) ? cat : 'Otro',
            decoration: const InputDecoration(labelText: 'Categoría'),
            items: [for (final x in materialCategories) DropdownMenuItem(value: x, child: Text(x))],
            onChanged: (v) => cat = v ?? cat,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: subjects.any((s) => s.id == subjectId) ? subjectId : null,
            decoration: const InputDecoration(labelText: 'Materia'),
            items: [
              const DropdownMenuItem(value: null, child: Text('General')),
              for (final s in subjects) DropdownMenuItem(value: s.id, child: Text(s.name)),
            ],
            onChanged: (v) => subjectId = v,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: materials.any((s) => s.id == materialId) ? materialId : null,
            decoration: const InputDecoration(labelText: 'Sumar a existencias de…', helperText: 'Opcional: actualiza el inventario'),
            items: [
              const DropdownMenuItem(value: null, child: Text('No vincular')),
              for (final m in materials) DropdownMenuItem(value: m.id, child: Text(m.name)),
            ],
            onChanged: existing != null ? null : (v) => materialId = v,
          ),
          const SizedBox(height: 12),
          TextField(controller: store, decoration: const InputDecoration(labelText: 'Tienda / proveedor')),
          const SizedBox(height: 16),
          Row(children: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  if (!await confirm(c, '¿Eliminar compra?')) return;
                  await ref.read(storeProvider).delete(existing.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Eliminar'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                if (!key.currentState!.validate()) return;
                final s = ref.read(storeProvider);
                final q = toDouble(qty.text) == 0 ? 1.0 : toDouble(qty.text);
                await s.put(T.purchase, {
                  'description': desc.text.trim(),
                  'amount': toDouble(amount.text),
                  'quantity': q,
                  'date': date.toUtc().toIso8601String(),
                  'category': cat,
                  'subjectId': subjectId,
                  'materialId': materialId,
                  'store': store.text.trim(),
                }, id: existing?.id);
                if (existing == null && materialId != null) {
                  final m = materials.firstWhere((m) => m.id == materialId);
                  await s.put(T.material, {
                    ...m.doc.data,
                    'stock': m.stock + q,
                    'unitCost': toDouble(amount.text) / q,
                  }, id: m.id);
                }
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Guardar'),
            ),
          ]),
        ]),
      );
    });
  });
}

Future<void> editMaterialList(BuildContext context, WidgetRef ref, {Doc? existing, List<Map<String, dynamic>>? presetItems, String? presetName}) async {
  final name = TextEditingController(text: '${existing?.data['name'] ?? presetName ?? ''}');
  final items = [
    ...?((existing?.data['items'] as List?)?.map((e) => (e as Map).cast<String, dynamic>())),
    ...?presetItems,
  ];
  final newName = TextEditingController();
  final newQty = TextEditingController(text: '1');
  final newPrice = TextEditingController();
  final cur = ref.read(settingsProvider).currency;
  await showFormSheet(context, title: existing == null ? 'Nueva lista de materiales' : 'Lista de materiales', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Práctica / nombre de la lista')),
        const SizedBox(height: 12),
        for (var i = 0; i < items.length; i++)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: items[i]['have'] == true,
            onChanged: (v) => set(() => items[i] = {...items[i], 'have': v == true}),
            title: Text('${items[i]['name']}'),
            subtitle: Text('×${items[i]['qty'] ?? 1} ${items[i]['unit'] ?? ''}'
                '${toDouble(items[i]['price']) > 0 ? ' · ${fmtMoney(toDouble(items[i]['price']), '$cur ')} c/u' : ''}'),
            secondary: IconButton(tooltip: 'Quitar', icon: const Icon(Icons.close_rounded), onPressed: () => set(() => items.removeAt(i))),
          ),
        Row(children: [
          Expanded(flex: 3, child: TextField(controller: newName, decoration: const InputDecoration(hintText: 'Material'))),
          const SizedBox(width: 6),
          Expanded(child: TextField(controller: newQty, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Cant.'))),
          const SizedBox(width: 6),
          Expanded(flex: 2, child: TextField(controller: newPrice, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Precio'))),
          IconButton(
            tooltip: 'Agregar material',
            icon: const Icon(Icons.add_circle_rounded),
            onPressed: () {
              if (newName.text.trim().isEmpty) return;
              set(() => items.add({'name': newName.text.trim(), 'qty': toDouble(newQty.text) == 0 ? 1 : toDouble(newQty.text), 'price': toDouble(newPrice.text), 'have': false}));
              newName.clear();
              newPrice.clear();
              newQty.text = '1';
            },
          ),
        ]),
        const SizedBox(height: 12),
        Text('Costo estimado de la práctica: ${fmtMoney(listCost(items), '$cur ')}', style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 16),
        Row(children: [
          if (existing != null)
            TextButton(
              onPressed: () async {
                if (!await confirm(c, '¿Eliminar lista?')) return;
                await ref.read(storeProvider).delete(existing.id);
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Eliminar'),
            ),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              if (name.text.trim().isEmpty) {
                toast(c, 'Escribe un nombre para la lista');
                return;
              }
              await ref.read(storeProvider).put(T.materialList, {'name': name.text.trim(), 'items': items}, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]);
    });
  });
}
