import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/db/entity_store.dart';
import '../../core/providers.dart';

/// Gamificación orientada a la constancia y la exactitud, nunca a la rapidez.
Future<void> awardXp(EntityStore store, String source, int points, {String note = ''}) =>
    store.put(T.xp, {'source': source, 'points': points, 'note': note, 'at': DateTime.now().toIso8601String()});

int levelForXp(int xp) {
  // Cada nivel requiere 100 XP más que el anterior: 100, 300, 600, 1000…
  var level = 1, need = 100, acc = 0;
  while (xp >= acc + need) {
    acc += need;
    level++;
    need += 100;
  }
  return level;
}

/// XP acumulada necesaria para alcanzar [level].
int xpForLevel(int level) {
  var acc = 0, need = 100;
  for (var l = 1; l < level; l++) {
    acc += need;
    need += 100;
  }
  return acc;
}

/// Racha de días consecutivos con actividad (hasta hoy o ayer).
int streakDays(Iterable<DateTime> activity, {DateTime? today}) {
  final days = activity.map((d) => DateTime(d.toLocal().year, d.toLocal().month, d.toLocal().day)).toSet();
  final t = today ?? DateTime.now();
  var cursor = DateTime(t.year, t.month, t.day);
  if (!days.contains(cursor)) cursor = cursor.subtract(const Duration(days: 1));
  var n = 0;
  while (days.contains(cursor)) {
    n++;
    cursor = cursor.subtract(const Duration(days: 1));
  }
  return n;
}

class Achievement {
  const Achievement(this.id, this.title, this.description, this.unlocked);
  final String id;
  final String title;
  final String description;
  final bool unlocked;
}

class GamificationSummary {
  GamificationSummary({required this.xp, required this.level, required this.streak, required this.badges});
  final int xp;
  final int level;
  final int streak;
  final List<Achievement> badges;
  int get levelStart => xpForLevel(level);
  int get levelEnd => xpForLevel(level + 1);
  double get progress => (xp - levelStart) / (levelEnd - levelStart);
}

final gamificationProvider = FutureProvider<GamificationSummary>((ref) async {
  final xpDocs = ref.watch(docsProvider(T.xp)).value ?? const <Doc>[];
  final sessions = ref.watch(docsProvider(T.procedureSession)).value ?? const <Doc>[];
  final sims = ref.watch(docsProvider(T.simulationAttempt)).value ?? const <Doc>[];
  final checklists = ref.watch(docsProvider(T.checklistRun)).value ?? const <Doc>[];
  final focus = ref.watch(docsProvider(T.focusSession)).value ?? const <Doc>[];
  final quizzes = ref.watch(docsProvider(T.quizAttempt)).value ?? const <Doc>[];
  final xp = xpDocs.fold<int>(0, (a, d) => a + ((d.data['points'] as num?)?.toInt() ?? 0));
  final streak = streakDays(xpDocs.map((d) => d.createdAt));
  final finishedSessions = sessions.where((s) => s.data['finishedAt'] != null).length;
  final perfectSim = sims.any((s) => s.data['score'] == s.data['maxScore'] && (s.data['maxScore'] as num? ?? 0) > 0);
  final completedChecklists = checklists.where((c) => c.data['completedAt'] != null).length;
  final focusMin = focus.fold<int>(0, (a, d) => a + ((d.data['durationSec'] as num?)?.toInt() ?? 0)) ~/ 60;
  return GamificationSummary(
    xp: xp,
    level: levelForXp(xp),
    streak: streak,
    badges: [
      Achievement('first_protocol', 'Primer protocolo', 'Completa un procedimiento guiado de ENDOLIMPRO.', finishedSessions >= 1),
      Achievement('five_protocols', 'Constancia endodóntica', 'Completa 5 procedimientos guiados.', finishedSessions >= 5),
      Achievement('precise', 'Precisión', 'Obtén puntuación perfecta en una simulación.', perfectSim),
      Achievement('biosafe', 'Bioseguridad primero', 'Completa 10 checklists clínicos.', completedChecklists >= 10),
      Achievement('focus', 'Enfoque profundo', 'Acumula 300 minutos de estudio enfocado.', focusMin >= 300),
      Achievement('quiz', 'Evaluado', 'Completa 5 cuestionarios.', quizzes.length >= 5),
      Achievement('streak7', 'Semana constante', 'Mantén una racha de 7 días.', streak >= 7),
    ],
  );
});
