import '../../features/study/bank.dart';
import '../db/entity_store.dart';
import '../providers.dart';

/// Carga inicial idempotente de contenido de estudio (no son datos del
/// usuario: son tarjetas de ejemplo marcadas como `source: seed`).
Future<void> seedInitialData(EntityStore store) async {
  if (await store.kvGet('seed_flashcards_v1') != null) return;
  // Ids deterministas: si dos dispositivos siembran, la sincronización no
  // genera duplicados.
  for (var i = 0; i < seedFlashcards.length; i++) {
    final (deck, front, back) = seedFlashcards[i];
    if (await store.get('seed-flashcard-$i') != null) continue;
    await store.put(T.flashcard, id: 'seed-flashcard-$i', {
      'deck': deck,
      'front': front,
      'back': back,
      'source': 'seed',
      'srs': const {'ease': 2.5, 'interval': 0, 'reps': 0, 'lapses': 0},
      'due': DateTime.now().toIso8601String(),
    });
  }
  await store.kvSet('seed_flashcards_v1', DateTime.now().toIso8601String());
}
