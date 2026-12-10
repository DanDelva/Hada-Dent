/// Plantillas de checklist clínico (antes, durante y después de la práctica)
/// y de bioseguridad. Basadas en los principios generales del CDC (2003) y
/// adaptables al protocolo institucional.
library;

class ChecklistTemplate {
  const ChecklistTemplate(this.id, this.title, this.stage, this.sections);
  final String id;
  final String title;
  final String stage; // antes | durante | después | bioseguridad
  final Map<String, List<String>> sections;

  List<String> get allItems => [for (final s in sections.entries) ...s.value.map((i) => '${s.key}::$i')];
}

const checklistTemplates = <ChecklistTemplate>[
  ChecklistTemplate('pre', 'Antes de la práctica', 'antes', {
    'Instrumental': ['Instrumental completo según la práctica', 'Instrumental estéril y en empaque íntegro', 'Indicador químico del paquete virado'],
    'Materiales': ['Materiales completos y vigentes', 'Lista de materiales revisada'],
    'Equipo': ['Unidad dental funcionando', 'Pieza de mano y succión probadas', 'Lámpara funcionando'],
    'Área de trabajo': ['Superficies desinfectadas', 'Barreras de protección colocadas'],
    'Bioseguridad': ['Higiene de manos', 'Equipo de protección personal completo', 'Esquema de vacunación vigente'],
    'Documentación': ['Expediente/consentimiento disponibles', 'Docente supervisor asignado', 'Plan de tratamiento revisado'],
  }),
  ChecklistTemplate('during', 'Durante la práctica', 'durante', {
    'Etapas': ['Se sigue el protocolo paso a paso', 'Pasos críticos verificados con el docente'],
    'Materiales': ['Uso de materiales registrado', 'Materiales manipulados según el fabricante'],
    'Observaciones': ['Observaciones registradas', 'Incidencias comunicadas de inmediato'],
    'Seguridad': ['Aislamiento adecuado', 'Punzocortantes controlados', 'Sin contaminación del campo'],
  }),
  ChecklistTemplate('post', 'Después de la práctica', 'después', {
    'Registro': ['Procedimiento registrado', 'Firma/validación del docente'],
    'Limpieza': ['Instrumental prelavado', 'Superficies limpiadas y desinfectadas', 'Barreras retiradas'],
    'Esterilización': ['Instrumental empaquetado e identificado', 'Esterilización conforme al protocolo institucional'],
    'Residuos': ['Punzocortantes en contenedor rígido', 'Residuos biológicos separados correctamente'],
    'Instrumental': ['Inventario de instrumental revisado', 'Instrumental dañado reportado'],
    'Incidencias': ['Incidencias registradas en bitácora'],
  }),
  ChecklistTemplate('steril', 'Ciclo de esterilización', 'bioseguridad', {
    'Preparación': ['Instrumental limpio y seco', 'Empaques sellados y rotulados (fecha, contenido)'],
    'Carga': ['Carga sin sobrecargar la cámara', 'Indicadores químicos internos colocados'],
    'Ciclo': ['Parámetros del ciclo verificados', 'Indicador químico externo virado', 'Indicador biológico (según frecuencia institucional)'],
    'Almacenamiento': ['Paquetes secos antes de retirar', 'Almacenados en área limpia y cerrada'],
  }),
];

ChecklistTemplate? templateById(String id) {
  for (final t in checklistTemplates) {
    if (t.id == id) return t;
  }
  return null;
}
