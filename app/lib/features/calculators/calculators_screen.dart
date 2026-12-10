import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/widgets/common.dart';

// ------------------------------------------------------------ lógica pura

/// Promedio ponderado. Si no hay pesos, promedio simple.
double? weightedAverage(List<({double score, double weight})> items) {
  if (items.isEmpty) return null;
  final w = items.fold(0.0, (a, i) => a + i.weight);
  if (w <= 0) return items.fold(0.0, (a, i) => a + i.score) / items.length;
  return items.fold(0.0, (a, i) => a + i.score * i.weight) / w;
}

/// Calificación necesaria en lo que resta para alcanzar [target].
/// Pesos en porcentaje (0–100). Devuelve null si ya no queda peso.
double? neededScore(List<({double score, double weight})> done, double target) {
  final used = done.fold(0.0, (a, i) => a + i.weight);
  final remaining = 100 - used;
  if (remaining <= 0) return null;
  final earned = done.fold(0.0, (a, i) => a + i.score * i.weight);
  return (target * 100 - earned) / remaining;
}

/// Conversión de unidades por familia.
const unitFamilies = <String, Map<String, double>>{
  'Longitud': {'mm': 1, 'cm': 10, 'm': 1000, 'µm': 0.001},
  'Volumen': {'ml': 1, 'L': 1000, 'µl': 0.001, 'cc': 1},
  'Masa': {'mg': 1, 'g': 1000, 'kg': 1000000, 'µg': 0.001},
};

double convert(double v, String family, String from, String to) {
  final f = unitFamilies[family]!;
  return v * f[from]! / f[to]!;
}

double celsiusToF(double c) => c * 9 / 5 + 32;
double fToCelsius(double f) => (f - 32) * 5 / 9;

/// Solución al X % (p/v) = X × 10 mg/ml.
double percentToMgPerMl(double pct) => pct * 10;

/// Diluciones: C1·V1 = C2·V2 → V1.
double dilutionV1({required double c1, required double c2, required double v2}) => c2 * v2 / c1;

// ------------------------------------------------------------ UI

class CalculatorsScreen extends StatelessWidget {
  const CalculatorsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 4,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Calculadoras'),
          bottom: const TabBar(isScrollable: true, tabs: [
            Tab(text: 'Calificaciones'),
            Tab(text: 'Presupuesto'),
            Tab(text: 'Unidades'),
            Tab(text: 'Soluciones'),
          ]),
        ),
        body: const TabBarView(children: [_GradesTab(), _BudgetTab(), _UnitsTab(), _SolutionsTab()]),
      ),
    );
  }
}

class _GradesTab extends ConsumerStatefulWidget {
  const _GradesTab();
  @override
  ConsumerState<_GradesTab> createState() => _GradesTabState();
}

class _GradesTabState extends ConsumerState<_GradesTab> {
  String? _subject;
  final _target = TextEditingController(text: '8');

  @override
  void dispose() {
    _target.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final subjects = ref.watch(docsProvider(T.subject)).value ?? [];
    final grades = ref.watch(docsProvider(T.grade)).value ?? [];
    final mine = grades.where((g) => g.data['subjectId'] == _subject).toList();
    final items = [for (final g in mine) (score: toDouble(g.data['score']), weight: toDouble(g.data['weight']))];
    final avg = weightedAverage(items);
    final need = neededScore(items, toDouble(_target.text));
    final overall = <String, double>{};
    for (final s in subjects) {
      final a = weightedAverage([
        for (final g in grades.where((g) => g.data['subjectId'] == s.id)) (score: toDouble(g.data['score']), weight: toDouble(g.data['weight']))
      ]);
      if (a != null) overall['${s.data['name']}'] = a;
    }
    final general = overall.isEmpty ? null : overall.values.reduce((a, b) => a + b) / overall.length;
    return PageBody(children: [
      if (subjects.isEmpty)
        const EmptyState(icon: Icons.class_outlined, title: 'Primero registra tus materias', message: 'Ve a Organizador → Materias.')
      else ...[
        DropdownButtonFormField<String>(
          initialValue: _subject,
          decoration: const InputDecoration(labelText: 'Materia'),
          items: [for (final s in subjects) DropdownMenuItem(value: s.id, child: Text('${s.data['name']}'))],
          onChanged: (v) => setState(() => _subject = v),
        ),
        if (_subject != null) ...[
          const SizedBox(height: 12),
          ResponsiveGrid(minItemWidth: 160, children: [
            StatCard(label: 'Promedio ponderado', value: avg == null ? '—' : avg.toStringAsFixed(2), icon: Icons.functions_rounded),
            StatCard(
              label: 'Peso evaluado',
              value: '${items.fold(0.0, (a, i) => a + i.weight).toStringAsFixed(0)} %',
              icon: Icons.pie_chart_rounded,
              color: HadaColors.teal,
            ),
          ]),
          SectionTitle('Evaluaciones', trailing: TextButton.icon(onPressed: () => _edit(context), icon: const Icon(Icons.add_rounded), label: const Text('Agregar'))),
          if (mine.isEmpty) const Text('Agrega parciales, prácticas o proyectos con su porcentaje.'),
          for (final g in mine)
            Card(
              margin: const EdgeInsets.only(bottom: 6),
              child: ListTile(
                title: Text('${g.data['name']}'),
                subtitle: Text('Peso ${toDouble(g.data['weight']).toStringAsFixed(0)} %'),
                trailing: Text(toDouble(g.data['score']).toStringAsFixed(1), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                onTap: () => _edit(context, existing: g),
              ),
            ),
          const SectionTitle('¿Cuánto necesito?'),
          Row(children: [
            SizedBox(
              width: 140,
              child: TextField(
                controller: _target,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Calificación meta'),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Text(need == null
                  ? 'Ya se evaluó el 100 % del curso.'
                  : need <= 0
                      ? 'Ya alcanzaste la meta con lo evaluado.'
                      : 'Necesitas promediar ${need.toStringAsFixed(2)} en el ${(100 - items.fold(0.0, (a, i) => a + i.weight)).toStringAsFixed(0)} % restante.'),
            ),
          ]),
        ],
        if (overall.isNotEmpty) ...[
          const SectionTitle('Promedio general'),
          Card(
            child: Column(children: [
              for (final e in overall.entries) ListTile(dense: true, title: Text(e.key), trailing: Text(e.value.toStringAsFixed(2))),
              const Divider(),
              ListTile(title: const Text('General', style: TextStyle(fontWeight: FontWeight.w700)), trailing: Text(general!.toStringAsFixed(2), style: const TextStyle(fontWeight: FontWeight.w800))),
            ]),
          ),
        ],
      ],
    ]);
  }

  Future<void> _edit(BuildContext context, {Doc? existing}) async {
    final name = TextEditingController(text: '${existing?.data['name'] ?? ''}');
    final score = TextEditingController(text: existing == null ? '' : '${existing.data['score']}');
    final weight = TextEditingController(text: existing == null ? '' : '${existing.data['weight']}');
    await showFormSheet<void>(context, title: 'Evaluación', builder: (c) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(controller: name, decoration: const InputDecoration(labelText: 'Nombre (p. ej. Parcial 1)')),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: TextField(controller: score, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Calificación'))),
          const SizedBox(width: 12),
          Expanded(child: TextField(controller: weight, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Peso %'))),
        ]),
        const SizedBox(height: 16),
        Row(children: [
          if (existing != null)
            TextButton(
                onPressed: () async {
                  await ref.read(storeProvider).delete(existing.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Eliminar')),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              final w = toDouble(weight.text);
              if (name.text.trim().isEmpty || w < 0 || w > 100) return toast(c, 'Revisa nombre y peso (0–100).');
              await ref.read(storeProvider).put(T.grade, {'subjectId': _subject, 'name': name.text.trim(), 'score': toDouble(score.text), 'weight': w}, id: existing?.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]);
    });
  }
}

class _BudgetTab extends ConsumerStatefulWidget {
  const _BudgetTab();
  @override
  ConsumerState<_BudgetTab> createState() => _BudgetTabState();
}

class _BudgetTabState extends ConsumerState<_BudgetTab> {
  final _rows = <({TextEditingController name, TextEditingController qty, TextEditingController price})>[];
  final _contingency = TextEditingController(text: '10');

  @override
  void initState() {
    super.initState();
    _add();
  }

  void _add() => _rows.add((name: TextEditingController(), qty: TextEditingController(text: '1'), price: TextEditingController()));

  @override
  void dispose() {
    for (final r in _rows) {
      r.name.dispose();
      r.qty.dispose();
      r.price.dispose();
    }
    _contingency.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cur = ref.watch(settingsProvider).currency;
    final subtotal = _rows.fold(0.0, (a, r) => a + toDouble(r.qty.text) * toDouble(r.price.text));
    final extra = subtotal * toDouble(_contingency.text) / 100;
    return PageBody(children: [
      const Text('Estima el costo de una práctica o semestre. Para listas guardadas usa Materiales → Listas por práctica.'),
      const SizedBox(height: 12),
      for (final r in _rows)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(flex: 4, child: TextField(controller: r.name, decoration: const InputDecoration(hintText: 'Concepto'), onChanged: (_) => setState(() {}))),
            const SizedBox(width: 6),
            Expanded(flex: 2, child: TextField(controller: r.qty, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Cant.'), onChanged: (_) => setState(() {}))),
            const SizedBox(width: 6),
            Expanded(flex: 3, child: TextField(controller: r.price, keyboardType: TextInputType.number, decoration: const InputDecoration(hintText: 'Precio'), onChanged: (_) => setState(() {}))),
            IconButton(
                onPressed: _rows.length == 1
                    ? null
                    : () => setState(() {
                          _rows.remove(r);
                        }),
                icon: const Icon(Icons.close_rounded)),
          ]),
        ),
      Align(alignment: Alignment.centerLeft, child: TextButton.icon(onPressed: () => setState(_add), icon: const Icon(Icons.add_rounded), label: const Text('Agregar concepto'))),
      const SizedBox(height: 8),
      SizedBox(
        width: 200,
        child: TextField(controller: _contingency, keyboardType: TextInputType.number, decoration: const InputDecoration(labelText: 'Imprevistos %'), onChanged: (_) => setState(() {})),
      ),
      const SizedBox(height: 12),
      Card(
        child: Column(children: [
          ListTile(title: const Text('Subtotal'), trailing: Text(fmtMoney(subtotal, '$cur '))),
          ListTile(title: const Text('Imprevistos'), trailing: Text(fmtMoney(extra, '$cur '))),
          ListTile(
            title: const Text('Total estimado', style: TextStyle(fontWeight: FontWeight.w700)),
            trailing: Text(fmtMoney(subtotal + extra, '$cur '), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
      ),
    ]);
  }
}

class _UnitsTab extends StatefulWidget {
  const _UnitsTab();
  @override
  State<_UnitsTab> createState() => _UnitsTabState();
}

class _UnitsTabState extends State<_UnitsTab> {
  String _family = 'Longitud';
  String _from = 'mm';
  String _to = 'cm';
  final _v = TextEditingController(text: '1');
  final _temp = TextEditingController(text: '134');

  @override
  void dispose() {
    _v.dispose();
    _temp.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final units = unitFamilies[_family]!.keys.toList();
    final out = convert(toDouble(_v.text), _family, _from, _to);
    final c = toDouble(_temp.text);
    return PageBody(children: [
      SegmentedButton<String>(
        segments: [for (final f in unitFamilies.keys) ButtonSegment(value: f, label: Text(f))],
        selected: {_family},
        onSelectionChanged: (s) => setState(() {
          _family = s.first;
          final u = unitFamilies[_family]!.keys.toList();
          _from = u[0];
          _to = u[1];
        }),
      ),
      const SizedBox(height: 12),
      Row(children: [
        Expanded(child: TextField(controller: _v, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Valor'), onChanged: (_) => setState(() {}))),
        const SizedBox(width: 8),
        DropdownButton<String>(value: _from, items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u))], onChanged: (v) => setState(() => _from = v!)),
        const Padding(padding: EdgeInsets.symmetric(horizontal: 8), child: Icon(Icons.arrow_forward_rounded)),
        DropdownButton<String>(value: _to, items: [for (final u in units) DropdownMenuItem(value: u, child: Text(u))], onChanged: (v) => setState(() => _to = v!)),
      ]),
      const SizedBox(height: 12),
      Card(child: ListTile(title: const Text('Resultado'), trailing: Text('${_fmt(out)} $_to', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)))),
      const SectionTitle('Temperatura'),
      TextField(controller: _temp, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Valor'), onChanged: (_) => setState(() {})),
      const SizedBox(height: 8),
      Card(
        child: Column(children: [
          ListTile(title: Text('$c °C →'), trailing: Text('${_fmt(celsiusToF(c))} °F')),
          ListTile(title: Text('$c °F →'), trailing: Text('${_fmt(fToCelsius(c))} °C')),
        ]),
      ),
    ]);
  }
}

String _fmt(double v) {
  if (v == v.roundToDouble() && v.abs() < 1e12) return v.toInt().toString();
  return v.abs() >= 0.01 ? v.toStringAsFixed(3).replaceFirst(RegExp(r'0+$'), '') : v.toStringAsExponential(3);
}

class _SolutionsTab extends StatefulWidget {
  const _SolutionsTab();
  @override
  State<_SolutionsTab> createState() => _SolutionsTabState();
}

class _SolutionsTabState extends State<_SolutionsTab> {
  final _pct = TextEditingController(text: '2');
  final _c1 = TextEditingController(text: '5.25');
  final _c2 = TextEditingController(text: '2.5');
  final _v2 = TextEditingController(text: '100');

  @override
  void dispose() {
    for (final c in [_pct, _c1, _c2, _v2]) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c1 = toDouble(_c1.text), c2 = toDouble(_c2.text), v2 = toDouble(_v2.text);
    final valid = c1 > 0 && c2 > 0 && v2 > 0 && c2 <= c1;
    final v1 = valid ? dilutionV1(c1: c1, c2: c2, v2: v2) : null;
    return PageBody(children: [
      const DisclaimerBanner('Cálculos matemáticos de apoyo. Las concentraciones, dosis máximas y protocolos los define tu docente y la guía institucional.'),
      const SectionTitle('Porcentaje a mg/ml (p/v)'),
      TextField(controller: _pct, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'Concentración %', suffixText: '%'), onChanged: (_) => setState(() {})),
      const SizedBox(height: 8),
      Card(child: ListTile(title: const Text('Equivale a'), trailing: Text('${_fmt(percentToMgPerMl(toDouble(_pct.text)))} mg/ml', style: const TextStyle(fontWeight: FontWeight.w800)))),
      const SectionTitle('Dilución (C₁·V₁ = C₂·V₂)'),
      Row(children: [
        Expanded(child: TextField(controller: _c1, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'C₁ stock %'), onChanged: (_) => setState(() {}))),
        const SizedBox(width: 8),
        Expanded(child: TextField(controller: _c2, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'C₂ deseada %'), onChanged: (_) => setState(() {}))),
        const SizedBox(width: 8),
        Expanded(child: TextField(controller: _v2, keyboardType: const TextInputType.numberWithOptions(decimal: true), decoration: const InputDecoration(labelText: 'V₂ final ml'), onChanged: (_) => setState(() {}))),
      ]),
      const SizedBox(height: 8),
      Card(
        child: ListTile(
          title: Text(v1 == null ? 'Revisa los valores (C₂ debe ser menor o igual que C₁)' : 'Toma ${_fmt(v1)} ml de stock'),
          subtitle: v1 == null ? null : Text('y completa con ${_fmt(v2 - v1)} ml de diluyente hasta ${_fmt(v2)} ml.'),
        ),
      ),
    ]);
  }
}
