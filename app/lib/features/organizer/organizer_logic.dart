import '../../core/db/entity_store.dart';
import '../../core/widgets/common.dart';

const taskKinds = {
  'task': 'Tarea',
  'exam': 'Examen',
  'project': 'Proyecto',
  'delivery': 'Entrega',
  'practice': 'Práctica',
};

const priorities = {1: 'Alta', 2: 'Media', 3: 'Baja'};

class TaskItem {
  TaskItem(this.doc);
  final Doc doc;
  String get id => doc.id;
  String get title => '${doc.data['title'] ?? ''}';
  String get kind => '${doc.data['kind'] ?? 'task'}';
  String? get subjectId => doc.data['subjectId'] as String?;
  DateTime? get dueAt => parseDate(doc.data['dueAt']);
  int get priority => toInt(doc.data['priority'] ?? 2);
  String get status => '${doc.data['status'] ?? 'pending'}';
  bool get done => status == 'done';
  String get notes => '${doc.data['notes'] ?? ''}';
  List<Map<String, dynamic>> get subtasks =>
      ((doc.data['subtasks'] as List?) ?? const []).map((e) => (e as Map).cast<String, dynamic>()).toList();

  bool overdue(DateTime now) => !done && dueAt != null && dueAt!.isBefore(now);
}

class SubjectItem {
  SubjectItem(this.doc);
  final Doc doc;
  String get id => doc.id;
  String get name => '${doc.data['name'] ?? ''}';
  String get professor => '${doc.data['professor'] ?? ''}';
  String get room => '${doc.data['room'] ?? ''}';
  int get color => toInt(doc.data['color'] ?? 0xFF2563EB);
}

class SlotItem {
  SlotItem(this.doc);
  final Doc doc;
  String get subjectId => '${doc.data['subjectId']}';
  int get weekday => toInt(doc.data['weekday'] ?? 1);
  String get start => '${doc.data['start'] ?? '08:00'}';
  String get end => '${doc.data['end'] ?? '09:00'}';
  String get room => '${doc.data['room'] ?? ''}';
  int get startMinutes => minutesOf(start);
  static int minutesOf(String hhmm) {
    final p = hhmm.split(':');
    return toInt(p[0]) * 60 + (p.length > 1 ? toInt(p[1]) : 0);
  }
}

/// Ordena por urgencia: vencidas primero, luego por fecha y prioridad.
List<TaskItem> sortByUrgency(List<TaskItem> tasks) {
  final l = [...tasks];
  l.sort((a, b) {
    if (a.done != b.done) return a.done ? 1 : -1;
    final ad = a.dueAt, bd = b.dueAt;
    if (ad != null && bd != null && ad != bd) return ad.compareTo(bd);
    if (ad == null && bd != null) return 1;
    if (ad != null && bd == null) return -1;
    return a.priority.compareTo(b.priority);
  });
  return l;
}

/// Detección local de sobrecarga académica (sin IA): semanas con 3 o más
/// exámenes/entregas/proyectos, o días con 2 o más exámenes.
List<String> detectOverload(List<TaskItem> tasks, {DateTime? now}) {
  final n = now ?? DateTime.now();
  final upcoming = tasks.where((t) => !t.done && t.dueAt != null && t.dueAt!.isAfter(n.subtract(const Duration(days: 1)))).toList();
  final warnings = <String>[];
  final byWeek = <DateTime, List<TaskItem>>{};
  final examsByDay = <DateTime, int>{};
  for (final t in upcoming) {
    final d = t.dueAt!.toLocal();
    final day = DateTime(d.year, d.month, d.day);
    final monday = day.subtract(Duration(days: day.weekday - 1));
    if (t.kind != 'task') byWeek.putIfAbsent(monday, () => []).add(t);
    if (t.kind == 'exam') examsByDay[day] = (examsByDay[day] ?? 0) + 1;
  }
  final weeks = byWeek.keys.toList()..sort();
  for (final w in weeks) {
    if (byWeek[w]!.length >= 3) {
      warnings.add('Semana del ${fmtDate(w)}: ${byWeek[w]!.length} evaluaciones/entregas. Adelanta trabajo desde ahora.');
    }
  }
  final days = examsByDay.keys.toList()..sort();
  for (final d in days) {
    if (examsByDay[d]! >= 2) warnings.add('${fmtDate(d)}: ${examsByDay[d]} exámenes el mismo día.');
  }
  return warnings;
}

class PlanBlock {
  PlanBlock(this.day, this.task, this.minutes);
  final DateTime day;
  final TaskItem task;
  final int minutes;
}

/// Planificador local (sin IA): reparte bloques de estudio de las tareas
/// pendientes en los días previos a su vencimiento, respetando un máximo
/// diario de minutos. Prioridad alta y exámenes reciben más tiempo.
List<PlanBlock> buildLocalPlan(List<TaskItem> tasks, {DateTime? from, int dailyMinutes = 180, int days = 14}) {
  final start = from ?? DateTime.now();
  final today = DateTime(start.year, start.month, start.day);
  final load = <DateTime, int>{};
  final out = <PlanBlock>[];
  final pending = sortByUrgency(tasks.where((t) => !t.done && t.dueAt != null).toList());
  for (final t in pending) {
    final due = DateTime(t.dueAt!.toLocal().year, t.dueAt!.toLocal().month, t.dueAt!.toLocal().day);
    if (due.isBefore(today)) continue;
    var need = switch (t.kind) { 'exam' => 360, 'project' => 300, 'delivery' => 180, 'practice' => 90, _ => 60 };
    if (t.priority == 1) need = (need * 1.5).round();
    if (t.priority == 3) need = (need * 0.6).round();
    // Recorre desde el día anterior al vencimiento hacia hoy.
    var cursor = due.subtract(const Duration(days: 1));
    if (cursor.isBefore(today)) cursor = today;
    while (need > 0 && !cursor.isBefore(today) && cursor.difference(today).inDays < days) {
      final used = load[cursor] ?? 0;
      final free = dailyMinutes - used;
      if (free >= 30) {
        final m = need < 90 ? need : (free < 90 ? free : 90);
        final take = m > free ? free : m;
        out.add(PlanBlock(cursor, t, take));
        load[cursor] = used + take;
        need -= take;
      }
      cursor = cursor.subtract(const Duration(days: 1));
    }
  }
  out.sort((a, b) => a.day.compareTo(b.day));
  return out;
}
