/// Protocolos educativos ENDOLIMPRO.
///
/// IMPORTANTE: contenido educativo en estado "borrador — pendiente de
/// revisión docente". Se redactó a partir de los principios generales de los
/// textos de referencia citados; no contiene dosis ni parámetros específicos
/// de casas comerciales. Cada institución debe revisar y aprobar los pasos
/// antes de usarlos en su programa. No sustituye la supervisión clínica.
library;

class ProtocolStep {
  const ProtocolStep(this.title, this.detail, {this.checklist = const [], this.critical = false, this.timerSec});
  final String title;
  final String detail;
  final List<String> checklist;
  final bool critical;
  final int? timerSec;
}

class Protocol {
  const Protocol({
    required this.id,
    required this.title,
    required this.phase,
    required this.objective,
    required this.explanation,
    required this.instruments,
    required this.materials,
    required this.steps,
    required this.commonErrors,
    required this.biosafety,
    required this.references,
    this.reviewStatus = 'Borrador — pendiente de revisión docente',
  });

  final String id;
  final String title;
  final String phase;
  final String objective;
  final String explanation;
  final List<String> instruments;
  final List<String> materials;
  final List<ProtocolStep> steps;
  final List<String> commonErrors;
  final List<String> biosafety;
  final List<String> references;
  final String reviewStatus;
}

const _refCohen = "Hargreaves KM, Berman LH, eds. Cohen's Pathways of the Pulp. 12th ed. St. Louis: Elsevier; 2020.";
const _refTorabi =
    'Torabinejad M, Fouad AF, Shabahang S. Endodontics: Principles and Practice. 6th ed. St. Louis: Elsevier; 2020.';
const _refGlossary = 'American Association of Endodontists. Glossary of Endodontic Terms. 10th ed. Chicago: AAE; 2020.';
const _refConsensus =
    'Glickman GN. AAE Consensus Conference on Diagnostic Terminology: background and perspectives. J Endod. 2009;35(12):1619-1620.';
const _refEse =
    'European Society of Endodontology. Quality guidelines for endodontic treatment: consensus report. Int Endod J. 2006;39(12):921-930.';
const _refCdc =
    'Kohn WG, et al. Guidelines for Infection Control in Dental Health-Care Settings — 2003. MMWR Recomm Rep. 2003;52(RR-17):1-61.';
const _refKrasner = 'Krasner P, Rankow HJ. Anatomy of the pulp-chamber floor. J Endod. 2004;30(1):5-16.';
const _refVertucci =
    'Vertucci FJ. Root canal anatomy of the human permanent teeth. Oral Surg Oral Med Oral Pathol. 1984;58(5):589-599.';

const _baseBiosafety = [
  'Barreras completas: guantes, cubrebocas, protección ocular y bata.',
  'Instrumental estéril y campo operatorio preparado según protocolo institucional.',
  'Higiene de manos antes de colocarse y después de retirarse los guantes.',
  'Desechar punzocortantes en contenedor rígido.',
];

const List<Protocol> endoProtocols = [
  Protocol(
    id: 'diagnostico',
    title: 'Diagnóstico pulpar y periapical (educativo)',
    phase: 'Diagnóstico',
    objective: 'Integrar historia, signos, pruebas y radiografía para formular un diagnóstico pulpar y periapical con terminología AAE.',
    explanation:
        'El diagnóstico endodóntico combina el motivo de consulta, la historia del dolor, la exploración clínica, '
        'las pruebas de sensibilidad pulpar, las pruebas periapicales y la evaluación radiográfica. Se registra un '
        'diagnóstico pulpar y uno periapical por separado.',
    instruments: ['Espejo bucal', 'Explorador', 'Sonda periodontal', 'Pinza de algodón', 'Mango de espejo para percusión'],
    materials: ['Torundas de algodón', 'Refrigerante para prueba al frío', 'Radiografía periapical'],
    steps: [
      ProtocolStep('Anamnesis', 'Registrar motivo de consulta, antecedentes médicos y características del dolor (inicio, duración, '
          'provocado/espontáneo, intensidad, localización).',
          checklist: ['Antecedentes médicos registrados', 'Características del dolor documentadas']),
      ProtocolStep('Exploración clínica', 'Inspeccionar tejidos blandos y duros: caries, restauraciones, fracturas, fístulas, inflamación.',
          checklist: ['Tejidos blandos revisados', 'Pieza y adyacentes inspeccionadas']),
      ProtocolStep('Pruebas de sensibilidad pulpar', 'Realizar prueba al frío comparando con dientes control (contralateral y adyacentes). '
          'Registrar respuesta y duración.',
          checklist: ['Dientes control probados primero', 'Respuesta y persistencia registradas'], critical: true),
      ProtocolStep('Pruebas periapicales', 'Percusión vertical/horizontal y palpación apical, comparando con dientes control.',
          checklist: ['Percusión registrada', 'Palpación registrada']),
      ProtocolStep('Sondaje periodontal', 'Sondear alrededor de la pieza para descartar defectos periodontales o fracturas.'),
      ProtocolStep('Evaluación radiográfica', 'Analizar periapical: cámara, conductos, espacio del ligamento periodontal, lámina dura, '
          'lesiones periapicales y restauraciones previas.', critical: true),
      ProtocolStep('Diagnóstico', 'Formular diagnóstico pulpar (p. ej. pulpa normal, pulpitis reversible, pulpitis irreversible '
          'sintomática/asintomática, necrosis pulpar, previamente tratado, terapia previamente iniciada) y periapical '
          '(tejidos apicales normales, periodontitis apical sintomática/asintomática, absceso apical agudo/crónico, osteítis condensante). '
          'Validar con el docente.',
          checklist: ['Diagnóstico pulpar formulado', 'Diagnóstico periapical formulado', 'Validado por el docente'], critical: true),
    ],
    commonErrors: [
      'No usar dientes control en las pruebas de sensibilidad.',
      'Basar el diagnóstico solo en la radiografía.',
      'Confundir dolor referido con el diente causal.',
    ],
    biosafety: _baseBiosafety,
    references: [_refConsensus, _refGlossary, _refCohen],
  ),
  Protocol(
    id: 'aislamiento',
    title: 'Aislamiento absoluto',
    phase: 'Preparación',
    objective: 'Aislar la pieza con dique de hule para controlar la contaminación, proteger vías aéreas y mejorar la visibilidad.',
    explanation:
        'El aislamiento absoluto es un estándar de cuidado en endodoncia: evita la contaminación salival del sistema de conductos '
        'y previene la aspiración o deglución de instrumentos y soluciones irrigantes.',
    instruments: ['Perforadora de dique', 'Portagrapas', 'Grapa adecuada a la pieza', 'Arco de Young u Ostby', 'Hilo dental'],
    materials: ['Dique de hule (verificar alergia al látex)', 'Sellador/obturador de dique si hay filtración'],
    steps: [
      ProtocolStep('Selección y prueba de grapa', 'Seleccionar la grapa según la pieza y probar su estabilidad con hilo dental atado.',
          checklist: ['Grapa asegurada con hilo dental'], critical: true),
      ProtocolStep('Perforación del dique', 'Perforar en la posición correspondiente a la pieza.'),
      ProtocolStep('Colocación', 'Colocar grapa, dique y arco con la técnica indicada por la cátedra.'),
      ProtocolStep('Verificación del sellado', 'Revisar que no haya filtración; sellar si es necesario.',
          checklist: ['Sin filtración visible'], critical: true),
      ProtocolStep('Desinfección del campo', 'Desinfectar la pieza y el dique según el protocolo institucional.'),
    ],
    commonErrors: ['No asegurar la grapa con hilo dental.', 'Perforaciones mal ubicadas que generan filtración.', 'No verificar alergia al látex.'],
    biosafety: _baseBiosafety,
    references: [_refEse, _refCohen],
  ),
  Protocol(
    id: 'apertura',
    title: 'Apertura cameral y localización de conductos',
    phase: 'Acceso',
    objective: 'Obtener un acceso en línea recta a los conductos, eliminando el techo cameral y conservando la estructura dentaria.',
    explanation:
        'La forma de la apertura depende de la anatomía de la cámara de cada pieza. Las leyes de la anatomía del piso cameral '
        '(Krasner y Rankow) ayudan a localizar los orificios: centralidad, concentricidad, unión cemento-esmalte, simetría, '
        'cambio de color y localización de los orificios en las uniones de las paredes con el piso.',
    instruments: ['Pieza de mano de alta velocidad', 'Fresas de apertura (redonda, de punta inactiva)', 'Explorador endodóntico',
      'Cucharilla endodóntica', 'Limas de pequeño calibre para exploración'],
    materials: ['Irrigante según protocolo institucional', 'Radiografía preoperatoria'],
    steps: [
      ProtocolStep('Estudio radiográfico previo', 'Estimar tamaño y posición de la cámara, número y curvatura de raíces.', critical: true),
      ProtocolStep('Eliminación de caries y restauraciones defectuosas', 'Eliminar tejido cariado antes de acceder a la cámara.'),
      ProtocolStep('Penetración inicial', 'Iniciar el contorno en el sitio indicado para la pieza, orientando la fresa según el eje dental.',
          critical: true),
      ProtocolStep('Eliminación del techo cameral', 'Eliminar completamente el techo y los cuernos pulpares sin desgastar el piso.',
          checklist: ['Techo eliminado por completo', 'Piso cameral intacto']),
      ProtocolStep('Forma de conveniencia', 'Ajustar las paredes para un acceso en línea recta a cada orificio.'),
      ProtocolStep('Localización de orificios', 'Explorar el piso siguiendo las líneas de desarrollo y las leyes de la anatomía cameral.',
          checklist: ['Número de orificios registrado', 'Se buscaron conductos adicionales (p. ej. MV2)'], critical: true),
      ProtocolStep('Irrigación de la cámara', 'Irrigar para eliminar restos y mejorar la visibilidad.'),
    ],
    commonErrors: ['Acceso insuficiente que deja techo remanente.', 'Desgaste excesivo o perforación del piso.',
      'No buscar conductos adicionales.', 'Orientación incorrecta de la fresa.'],
    biosafety: _baseBiosafety,
    references: [_refKrasner, _refVertucci, _refCohen],
  ),
  Protocol(
    id: 'conductometria',
    title: 'Conductometría y longitud de trabajo',
    phase: 'Longitud de trabajo',
    objective: 'Determinar la longitud de trabajo de cada conducto con apoyo electrónico y radiográfico.',
    explanation:
        'La longitud de trabajo es la distancia entre un punto de referencia coronal y el punto donde debe terminar la '
        'preparación y la obturación. Se determina con localizador electrónico de ápice y se confirma radiográficamente '
        'según el protocolo de la cátedra.',
    instruments: ['Limas K de pequeño calibre', 'Localizador electrónico de ápice', 'Regla endodóntica', 'Topes de silicona'],
    materials: ['Radiografía periapical', 'Irrigante'],
    steps: [
      ProtocolStep('Longitud estimada', 'Medir la longitud aparente en la radiografía preoperatoria y elegir un punto de referencia coronal estable.',
          checklist: ['Punto de referencia anotado']),
      ProtocolStep('Permeabilización', 'Introducir lima de pequeño calibre con movimientos suaves, en conducto irrigado.'),
      ProtocolStep('Medición electrónica', 'Usar el localizador de ápice siguiendo las indicaciones del fabricante.', critical: true),
      ProtocolStep('Confirmación radiográfica', 'Tomar radiografía con lima en posición para confirmar la longitud.', critical: true),
      ProtocolStep('Registro', 'Registrar longitud de trabajo y referencia de cada conducto.',
          checklist: ['Longitud de cada conducto registrada', 'Validada por el docente']),
    ],
    commonErrors: ['Punto de referencia inestable.', 'Topes mal ajustados.', 'No registrar la longitud de cada conducto.'],
    biosafety: _baseBiosafety,
    references: [_refCohen, _refTorabi, _refGlossary],
  ),
  Protocol(
    id: 'instrumentacion',
    title: 'Instrumentación biomecánica e irrigación',
    phase: 'Limpieza y conformación',
    objective: 'Limpiar y conformar el sistema de conductos respetando su anatomía original, con irrigación abundante.',
    explanation:
        'La preparación químico-mecánica combina la acción de los instrumentos con la de las soluciones irrigantes. '
        'El hipoclorito de sodio es el irrigante principal por su capacidad de disolver tejido orgánico y su acción '
        'antimicrobiana; los quelantes como el EDTA ayudan a remover el barrillo dentinario. La técnica, la secuencia de '
        'instrumentos y las concentraciones las define la cátedra.',
    instruments: ['Limas manuales y/o sistema rotatorio indicado por la cátedra', 'Jeringa de irrigación con aguja de salida lateral',
      'Regla endodóntica'],
    materials: ['Hipoclorito de sodio (concentración según protocolo)', 'Quelante (EDTA) según protocolo', 'Puntas de papel'],
    steps: [
      ProtocolStep('Preparación del acceso coronal', 'Ampliar el tercio coronal para un acceso en línea recta.'),
      ProtocolStep('Instrumentación secuencial', 'Seguir la secuencia de instrumentos indicada, a la longitud de trabajo, sin forzar.',
          critical: true, checklist: ['Se respetó la longitud de trabajo', 'Instrumentos revisados antes de cada uso']),
      ProtocolStep('Irrigación entre instrumentos', 'Irrigar abundantemente entre cada instrumento sin trabar la aguja ni presionar.',
          critical: true, timerSec: 60),
      ProtocolStep('Recapitulación', 'Recapitular con lima de pequeño calibre para mantener la permeabilidad.'),
      ProtocolStep('Irrigación final', 'Realizar la secuencia de irrigación final establecida por la cátedra.', timerSec: 60),
      ProtocolStep('Secado', 'Secar con puntas de papel a la longitud de trabajo.', checklist: ['Conductos secos']),
    ],
    commonErrors: ['Forzar instrumentos (riesgo de fractura).', 'Transportación del conducto o escalones.',
      'Trabar la aguja de irrigación en el conducto (riesgo de extrusión).', 'Pérdida de longitud de trabajo por falta de recapitulación.'],
    biosafety: [..._baseBiosafety, 'El hipoclorito es cáustico: proteger ojos y piel del paciente y del operador; usar dique.'],
    references: [_refCohen, _refTorabi, _refEse],
  ),
  Protocol(
    id: 'obturacion',
    title: 'Obturación del sistema de conductos',
    phase: 'Obturación',
    objective: 'Sellar tridimensionalmente el sistema de conductos hasta la longitud de trabajo.',
    explanation:
        'La obturación busca un sellado tridimensional con gutapercha y cemento sellador. La técnica (p. ej. condensación '
        'lateral) la determina la cátedra. Se verifica radiográficamente la calidad y longitud de la obturación.',
    instruments: ['Espaciadores', 'Condensadores', 'Instrumento calentado para corte de gutapercha', 'Loseta y espátula'],
    materials: ['Conos de gutapercha maestro y accesorios', 'Cemento sellador', 'Puntas de papel'],
    steps: [
      ProtocolStep('Prueba de cono maestro', 'Seleccionar el cono acorde a la preparación y verificar ajuste a la longitud de trabajo.',
          critical: true, checklist: ['Ajuste apical (tug-back) verificado']),
      ProtocolStep('Radiografía de conometría', 'Confirmar la posición del cono maestro.', critical: true),
      ProtocolStep('Preparación del sellador', 'Mezclar según indicaciones del fabricante.'),
      ProtocolStep('Obturación', 'Colocar el cono con sellador y completar con la técnica indicada.'),
      ProtocolStep('Corte y condensación vertical', 'Cortar la gutapercha a nivel indicado y condensar.'),
      ProtocolStep('Radiografía final', 'Verificar homogeneidad y longitud.', checklist: ['Radiografía final registrada']),
    ],
    commonErrors: ['Sobreobturación o subobturación.', 'Obturación con espacios vacíos.', 'No limpiar el sellador de la cámara.'],
    biosafety: _baseBiosafety,
    references: [_refCohen, _refEse],
  ),
  Protocol(
    id: 'restauracion',
    title: 'Sellado coronal y restauración post-endodóntica',
    phase: 'Restauración',
    objective: 'Prevenir la filtración coronal y proteger la pieza tratada.',
    explanation:
        'La calidad del sellado coronal influye en el pronóstico del tratamiento. Se coloca una obturación provisional o definitiva '
        'según el plan y se remite para la restauración definitiva indicada.',
    instruments: ['Instrumental de operatoria', 'Condensadores', 'Espátula de cementos'],
    materials: ['Material de obturación provisional o definitivo según plan'],
    steps: [
      ProtocolStep('Limpieza de la cámara', 'Eliminar restos de gutapercha y sellador de la cámara.'),
      ProtocolStep('Sellado del piso/orificios', 'Sellar los orificios según el protocolo.'),
      ProtocolStep('Restauración', 'Colocar el material planificado y verificar oclusión.', checklist: ['Oclusión verificada']),
      ProtocolStep('Indicaciones', 'Dar indicaciones al paciente y programar control y restauración definitiva.', critical: true),
    ],
    commonErrors: ['Dejar sellador en la cámara (pigmentación).', 'Postergar la restauración definitiva.'],
    biosafety: _baseBiosafety,
    references: [_refCohen, _refTorabi],
  ),
];

Protocol? protocolById(String id) {
  for (final p in endoProtocols) {
    if (p.id == id) return p;
  }
  return null;
}

const procedureModes = {
  'simulated': 'Simulado',
  'preclinical': 'Preclínico',
  'clinical_supervised': 'Clínico supervisado',
};

const _cdcRef = _refCdc;
const biosafetyReferences = [_cdcRef];
