import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/export/export_button.dart';
import '../../core/export/exporters.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/util/files.dart';
import '../../core/util/notifications.dart';
import '../../core/widgets/common.dart';
import 'instruments_logic.dart';

class InstrumentsScreen extends ConsumerStatefulWidget {
  const InstrumentsScreen({super.key});
  @override
  ConsumerState<InstrumentsScreen> createState() => _InstrumentsScreenState();
}

class _InstrumentsScreenState extends ConsumerState<InstrumentsScreen> {
  String _q = '';
  String? _cat;

  @override
  Widget build(BuildContext context) {
    final items = (ref.watch(docsProvider(T.instrument)).value ?? []).map(Instrument.new).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final loans = (ref.watch(docsProvider(T.loan)).value ?? []).map(Loan.new).toList();
    final filtered = items
        .where((i) => _cat == null || i.category == _cat)
        .where((i) => _q.isEmpty || i.name.toLowerCase().contains(_q.toLowerCase()))
        .toList();
    final active = loans.where((l) => l.active).toList()
      ..sort((a, b) => (a.dueAt ?? DateTime(2100)).compareTo(b.dueAt ?? DateTime(2100)));
    final total = items.fold<double>(0, (a, i) => a + i.price * i.quantity);
    final red = items.where((i) => instrumentSignal(i, loans) == Signal.red).length;
    final amber = items.where((i) => instrumentSignal(i, loans) == Signal.amber).length;
    final cur = ref.watch(settingsProvider.select((s) => s.currency));
    String nameOf(String id) => items.where((i) => i.id == id).map((i) => i.name).firstOrNull ?? 'Instrumento eliminado';

    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Instrumental'),
          actions: [
            ExportButton(
              fileBase: 'instrumental',
              tables: () => [
                ExportTable(
                  title: 'Inventario de instrumental',
                  headers: ['Nombre', 'Categoría', 'Cantidad', 'Disponibles', 'Precio unitario', 'Estado', 'Condición', 'Adquisición'],
                  rows: [
                    for (final i in items)
                      [
                        i.name,
                        i.category,
                        i.quantity,
                        availableUnits(i, loans),
                        i.price,
                        instrumentStatuses[i.status],
                        instrumentConditions[i.condition],
                        i.acquiredAt == null ? '' : fmtDate(i.acquiredAt!),
                      ]
                  ],
                ),
                ExportTable(
                  title: 'Préstamos',
                  headers: ['Instrumento', 'Responsable', 'Cantidad', 'Prestado', 'Devolución', 'Devuelto'],
                  rows: [
                    for (final l in loans)
                      [
                        nameOf(l.instrumentId),
                        l.borrower,
                        l.quantity,
                        l.loanedAt == null ? '' : fmtDate(l.loanedAt!),
                        l.dueAt == null ? '' : fmtDate(l.dueAt!),
                        l.returnedAt == null ? 'No' : fmtDate(l.returnedAt!),
                      ]
                  ],
                ),
              ],
            ),
          ],
          bottom: TabBar(tabs: [const Tab(text: 'Inventario'), Tab(text: 'Préstamos (${active.length})')]),
        ),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => editInstrument(context, ref),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Instrumento'),
        ),
        body: TabBarView(children: [
          PageBody(children: [
            const SizedBox(height: 8),
            ResponsiveGrid(minItemWidth: 160, children: [
              StatCard(label: 'Piezas registradas', value: '${items.fold<int>(0, (a, i) => a + i.quantity)}', icon: Icons.handyman_rounded),
              StatCard(label: 'Valor del inventario', value: fmtMoney(total), icon: Icons.payments_rounded, color: HadaColors.green),
              StatCard(label: 'Atención (amarillo)', value: '$amber', icon: Icons.schedule_rounded, color: HadaColors.amber),
              StatCard(label: 'Vencidos/perdidos', value: '$red', icon: Icons.error_outline_rounded, color: HadaColors.red),
            ]),
            const SizedBox(height: 12),
            TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Buscar instrumento'),
              onChanged: (v) => setState(() => _q = v),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: [
                ChoiceChip(label: const Text('Todas'), selected: _cat == null, onSelected: (_) => setState(() => _cat = null)),
                for (final c in instrumentCategories)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ChoiceChip(label: Text(c), selected: _cat == c, onSelected: (_) => setState(() => _cat = c)),
                  ),
              ]),
            ),
            const SizedBox(height: 12),
            if (filtered.isEmpty)
              EmptyState(
                icon: Icons.handyman_outlined,
                title: items.isEmpty ? 'Registra tu instrumental' : 'Sin resultados',
                message: 'Lleva control de cantidades, estado, préstamos y mantenimiento.',
                action: FilledButton.icon(
                    onPressed: () => editInstrument(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Agregar')),
              ),
            for (final i in filtered)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  clipBehavior: Clip.antiAlias,
                  child: ListTile(
                    onTap: () => instrumentDetail(context, ref, i.id),
                    leading: ClipRRect(borderRadius: BorderRadius.circular(8), child: BlobImage(i.photo, width: 48, height: 48)),
                    title: Text(i.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${i.category} · ${availableUnits(i, loans)}/${i.quantity} disponibles · '
                        '${instrumentStatuses[i.status]}'),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      if (i.price > 0) Text(fmtMoney(i.price, '$cur ')),
                      const SizedBox(width: 10),
                      SignalDot(instrumentSignal(i, loans), size: 12),
                    ]),
                  ),
                ),
              ),
          ]),
          PageBody(children: [
            const SizedBox(height: 8),
            if (active.isEmpty)
              const EmptyState(
                icon: Icons.swap_horiz_rounded,
                title: 'Sin préstamos activos',
                message: 'Abre un instrumento y pulsa "Prestar" para registrar un préstamo.',
              ),
            for (final l in active)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Card(
                  child: ListTile(
                    leading: SignalDot(loanSignal(l), size: 14),
                    title: Text('${nameOf(l.instrumentId)} ×${l.quantity}'),
                    subtitle: Text('${l.borrower} · devolución: ${l.dueAt == null ? 'sin fecha' : fmtDate(l.dueAt!)}'),
                    trailing: TextButton(onPressed: () => returnLoan(ref, l), child: const Text('Devuelto')),
                  ),
                ),
              ),
            if (loans.any((l) => !l.active)) ...[
              const SectionTitle('Historial de préstamos'),
              for (final l in loans.where((l) => !l.active).take(30))
                ListTile(
                  dense: true,
                  leading: const Icon(Icons.check_circle_outline_rounded, color: HadaColors.green),
                  title: Text('${nameOf(l.instrumentId)} ×${l.quantity} — ${l.borrower}'),
                  subtitle: Text('${l.loanedAt == null ? '' : fmtDate(l.loanedAt!)} → ${fmtDate(l.returnedAt!)}'),
                ),
            ],
          ]),
        ]),
      ),
    );
  }
}

Future<void> returnLoan(WidgetRef ref, Loan l) async {
  final store = ref.read(storeProvider);
  await store.put(T.loan, {...l.doc.data, 'returnedAt': DateTime.now().toUtc().toIso8601String()}, id: l.id);
  final inst = await store.get(l.instrumentId);
  if (inst != null) {
    final i = Instrument(inst);
    await store.put(T.instrument, {
      ...inst.data,
      'status': i.status == 'loaned' ? 'available' : i.status,
      'history': [...i.history, _event('Devolución de ${l.borrower} (×${l.quantity})')],
    }, id: i.id);
  }
  await LocalNotifications.instance.cancel(LocalNotifications.idFor(l.id));
}

Map<String, dynamic> _event(String text) => {'at': DateTime.now().toUtc().toIso8601String(), 'text': text};

Future<void> editInstrument(BuildContext context, WidgetRef ref, {Instrument? existing}) async {
  final name = TextEditingController(text: existing?.name ?? '');
  final qty = TextEditingController(text: '${existing?.quantity ?? 1}');
  final price = TextEditingController(text: existing == null || existing.price == 0 ? '' : '${existing.price}');
  final notes = TextEditingController(text: existing?.notes ?? '');
  var category = existing?.category ?? instrumentCategories.first;
  var condition = existing?.condition ?? 'good';
  var acquired = existing?.acquiredAt;
  var maintenance = existing?.nextMaintenance;
  var photo = existing?.photo;
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: existing == null ? 'Nuevo instrumento' : 'Editar instrumento', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Form(
        key: key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Center(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final id = await pickImageBlob(c, ref);
                if (id != null) set(() => photo = id);
              },
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Stack(children: [
                  BlobImage(photo, width: 110, height: 110),
                  const Positioned(right: 6, bottom: 6, child: Icon(Icons.add_a_photo_rounded, size: 20)),
                ]),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Nombre'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null,
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: instrumentCategories.contains(category) ? category : 'Otro',
            decoration: const InputDecoration(labelText: 'Categoría'),
            items: [for (final c in instrumentCategories) DropdownMenuItem(value: c, child: Text(c))],
            onChanged: (v) => category = v ?? category,
          ),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextFormField(
                controller: qty,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Cantidad'),
                validator: (v) => (int.tryParse(v ?? '') ?? -1) < 0 ? 'Número válido' : null,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextFormField(
                controller: price,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Precio unitario'),
                validator: (v) => (v ?? '').isNotEmpty && double.tryParse(v!.replaceAll(',', '.')) == null ? 'Número válido' : null,
              ),
            ),
          ]),
          const SizedBox(height: 12),
          SegmentedButton<String>(
            segments: [for (final e in instrumentConditions.entries) ButtonSegment(value: e.key, label: Text(e.value))],
            selected: {condition},
            onSelectionChanged: (s) => set(() => condition = s.first),
          ),
          const SizedBox(height: 12),
          DateField(label: 'Fecha de adquisición', value: acquired, onChanged: (d) => set(() => acquired = d)),
          const SizedBox(height: 12),
          DateField(label: 'Próximo mantenimiento', value: maintenance, onChanged: (d) => set(() => maintenance = d)),
          const SizedBox(height: 12),
          TextField(controller: notes, maxLines: 2, decoration: const InputDecoration(labelText: 'Notas')),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () async {
              if (!key.currentState!.validate()) return;
              final hist = existing?.history ?? [];
              await ref.read(storeProvider).put(T.instrument, {
                ...?existing?.doc.data,
                'name': name.text.trim(),
                'category': category,
                'quantity': int.parse(qty.text),
                'price': toDouble(price.text),
                'condition': condition,
                'status': existing?.status ?? 'available',
                'photo': photo,
                'acquiredAt': acquired?.toUtc().toIso8601String(),
                'nextMaintenance': maintenance?.toUtc().toIso8601String(),
                'notes': notes.text.trim(),
                'history': [...hist, _event(existing == null ? 'Registrado' : 'Datos actualizados')],
              }, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      );
    });
  });
}

Future<void> instrumentDetail(BuildContext context, WidgetRef ref, String id) async {
  await showFormSheet(context, title: 'Detalle del instrumento', builder: (c) => _InstrumentDetail(id: id));
}

class _InstrumentDetail extends ConsumerWidget {
  const _InstrumentDetail({required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final doc = ref.watch(docProvider(id)).value;
    if (doc == null) return const Padding(padding: EdgeInsets.all(24), child: Text('El instrumento ya no existe.'));
    final i = Instrument(doc);
    final loans = (ref.watch(docsProvider(T.loan)).value ?? []).map(Loan.new).toList();
    final store = ref.read(storeProvider);
    final available = availableUnits(i, loans);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        ClipRRect(borderRadius: BorderRadius.circular(12), child: BlobImage(i.photo, width: 72, height: 72)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(i.name, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            Text('${i.category} · ${instrumentConditions[i.condition]}'),
            Text('$available de ${i.quantity} disponibles · ${instrumentStatuses[i.status]}'),
          ]),
        ),
        SignalDot(instrumentSignal(i, loans), size: 14),
      ]),
      const SizedBox(height: 16),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.tonalIcon(
          onPressed: available == 0 ? null : () => _loan(context, ref, i, available),
          icon: const Icon(Icons.swap_horiz_rounded),
          label: const Text('Prestar'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final maint = i.status == 'maintenance';
            await store.put(T.instrument, {
              ...doc.data,
              'status': maint ? 'available' : 'maintenance',
              'history': [...i.history, _event(maint ? 'Fin de mantenimiento' : 'Enviado a mantenimiento')],
            }, id: i.id);
          },
          icon: const Icon(Icons.build_circle_outlined),
          label: Text(i.status == 'maintenance' ? 'Fin de mantenimiento' : 'Mantenimiento'),
        ),
        OutlinedButton.icon(
          onPressed: () async {
            final lost = i.status == 'lost';
            if (!lost && !await confirm(context, '¿Marcar como perdido?', ok: 'Marcar')) return;
            await store.put(T.instrument, {
              ...doc.data,
              'status': lost ? 'available' : 'lost',
              'history': [...i.history, _event(lost ? 'Recuperado' : 'Reportado como perdido')],
            }, id: i.id);
          },
          icon: const Icon(Icons.report_gmailerrorred_rounded),
          label: Text(i.status == 'lost' ? 'Recuperado' : 'Perdido'),
        ),
        OutlinedButton.icon(
          onPressed: () => editInstrument(context, ref, existing: i),
          icon: const Icon(Icons.edit_rounded),
          label: const Text('Editar'),
        ),
        TextButton.icon(
          onPressed: () async {
            if (!await confirm(context, '¿Eliminar "${i.name}"?')) return;
            await store.delete(i.id);
            if (context.mounted) Navigator.pop(context);
          },
          icon: const Icon(Icons.delete_outline_rounded),
          label: const Text('Eliminar'),
        ),
      ]),
      const SectionTitle('Historial'),
      if (i.history.isEmpty) const Text('Sin eventos.'),
      for (final h in i.history.reversed.take(20))
        ListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.history_rounded, size: 18),
          title: Text('${h['text']}'),
          subtitle: Text(parseDate(h['at']) == null ? '' : fmtDateTime(parseDate(h['at'])!)),
        ),
    ]);
  }

  Future<void> _loan(BuildContext context, WidgetRef ref, Instrument i, int available) async {
    final who = TextEditingController();
    final qty = TextEditingController(text: '1');
    var due = DateTime.now().add(const Duration(days: 7));
    final key = GlobalKey<FormState>();
    await showDialog<void>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: Text('Prestar ${i.name}'),
          content: Form(
            key: key,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextFormField(
                controller: who,
                decoration: const InputDecoration(labelText: 'Persona responsable'),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: qty,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: 'Cantidad (máx. $available)'),
                validator: (v) {
                  final n = int.tryParse(v ?? '') ?? 0;
                  return n < 1 || n > available ? 'Entre 1 y $available' : null;
                },
              ),
              const SizedBox(height: 12),
              DateField(label: 'Fecha de devolución', value: due, onChanged: (d) => set(() => due = d ?? due)),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                if (!key.currentState!.validate()) return;
                final store = ref.read(storeProvider);
                final n = int.parse(qty.text);
                final loan = await store.put(T.loan, {
                  'instrumentId': i.id,
                  'borrower': who.text.trim(),
                  'quantity': n,
                  'loanedAt': DateTime.now().toUtc().toIso8601String(),
                  'dueAt': due.toUtc().toIso8601String(),
                  'returnedAt': null,
                });
                await store.put(T.instrument, {
                  ...i.doc.data,
                  'status': n >= available ? 'loaned' : i.status,
                  'history': [...i.history, _event('Préstamo a ${who.text.trim()} (×$n)')],
                }, id: i.id);
                await LocalNotifications.instance.scheduleAt(LocalNotifications.idFor(loan.id), due.subtract(const Duration(days: 1)),
                    'Devolución de instrumental mañana', '${i.name} — ${who.text.trim()}');
                if (c.mounted) Navigator.pop(c);
              },
              child: const Text('Registrar préstamo'),
            ),
          ],
        ),
      ),
    );
  }
}
