/// Repetición espaciada (algoritmo SM-2 de SuperMemo, P. Wozniak, 1987).
library;

class SrsState {
  const SrsState({this.ease = 2.5, this.intervalDays = 0, this.reps = 0, this.lapses = 0});
  final double ease;
  final int intervalDays;
  final int reps;
  final int lapses;

  Map<String, dynamic> toJson() => {'ease': ease, 'interval': intervalDays, 'reps': reps, 'lapses': lapses};
  factory SrsState.fromJson(Map<String, dynamic> j) => SrsState(
        ease: (j['ease'] as num?)?.toDouble() ?? 2.5,
        intervalDays: (j['interval'] as num?)?.toInt() ?? 0,
        reps: (j['reps'] as num?)?.toInt() ?? 0,
        lapses: (j['lapses'] as num?)?.toInt() ?? 0,
      );
}

/// Calificación del recuerdo: 0 = no recordé, 3 = difícil, 4 = bien, 5 = fácil.
SrsState review(SrsState s, int quality) {
  final q = quality.clamp(0, 5);
  if (q < 3) {
    return SrsState(ease: _ease(s.ease, q), intervalDays: 1, reps: 0, lapses: s.lapses + 1);
  }
  final reps = s.reps + 1;
  final interval = switch (reps) {
    1 => 1,
    2 => 6,
    _ => (s.intervalDays * s.ease).round(),
  };
  return SrsState(ease: _ease(s.ease, q), intervalDays: interval, reps: reps, lapses: s.lapses);
}

double _ease(double e, int q) {
  final n = e + (0.1 - (5 - q) * (0.08 + (5 - q) * 0.02));
  return n < 1.3 ? 1.3 : double.parse(n.toStringAsFixed(3));
}

DateTime nextDue(DateTime from, SrsState s) {
  final d = DateTime(from.year, from.month, from.day);
  return d.add(Duration(days: s.intervalDays));
}
