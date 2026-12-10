import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/ai/ai_service.dart';
import '../../core/db/entity_store.dart';
import '../../core/providers.dart';
import '../../core/util/notifications.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';
import 'organizer_logic.dart';

const subjectColors = [0xFF2563EB, 0xFF10B981, 0xFFF59E0B, 0xFFEF4444, 0xFF7C3AED, 0xFF0D9488, 0xFFDB2777, 0xFF64748B];

class OrganizerScreen extends ConsumerWidget {
  const OrganizerScreen({super.key, this.initialTab = 0});
  final int initialTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 4,
      initialIndex: initialTab.clamp(0, 3),
      child: Builder(builder: (context) {
        return Scaffold(
          appBar: AppBar(
            title: const Text('Organizador académico'),
            actions: [
              IconButton(
                tooltip: 'Plan de estudio',
                icon: const Icon(Icons.auto_graph_rounded),
                onPressed: () => showStudyPlan(context, ref),
              ),
            ],
            bottom: const TabBar(isScrollable: true, tabs: [
              Tab(text: 'Agenda'),
              Tab(text: 'Pendientes'),
              Tab(text: 'Horario'),
              Tab(text: 'Materias'),
            ]),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () {
              final i = DefaultTabController.of(context).index;
              if (i == 2) {
                editSlot(context, ref);
              } else if (i == 3) {
                editSubject(context, ref);
              } else {
                editTask(context, ref);
              }
            },
            icon: const Icon(Icons.add_rounded),
            label: const Text('Agregar'),
          ),
          body: const TabBarView(children: [_AgendaTab(), _TasksTab(), _ScheduleTab(), _SubjectsTab()]),
        );
      }),
    );
  }
}

// ------------------------------------------------------------------- Agenda

class _AgendaTab extends ConsumerStatefulWidget {
  const _AgendaTab();
  @override
  ConsumerState<_AgendaTab> createState() => _AgendaTabState();
}

class _AgendaTabState extends ConsumerState<_AgendaTab> {
  late DateTime _month;
  late DateTime _selected;

  @override
  void initState() {
    super.initState();
    final n = DateTime.now();
    _month = DateTime(n.year, n.month);
    _selected = DateTime(n.year, n.month, n.day);
  }

  @override
  Widget build(BuildContext context) {
    final tasks = (ref.watch(docsProvider(T.task)).value ?? []).map(TaskItem.new).toList();
    final slots = (ref.watch(docsProvider(T.scheduleSlot)).value ?? []).map(SlotItem.new).toList();
    final subjects = {for (final d in ref.watch(docsProvider(T.subject)).value ?? <Doc>[]) d.id: SubjectItem(d)};
    bool sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
    final dayTasks = tasks.where((t) => t.dueAt != null && sameDay(t.dueAt!.toLocal(), _selected)).toList();
    final daySlots = slots.where((s) => s.weekday == _selected.weekday).toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    final overload = detectOverload(tasks);

    return PageBody(children: [
      if (overload.isNotEmpty) ...[
        const SizedBox(height: 8),
        for (final w in overload)
          Padding(padding: const EdgeInsets.only(bottom: 6), child: DisclaimerBanner('Posible sobrecarga · $w')),
      ],
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: MonthCalendar(
            month: _month,
            selected: _selected,
            markers: {
              for (final t in tasks)
                if (t.dueAt != null && !t.done)
                  DateTime(t.dueAt!.toLocal().year, t.dueAt!.toLocal().month, t.dueAt!.toLocal().day): t.kind == 'exam'
                      ? HadaColors.red
                      : HadaColors.blue,
            },
            onMonth: (m) => setState(() => _month = m),
            onSelect: (d) => setState(() => _selected = d),
          ),
        ),
      ),
      SectionTitle('${weekdaysLong[_selected.weekday - 1]} ${fmtDate(_selected)}'),
      if (daySlots.isEmpty && dayTasks.isEmpty)
        EmptyState(
          icon: Icons.event_available_rounded,
          title: 'Día libre',
          message: 'No hay clases ni pendientes para este día.',
          action: OutlinedButton.icon(
            onPressed: () => editTask(context, ref, presetDate: _selected.add(const Duration(hours: 9))),
            icon: const Icon(Icons.add_rounded),
            label: const Text('Agregar pendiente'),
          ),
        ),
      for (final s in daySlots)
        Card(
          child: ListTile(
            leading: Container(width: 6, height: 36, color: Color(subjects[s.subjectId]?.color ?? 0xFF64748B)),
            title: Text(subjects[s.subjectId]?.name ?? 'Materia eliminada'),
            subtitle: Text('${s.start} – ${s.end}${s.room.isEmpty ? '' : ' · ${s.room}'}'),
            trailing: const Icon(Icons.class_rounded),
          ),
        ),
      for (final t in dayTasks) TaskTile(task: t, subject: subjects[t.subjectId]),
    ]);
  }
}

/// Calendario mensual propio (sin dependencias externas).
class MonthCalendar extends StatelessWidget {
  const MonthCalendar({
    super.key,
    required this.month,
    required this.selected,
    required this.onMonth,
    required this.onSelect,
    this.markers = const {},
  });
  final DateTime month;
  final DateTime selected;
  final ValueChanged<DateTime> onMonth;
  final ValueChanged<DateTime> onSelect;
  final Map<DateTime, Color> markers;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final first = DateTime(month.year, month.month);
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final today = DateTime.now();
    return Column(children: [
      Row(children: [
        IconButton(
            tooltip: 'Mes anterior',
            onPressed: () => onMonth(DateTime(month.year, month.month - 1)),
            icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(
          child: Text('${monthsLong[month.month - 1]} ${month.year}',
              textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
        ),
        IconButton(
            tooltip: 'Mes siguiente',
            onPressed: () => onMonth(DateTime(month.year, month.month + 1)),
            icon: const Icon(Icons.chevron_right_rounded)),
      ]),
      Row(children: [
        for (final d in ['L', 'M', 'X', 'J', 'V', 'S', 'D'])
          Expanded(child: Center(child: Text(d, style: Theme.of(context).textTheme.bodySmall))),
      ]),
      const SizedBox(height: 4),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        childAspectRatio: 1.15,
        children: [
          for (var i = 0; i < offset; i++) const SizedBox(),
          for (var d = 1; d <= daysInMonth; d++)
            Builder(builder: (context) {
              final date = DateTime(month.year, month.month, d);
              final isSel = date == selected;
              final isToday = date.year == today.year && date.month == today.month && date.day == today.day;
              final marker = markers[date];
              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => onSelect(date),
                child: Container(
                  margin: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    color: isSel ? scheme.primary : null,
                    borderRadius: BorderRadius.circular(10),
                    border: isToday && !isSel ? Border.all(color: scheme.primary) : null,
                  ),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Text('$d', style: TextStyle(color: isSel ? scheme.onPrimary : null, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 2),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                          color: marker == null ? Colors.transparent : (isSel ? scheme.onPrimary : marker),
                          shape: BoxShape.circle),
                    ),
                  ]),
                ),
              );
            }),
        ],
      ),
    ]);
  }
}

// ------------------------------------------------------------------- Tareas

class _TasksTab extends ConsumerStatefulWidget {
  const _TasksTab();
  @override
  ConsumerState<_TasksTab> createState() => _TasksTabState();
}

class _TasksTabState extends ConsumerState<_TasksTab> {
  String _filter = 'pending';
  String? _kind;

  @override
  Widget build(BuildContext context) {
    final all = (ref.watch(docsProvider(T.task)).value ?? []).map(TaskItem.new).toList();
    final subjects = {for (final d in ref.watch(docsProvider(T.subject)).value ?? <Doc>[]) d.id: SubjectItem(d)};
    final now = DateTime.now();
    var list = all.where((t) => switch (_filter) {
          'pending' => !t.done,
          'overdue' => t.overdue(now),
          'done' => t.done,
          _ => true,
        });
    if (_kind != null) list = list.where((t) => t.kind == _kind);
    final sorted = sortByUrgency(list.toList());
    return PageBody(children: [
      const SizedBox(height: 8),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final f in const {'pending': 'Pendientes', 'overdue': 'Vencidas', 'done': 'Completadas', 'all': 'Todas'}.entries)
          ChoiceChip(label: Text(f.value), selected: _filter == f.key, onSelected: (_) => setState(() => _filter = f.key)),
        const SizedBox(width: 8),
        for (final k in taskKinds.entries)
          FilterChip(
            label: Text(k.value),
            selected: _kind == k.key,
            onSelected: (v) => setState(() => _kind = v ? k.key : null),
          ),
      ]),
      const SizedBox(height: 12),
      if (sorted.isEmpty)
        EmptyState(
          icon: Icons.task_alt_rounded,
          title: 'Nada por aquí',
          message: 'Registra tareas, exámenes, proyectos, entregas y prácticas.',
          action: FilledButton.icon(
              onPressed: () => editTask(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Nuevo pendiente')),
        ),
      for (final t in sorted) TaskTile(task: t, subject: subjects[t.subjectId]),
    ]);
  }
}

class TaskTile extends ConsumerWidget {
  const TaskTile({super.key, required this.task, this.subject});
  final TaskItem task;
  final SubjectItem? subject;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final signal = task.done
        ? Signal.green
        : task.overdue(now)
            ? Signal.red
            : (task.dueAt != null && task.dueAt!.difference(now).inHours < 48)
                ? Signal.amber
                : Signal.neutral;
    final sub = task.subtasks;
    final doneSub = sub.where((s) => s['done'] == true).length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Card(
        child: ListTile(
          onTap: () => editTask(context, ref, existing: task),
          leading: Checkbox(
            value: task.done,
            onChanged: (v) async {
              final store = ref.read(storeProvider);
              await store.put(T.task, {...task.doc.data, 'status': v == true ? 'done' : 'pending'}, id: task.id);
              if (v == true) {
                await awardXp(store, 'task', 10, note: task.title);
                await LocalNotifications.instance.cancel(LocalNotifications.idFor(task.id));
              }
            },
          ),
          title: Text(task.title,
              style: TextStyle(decoration: task.done ? TextDecoration.lineThrough : null, fontWeight: FontWeight.w600)),
          subtitle: Text([
            taskKinds[task.kind] ?? task.kind,
            if (subject != null) subject!.name,
            if (task.dueAt != null) fmtDateTime(task.dueAt!),
            if (sub.isNotEmpty) '$doneSub/${sub.length} subtareas',
          ].join(' · ')),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Pill(priorities[task.priority] ?? '', color: task.priority == 1 ? HadaColors.red : HadaColors.blue),
            const SizedBox(width: 8),
            SignalDot(signal),
          ]),
        ),
      ),
    );
  }
}

Future<void> editTask(BuildContext context, WidgetRef ref, {TaskItem? existing, DateTime? presetDate}) async {
  final title = TextEditingController(text: existing?.title ?? '');
  final notes = TextEditingController(text: existing?.notes ?? '');
  var kind = existing?.kind ?? 'task';
  var priority = existing?.priority ?? 2;
  var due = existing?.dueAt ?? presetDate;
  var subjectId = existing?.subjectId;
  final subtasks = [...?existing?.subtasks];
  final newSub = TextEditingController();
  final subjects = (ref.read(docsProvider(T.subject)).value ?? []).map(SubjectItem.new).toList();
  final formKey = GlobalKey<FormState>();

  await showFormSheet(context, title: existing == null ? 'Nuevo pendiente' : 'Editar pendiente', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Form(
        key: formKey,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: title,
            autofocus: existing == null,
            decoration: const InputDecoration(labelText: 'Título'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Escribe un título' : null,
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in taskKinds.entries)
              ChoiceChip(label: Text(k.value), selected: kind == k.key, onSelected: (_) => set(() => kind = k.key)),
          ]),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: subjects.any((s) => s.id == subjectId) ? subjectId : null,
            decoration: const InputDecoration(labelText: 'Materia'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Sin materia')),
              for (final s in subjects) DropdownMenuItem(value: s.id, child: Text(s.name)),
            ],
            onChanged: (v) => subjectId = v,
          ),
          const SizedBox(height: 12),
          DateField(label: 'Fecha límite', value: due, withTime: true, onChanged: (d) => set(() => due = d)),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: [for (final p in priorities.entries) ButtonSegment(value: p.key, label: Text(p.value))],
            selected: {priority},
            onSelectionChanged: (s) => set(() => priority = s.first),
          ),
          const SizedBox(height: 12),
          TextField(controller: notes, maxLines: 3, decoration: const InputDecoration(labelText: 'Notas')),
          const SizedBox(height: 12),
          Text('Subtareas (divide proyectos grandes)', style: Theme.of(c).textTheme.labelLarge),
          for (var i = 0; i < subtasks.length; i++)
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              value: subtasks[i]['done'] == true,
              title: Text('${subtasks[i]['title']}'),
              onChanged: (v) => set(() => subtasks[i] = {...subtasks[i], 'done': v == true}),
              secondary: IconButton(
                  tooltip: 'Quitar subtarea',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () => set(() => subtasks.removeAt(i))),
            ),
          Row(children: [
            Expanded(child: TextField(controller: newSub, decoration: const InputDecoration(hintText: 'Nueva subtarea'))),
            IconButton(
              tooltip: 'Agregar subtarea',
              icon: const Icon(Icons.add_circle_rounded),
              onPressed: () {
                if (newSub.text.trim().isEmpty) return;
                set(() => subtasks.add({'title': newSub.text.trim(), 'done': false}));
                newSub.clear();
              },
            ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            if (existing != null)
              TextButton.icon(
                onPressed: () async {
                  if (!await confirm(c, '¿Eliminar este pendiente?')) return;
                  await ref.read(storeProvider).delete(existing.id);
                  await LocalNotifications.instance.cancel(LocalNotifications.idFor(existing.id));
                  if (c.mounted) Navigator.pop(c);
                },
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Eliminar'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final doc = await ref.read(storeProvider).put(T.task, {
                  ...?existing?.doc.data,
                  'title': title.text.trim(),
                  'kind': kind,
                  'subjectId': subjectId,
                  'dueAt': due?.toUtc().toIso8601String(),
                  'priority': priority,
                  'status': existing?.status ?? 'pending',
                  'notes': notes.text.trim(),
                  'subtasks': subtasks,
                }, id: existing?.id);
                if (due != null) {
                  await LocalNotifications.instance.scheduleAt(LocalNotifications.idFor(doc.id), due!.subtract(const Duration(hours: 24)),
                      '${taskKinds[kind]} mañana', title.text.trim());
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

// ------------------------------------------------------------------ Horario

class _ScheduleTab extends ConsumerWidget {
  const _ScheduleTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final slots = (ref.watch(docsProvider(T.scheduleSlot)).value ?? []).map(SlotItem.new).toList();
    final subjects = {for (final d in ref.watch(docsProvider(T.subject)).value ?? <Doc>[]) d.id: SubjectItem(d)};
    if (slots.isEmpty) {
      return PageBody(children: [
        EmptyState(
          icon: Icons.calendar_view_week_rounded,
          title: 'Arma tu horario',
          message: subjects.isEmpty ? 'Primero registra tus materias.' : 'Agrega las clases de cada materia.',
          action: FilledButton.icon(
            onPressed: () => subjects.isEmpty ? editSubject(context, ref) : editSlot(context, ref),
            icon: const Icon(Icons.add_rounded),
            label: Text(subjects.isEmpty ? 'Nueva materia' : 'Nueva clase'),
          ),
        ),
      ]);
    }
    return PageBody(children: [
      for (var wd = 1; wd <= 7; wd++)
        if (slots.any((s) => s.weekday == wd)) ...[
          SectionTitle(weekdaysLong[wd - 1]),
          for (final s in (slots.where((s) => s.weekday == wd).toList()..sort((a, b) => a.startMinutes.compareTo(b.startMinutes))))
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Card(
                child: ListTile(
                  onTap: () => editSlot(context, ref, existing: s),
                  leading: CircleAvatar(backgroundColor: Color(subjects[s.subjectId]?.color ?? 0xFF64748B), radius: 8),
                  title: Text(subjects[s.subjectId]?.name ?? 'Materia eliminada'),
                  subtitle: Text('${s.start} – ${s.end}${s.room.isEmpty ? '' : ' · ${s.room}'}'),
                ),
              ),
            ),
        ],
    ]);
  }
}

Future<void> editSlot(BuildContext context, WidgetRef ref, {SlotItem? existing}) async {
  final subjects = (ref.read(docsProvider(T.subject)).value ?? []).map(SubjectItem.new).toList();
  if (subjects.isEmpty) {
    toast(context, 'Registra primero una materia');
    return editSubject(context, ref);
  }
  var subjectId = existing?.subjectId ?? subjects.first.id;
  var weekday = existing?.weekday ?? 1;
  var start = existing?.start ?? '08:00';
  var end = existing?.end ?? '10:00';
  final room = TextEditingController(text: existing?.room ?? '');
  Future<String?> pickTime(BuildContext c, String current) async {
    final p = current.split(':');
    final t = await showTimePicker(context: c, initialTime: TimeOfDay(hour: toInt(p[0]), minute: toInt(p[1])));
    return t == null ? null : '${two(t.hour)}:${two(t.minute)}';
  }

  await showFormSheet(context, title: existing == null ? 'Nueva clase' : 'Editar clase', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        DropdownButtonFormField<String>(
          initialValue: subjects.any((s) => s.id == subjectId) ? subjectId : subjects.first.id,
          decoration: const InputDecoration(labelText: 'Materia'),
          items: [for (final s in subjects) DropdownMenuItem(value: s.id, child: Text(s.name))],
          onChanged: (v) => subjectId = v ?? subjectId,
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<int>(
          initialValue: weekday,
          decoration: const InputDecoration(labelText: 'Día'),
          items: [for (var i = 1; i <= 7; i++) DropdownMenuItem(value: i, child: Text(weekdaysLong[i - 1]))],
          onChanged: (v) => weekday = v ?? 1,
        ),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: OutlinedButton(
                onPressed: () async {
                  final v = await pickTime(c, start);
                  if (v != null) set(() => start = v);
                },
                child: Text('Inicio $start')),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: OutlinedButton(
                onPressed: () async {
                  final v = await pickTime(c, end);
                  if (v != null) set(() => end = v);
                },
                child: Text('Fin $end')),
          ),
        ]),
        const SizedBox(height: 12),
        TextField(controller: room, decoration: const InputDecoration(labelText: 'Aula / clínica')),
        const SizedBox(height: 16),
        Row(children: [
          if (existing != null)
            TextButton(
                onPressed: () async {
                  await ref.read(storeProvider).delete(existing.doc.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Eliminar')),
          const Spacer(),
          FilledButton(
            onPressed: () async {
              if (SlotItem.minutesOf(end) <= SlotItem.minutesOf(start)) {
                toast(c, 'La hora de fin debe ser posterior al inicio');
                return;
              }
              await ref.read(storeProvider).put(
                  T.scheduleSlot,
                  {'subjectId': subjectId, 'weekday': weekday, 'start': start, 'end': end, 'room': room.text.trim()},
                  id: existing?.doc.id);
              if (c.mounted) Navigator.pop(c);
            },
            child: const Text('Guardar'),
          ),
        ]),
      ]);
    });
  });
}

// ----------------------------------------------------------------- Materias

class _SubjectsTab extends ConsumerWidget {
  const _SubjectsTab();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final subjects = (ref.watch(docsProvider(T.subject)).value ?? []).map(SubjectItem.new).toList();
    final tasks = (ref.watch(docsProvider(T.task)).value ?? []).map(TaskItem.new).toList();
    if (subjects.isEmpty) {
      return PageBody(children: [
        EmptyState(
          icon: Icons.menu_book_rounded,
          title: 'Sin materias',
          message: 'Registra tus materias con profesor y aula.',
          action: FilledButton.icon(
              onPressed: () => editSubject(context, ref), icon: const Icon(Icons.add_rounded), label: const Text('Nueva materia')),
        ),
      ]);
    }
    return PageBody(children: [
      const SizedBox(height: 8),
      ResponsiveGrid(children: [
        for (final s in subjects)
          Card(
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: () => editSubject(context, ref, existing: s),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(children: [
                  Container(width: 8, height: 48, decoration: BoxDecoration(color: Color(s.color), borderRadius: BorderRadius.circular(4))),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(s.name, style: const TextStyle(fontWeight: FontWeight.w700)),
                      if (s.professor.isNotEmpty) Text('Prof. ${s.professor}', style: Theme.of(context).textTheme.bodySmall),
                      Text('${tasks.where((t) => t.subjectId == s.id && !t.done).length} pendientes',
                          style: Theme.of(context).textTheme.bodySmall),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ]),
    ]);
  }
}

Future<void> editSubject(BuildContext context, WidgetRef ref, {SubjectItem? existing}) async {
  final name = TextEditingController(text: existing?.name ?? '');
  final prof = TextEditingController(text: existing?.professor ?? '');
  final email = TextEditingController(text: '${existing?.doc.data['professorEmail'] ?? ''}');
  final room = TextEditingController(text: existing?.room ?? '');
  var color = existing?.color ?? subjectColors.first;
  final key = GlobalKey<FormState>();
  await showFormSheet(context, title: existing == null ? 'Nueva materia' : 'Editar materia', builder: (c) {
    return StatefulBuilder(builder: (c, set) {
      return Form(
        key: key,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Nombre de la materia'),
            validator: (v) => (v ?? '').trim().isEmpty ? 'Obligatorio' : null,
          ),
          const SizedBox(height: 12),
          TextField(controller: prof, decoration: const InputDecoration(labelText: 'Profesor(a)')),
          const SizedBox(height: 12),
          TextField(controller: email, decoration: const InputDecoration(labelText: 'Correo del profesor(a)')),
          const SizedBox(height: 12),
          TextField(controller: room, decoration: const InputDecoration(labelText: 'Aula / clínica')),
          const SizedBox(height: 12),
          Wrap(spacing: 8, children: [
            for (final col in subjectColors)
              GestureDetector(
                onTap: () => set(() => color = col),
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: Color(col),
                  child: color == col ? const Icon(Icons.check, color: Colors.white, size: 18) : null,
                ),
              ),
          ]),
          const SizedBox(height: 16),
          Row(children: [
            if (existing != null)
              TextButton(
                onPressed: () async {
                  if (!await confirm(c, '¿Eliminar la materia?', message: 'Sus clases del horario también se eliminarán.')) return;
                  final store = ref.read(storeProvider);
                  for (final s in await store.all(T.scheduleSlot)) {
                    if (s.data['subjectId'] == existing.id) await store.delete(s.id);
                  }
                  await store.delete(existing.id);
                  if (c.mounted) Navigator.pop(c);
                },
                child: const Text('Eliminar'),
              ),
            const Spacer(),
            FilledButton(
              onPressed: () async {
                if (!key.currentState!.validate()) return;
                await ref.read(storeProvider).put(T.subject, {
                  'name': name.text.trim(),
                  'professor': prof.text.trim(),
                  'professorEmail': email.text.trim(),
                  'room': room.text.trim(),
                  'color': color,
                }, id: existing?.id);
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

// ------------------------------------------------------------ Plan de estudio

Future<void> showStudyPlan(BuildContext context, WidgetRef ref) async {
  final tasks = (ref.read(docsProvider(T.task)).value ?? []).map(TaskItem.new).toList();
  final plan = buildLocalPlan(tasks);
  await showFormSheet(context, title: 'Plan de estudio (próximos 14 días)', builder: (c) {
    return _PlanView(plan: plan, tasks: tasks);
  });
}

class _PlanView extends ConsumerStatefulWidget {
  const _PlanView({required this.plan, required this.tasks});
  final List<PlanBlock> plan;
  final List<TaskItem> tasks;
  @override
  ConsumerState<_PlanView> createState() => _PlanViewState();
}

class _PlanViewState extends ConsumerState<_PlanView> {
  String? _aiText;
  String? _aiError;
  bool _loading = false;

  Future<void> _askAi() async {
    final client = ref.read(aiProvider.notifier).client();
    if (client == null) {
      setState(() => _aiError = ref.read(aiProvider).message ?? 'IA no disponible.');
      return;
    }
    setState(() {
      _loading = true;
      _aiError = null;
    });
    try {
      final pending = widget.tasks.where((t) => !t.done).map((t) => {
            'title': t.title,
            'kind': taskKinds[t.kind],
            'due': t.dueAt?.toIso8601String(),
            'priority': priorities[t.priority],
          });
      final r = await client.generate('study_plan', extra: {'tasks': pending.toList()});
      ref.read(aiProvider.notifier).report(null);
      setState(() => _aiText = '${r['text'] ?? r}');
    } on AiUnavailable catch (e) {
      ref.read(aiProvider.notifier).report(e);
      setState(() => _aiError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final byDay = <DateTime, List<PlanBlock>>{};
    for (final b in widget.plan) {
      byDay.putIfAbsent(b.day, () => []).add(b);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Text('Plan generado en el dispositivo a partir de tus fechas y prioridades (sin IA).'),
      const SizedBox(height: 12),
      if (byDay.isEmpty) const Text('Registra pendientes con fecha para generar un plan.'),
      for (final e in byDay.entries) ...[
        Text('${weekdaysLong[e.key.weekday - 1]} ${fmtDate(e.key)}', style: const TextStyle(fontWeight: FontWeight.w700)),
        for (final b in e.value) Text('• ${b.minutes} min — ${b.task.title} (${taskKinds[b.task.kind]})'),
        const SizedBox(height: 8),
      ],
      const Divider(),
      const SizedBox(height: 8),
      OutlinedButton.icon(
        onPressed: _loading ? null : _askAi,
        icon: _loading
            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
            : const Icon(Icons.auto_awesome),
        label: const Text('Pedir estrategia al Mentor IA (opcional)'),
      ),
      if (_aiError != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text('IA no disponible: $_aiError. El plan local sigue siendo válido.')),
      if (_aiText != null) Padding(padding: const EdgeInsets.only(top: 8), child: SelectableText(_aiText!)),
    ]);
  }
}
