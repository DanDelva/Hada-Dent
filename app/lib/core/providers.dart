import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'db/database.dart';
import 'db/entity_store.dart';
import 'settings.dart';

/// Tipos de entidad. Centralizados para que sync, búsqueda y reportes
/// conozcan todos los módulos.
abstract final class T {
  static const subject = 'subject';
  static const scheduleSlot = 'schedule_slot';
  static const task = 'task';
  static const instrument = 'instrument';
  static const loan = 'instrument_loan';
  static const material = 'material';
  static const purchase = 'purchase';
  static const materialList = 'material_list';
  static const procedureSession = 'procedure_session';
  static const checklistRun = 'checklist_run';
  static const odontogram = 'odontogram';
  static const clinicalRecord = 'clinical_record';
  static const recordSession = 'record_session';
  static const flashcard = 'flashcard';
  static const quizAttempt = 'quiz_attempt';
  static const simulationAttempt = 'simulation_attempt';
  static const radiograph = 'radiograph';
  static const sterilization = 'sterilization_log';
  static const incident = 'incident';
  static const focusSession = 'focus_session';
  static const portfolio = 'portfolio_entry';
  static const goal = 'goal';
  static const xp = 'xp_event';
  static const aiMessage = 'ai_message';
  static const document = 'document';
  static const grade = 'grade';
  static const studyNote = 'study_note';
  static const communityCache = 'community_cache';

  /// Organizador visual: tableros e imágenes sueltas (los bytes de la imagen
  /// viven en el dispositivo, como el resto de los archivos).
  static const board = 'board';
  static const boardImage = 'board_image';

  /// Modelos 3D importados (STL/OBJ): nunca se sincronizan.
  static const model3d = 'model_3d';

  /// Datos con información de pacientes: solo se sincronizan si el usuario
  /// lo habilita explícitamente.
  static const clinical = {clinicalRecord, recordSession, odontogram, radiograph};
}

final databaseProvider = Provider<AppDatabase>((ref) {
  throw UnimplementedError('databaseProvider debe sobrescribirse en main()');
});

final deviceIdProvider = Provider<String>((ref) {
  throw UnimplementedError('deviceIdProvider debe sobrescribirse en main()');
});

final storeProvider = Provider<EntityStore>((ref) {
  final store = EntityStore(ref.watch(databaseProvider), deviceId: ref.watch(deviceIdProvider));
  final syncClinical = ref.watch(settingsProvider.select((s) => s.syncClinicalRecords));
  store.localOnlyTypes = {T.model3d, if (!syncClinical) ...T.clinical};
  return store;
});

/// Flujo reactivo de documentos de un tipo (actualiza la UI al instante).
final docsProvider = StreamProvider.family<List<Doc>, String>((ref, type) {
  return ref.watch(storeProvider).watch(type);
});

final docProvider = StreamProvider.family<Doc?, String>((ref, id) {
  return ref.watch(storeProvider).watchOne(id);
});
