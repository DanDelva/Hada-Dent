/// Banco de preguntas y tarjetas precargado (funciona sin IA ni conexión).
/// Contenido educativo básico, con su fuente bibliográfica.
library;

class Question {
  const Question(this.id, this.topic, this.prompt, this.options, this.answer, this.explanation, {this.source = ''});
  final String id;
  final String topic;
  final String prompt;
  final List<String> options;
  final int answer;
  final String explanation;
  final String source;
}

const _wheeler = "Wheeler's Dental Anatomy, 11.ª ed.";
const _cohen = "Cohen's Pathways of the Pulp, 12.ª ed.";
const _aae = 'AAE Glossary of Endodontic Terms, 10.ª ed.';
const _cdc = 'CDC, Guidelines for Infection Control in Dental Health-Care Settings, 2003';
const _iso = 'ISO 3950 (FDI)';
const _whitePharoah = 'Mallya SM, Lam EWN. White and Pharoah\'s Oral Radiology, 8.ª ed.';
const _sturdevant = "Sturdevant's Art and Science of Operative Dentistry, 7.ª ed.";

const questionBank = <Question>[
  // ---------------------------------------------------------------- FDI
  Question('fdi1', 'Nomenclatura FDI', '¿Qué número FDI corresponde al primer molar inferior izquierdo permanente?',
      ['46', '36', '26', '16'], 1, 'Cuadrante 3 = inferior izquierdo; posición 6 = primer molar.', source: _iso),
  Question('fdi2', 'Nomenclatura FDI', 'En el sistema FDI, el cuadrante 5 corresponde a:',
      ['Temporal superior derecho', 'Temporal superior izquierdo', 'Permanente inferior derecho', 'Temporal inferior derecho'], 0,
      'Los cuadrantes 5 a 8 son de la dentición temporal, en el mismo orden que 1 a 4.', source: _iso),
  Question('fdi3', 'Nomenclatura FDI', '¿Cuántos dientes tiene la dentición temporal completa?', ['24', '28', '20', '32'], 2,
      'Diez por arcada: incisivos central y lateral, canino, primer y segundo molar en cada lado.', source: _wheeler),
  Question('fdi4', 'Nomenclatura FDI', 'La pieza 63 es:',
      ['Canino temporal superior izquierdo', 'Canino permanente superior izquierdo', 'Primer molar temporal superior izquierdo', 'Canino temporal inferior izquierdo'], 0,
      'Cuadrante 6 = temporal superior izquierdo; posición 3 = canino.', source: _iso),
  Question('fdi5', 'Nomenclatura FDI', 'La pieza 47 corresponde a:',
      ['Segundo molar inferior derecho', 'Segundo molar inferior izquierdo', 'Segundo premolar inferior derecho', 'Segundo molar superior derecho'], 0,
      'Cuadrante 4 = inferior derecho; posición 7 = segundo molar.', source: _iso),
  // ------------------------------------------------------------- Anatomía
  Question('an1', 'Anatomía dental', '¿Qué diente permanente tiene, en promedio, la raíz más larga?',
      ['Incisivo central superior', 'Canino superior', 'Primer molar inferior', 'Primer premolar superior'], 1,
      'El canino superior presenta la raíz más larga de la dentición permanente.', source: _wheeler),
  Question('an2', 'Anatomía dental', 'En el primer molar superior, el conducto adicional más frecuente es:',
      ['Distolingual', 'Mesiovestibular 2 (MV2)', 'Palatino 2', 'Mesial medio'], 1,
      'La raíz mesiovestibular alberga con frecuencia un segundo conducto (MV2).', source: _cohen),
  Question('an3', 'Anatomía dental', 'El primer premolar superior presenta con mayor frecuencia:',
      ['1 raíz', '2 raíces', '3 raíces', 'Raíz en C'], 1, 'Suele tener dos raíces, vestibular y palatina.', source: _wheeler),
  Question('an4', 'Anatomía dental', 'En incisivos inferiores es importante buscar:',
      ['Un conducto palatino', 'Un segundo conducto lingual', 'Una raíz distal', 'Un conducto MV2'], 1,
      'Su raíz aplanada mesiodistalmente puede alojar dos conductos (vestibular y lingual).', source: 'Vertucci FJ, 1984'),
  Question('an5', 'Anatomía dental', 'La configuración de conducto en "C" se asocia con mayor frecuencia a:',
      ['Incisivo lateral superior', 'Segundo molar inferior', 'Canino inferior', 'Primer premolar superior'], 1,
      'Es más frecuente en segundos molares inferiores.', source: _cohen),
  Question('an6', 'Anatomía dental', 'El término "radix entomolaris" se refiere a:',
      ['Raíz adicional distolingual en molares inferiores', 'Conducto lateral', 'Raíz palatina bifurcada', 'Fusión de raíces'], 0,
      'Es una raíz supernumeraria localizada en distolingual de molares inferiores.', source: _cohen),
  // ------------------------------------------------------------ Endodoncia
  Question('en1', 'Endodoncia', '¿Qué irrigante se usa principalmente por su capacidad de disolver tejido orgánico?',
      ['Suero fisiológico', 'Hipoclorito de sodio', 'EDTA', 'Clorhexidina'], 1,
      'El hipoclorito de sodio disuelve tejido orgánico y es antimicrobiano.', source: _cohen),
  Question('en2', 'Endodoncia', 'La función principal del EDTA en la irrigación es:',
      ['Disolver tejido orgánico', 'Quelar y ayudar a remover el barrillo dentinario', 'Anestesiar', 'Obturar'], 1,
      'Es un quelante que actúa sobre el componente inorgánico del barrillo dentinario.', source: _cohen),
  Question('en3', 'Endodoncia', 'La prueba térmica al frío evalúa:',
      ['La vascularización pulpar', 'La respuesta neural (sensibilidad) pulpar', 'El estado periodontal', 'La longitud radicular'], 1,
      'Las pruebas térmicas y eléctricas evalúan la respuesta nerviosa, no el flujo sanguíneo; por eso se llaman pruebas de sensibilidad.',
      source: _aae),
  Question('en4', 'Endodoncia', 'Las "leyes de la anatomía del piso cameral" fueron descritas por:',
      ['Vertucci', 'Krasner y Rankow', 'Schilder', 'Black'], 1, 'Krasner y Rankow, J Endod 2004.',
      source: 'Krasner P, Rankow HJ, 2004'),
  Question('en5', 'Endodoncia', 'El absceso apical crónico se caracteriza por:',
      ['Inicio rápido y dolor intenso', 'Inicio gradual, poco malestar y drenaje intermitente por un tracto sinusal',
        'Respuesta exagerada al frío', 'Ausencia de lesión'], 1,
      'Definición de la terminología diagnóstica de la AAE.', source: _aae),
  Question('en6', 'Endodoncia', 'La periodontitis apical sintomática se caracteriza principalmente por:',
      ['Dolor a la percusión o masticación', 'Fístula sin dolor', 'Pulpa normal', 'Movilidad grado III'], 0,
      'Inflamación del periodonto apical con síntomas clínicos como dolor a la mordida o percusión.', source: _aae),
  Question('en7', 'Endodoncia', 'El aislamiento absoluto en endodoncia se realiza con:',
      ['Rollos de algodón', 'Dique de hule', 'Eyector solamente', 'Gasas'], 1,
      'El dique de hule es el estándar para evitar contaminación y aspiración de instrumentos.', source: 'ESE Quality Guidelines, 2006'),
  // ---------------------------------------------------------- Bioseguridad
  Question('bs1', 'Bioseguridad', 'La esterilización por vapor a presión se realiza en:',
      ['Horno de calor seco', 'Autoclave', 'Ultrasonido', 'Lavadora termodesinfectadora'], 1,
      'El autoclave usa vapor saturado a presión.', source: _cdc),
  Question('bs2', 'Bioseguridad', 'Según Spaulding, un instrumento que penetra tejido blando o hueso es:',
      ['No crítico', 'Semicrítico', 'Crítico', 'Ambiental'], 2, 'Los instrumentos críticos deben esterilizarse.', source: _cdc),
  Question('bs3', 'Bioseguridad', '¿Qué verifica un indicador biológico?',
      ['Que el paquete cambió de color', 'Que el ciclo eliminó esporas microbianas resistentes', 'La temperatura de la sala', 'La humedad del instrumental'], 1,
      'Usa esporas altamente resistentes para comprobar la eficacia del proceso; el CDC recomienda monitoreo al menos semanal.',
      source: _cdc),
  Question('bs4', 'Bioseguridad', 'Los punzocortantes contaminados se desechan en:',
      ['Bolsa roja', 'Contenedor rígido resistente a perforaciones', 'Basura común', 'Bolsa amarilla'], 1,
      'Deben ir en un contenedor rígido, cerca del área de uso.', source: _cdc),
  Question('bs5', 'Bioseguridad', 'La higiene de manos debe realizarse:',
      ['Solo al terminar la jornada', 'Antes de colocarse y después de retirarse los guantes', 'Solo si las manos se ven sucias', 'Solo antes de comer'], 1,
      'Los guantes no sustituyen la higiene de manos.', source: _cdc),
  // ----------------------------------------------------------- Operatoria
  Question('op1', 'Operatoria', 'Según Black, una lesión en superficies proximales de premolares y molares es:',
      ['Clase I', 'Clase II', 'Clase III', 'Clase V'], 1, 'Clase II: proximales de dientes posteriores.', source: _sturdevant),
  Question('op2', 'Operatoria', 'Una lesión en el tercio gingival de vestibular o lingual de cualquier diente es:',
      ['Clase IV', 'Clase V', 'Clase VI', 'Clase I'], 1, 'Clase V: tercio gingival.', source: _sturdevant),
  Question('op3', 'Operatoria', 'Una lesión proximal de incisivo que afecta el ángulo incisal es:',
      ['Clase III', 'Clase IV', 'Clase II', 'Clase VI'], 1, 'La clase III no afecta el ángulo incisal; la clase IV sí.', source: _sturdevant),
  Question('op4', 'Operatoria', 'La clase I de Black incluye:',
      ['Fosas y fisuras', 'Bordes incisales', 'Tercio gingival', 'Superficies proximales de anteriores'], 0,
      'Fosas y fisuras de oclusal, y fosas de vestibular/palatino.', source: _sturdevant),
  // ------------------------------------------------------------ Radiología
  Question('rx1', 'Radiología', 'La lámina dura se observa radiográficamente como:',
      ['Una línea radiolúcida alrededor de la raíz', 'Una línea radiopaca que rodea el alveolo', 'Una zona difusa en el ápice', 'La cámara pulpar'], 1,
      'Es la cortical del alveolo, radiopaca.', source: _whitePharoah),
  Question('rx2', 'Radiología', 'El espacio del ligamento periodontal se ve como:',
      ['Línea radiolúcida entre raíz y lámina dura', 'Línea radiopaca', 'Imagen en vidrio esmerilado', 'No es visible'], 0,
      'Es una banda radiolúcida delgada.', source: _whitePharoah),
  Question('rx3', 'Radiología', 'La estructura dentaria más radiopaca es:', ['Dentina', 'Cemento', 'Esmalte', 'Pulpa'], 2,
      'El esmalte es el tejido más mineralizado.', source: _whitePharoah),
  // ---------------------------------------------------------- Instrumental
  Question('in1', 'Instrumental', 'El instrumento para medir la profundidad del surco/bolsa es:',
      ['Explorador', 'Sonda periodontal', 'Cucharilla', 'Excavador'], 1, 'La sonda periodontal tiene marcas milimetradas.', source: 'Carranza\'s Clinical Periodontology'),
  Question('in2', 'Instrumental', 'El explorador endodóntico (p. ej. DG-16) se utiliza para:',
      ['Condensar gutapercha', 'Localizar orificios de conductos', 'Medir la longitud de trabajo', 'Colocar la grapa'], 1,
      'Su punta fina y recta permite explorar el piso cameral.', source: _cohen),
  Question('in3', 'Instrumental', 'Para colocar y retirar la grapa del dique se usa:',
      ['Perforadora', 'Portagrapas', 'Pinza de algodón', 'Arco de Young'], 1, 'El portagrapas abre la grapa para posicionarla.', source: _cohen),
];

List<String> get questionTopics {
  final s = <String>{};
  for (final q in questionBank) {
    s.add(q.topic);
  }
  return s.toList();
}

/// Tarjetas iniciales (se copian a la base local la primera vez).
const seedFlashcards = <(String deck, String front, String back)>[
  ('Nomenclatura FDI', 'Cuadrantes permanentes FDI', '1 sup. derecho · 2 sup. izquierdo · 3 inf. izquierdo · 4 inf. derecho'),
  ('Nomenclatura FDI', 'Cuadrantes temporales FDI', '5 sup. derecho · 6 sup. izquierdo · 7 inf. izquierdo · 8 inf. derecho'),
  ('Nomenclatura FDI', 'Pieza 16', 'Primer molar superior derecho permanente'),
  ('Nomenclatura FDI', 'Pieza 75', 'Segundo molar temporal inferior izquierdo'),
  ('Anatomía dental', 'Conducto adicional frecuente del primer molar superior', 'MV2, en la raíz mesiovestibular'),
  ('Anatomía dental', 'Diente permanente con la raíz más larga', 'Canino superior'),
  ('Anatomía dental', 'Radix entomolaris', 'Raíz supernumeraria distolingual en molares inferiores'),
  ('Anatomía dental', 'Raíces del primer molar inferior', 'Dos: mesial y distal'),
  ('Endodoncia', 'Irrigante que disuelve tejido orgánico', 'Hipoclorito de sodio'),
  ('Endodoncia', 'Función del EDTA', 'Quelante: ayuda a remover el barrillo dentinario (componente inorgánico)'),
  ('Endodoncia', '¿Qué evalúan las pruebas térmicas?', 'La respuesta neural (sensibilidad) pulpar, no la vascularidad'),
  ('Endodoncia', 'Diagnósticos pulpares (AAE)',
      'Pulpa normal · Pulpitis reversible · Pulpitis irreversible sintomática · Pulpitis irreversible asintomática · Necrosis pulpar · Previamente tratado · Terapia previamente iniciada'),
  ('Endodoncia', 'Diagnósticos periapicales (AAE)',
      'Tejidos apicales normales · Periodontitis apical sintomática · Periodontitis apical asintomática · Absceso apical crónico · Absceso apical agudo · Osteítis condensante'),
  ('Bioseguridad', 'Clasificación de Spaulding',
      'Crítico (penetra tejido: esterilizar) · Semicrítico (contacta mucosa) · No crítico (piel intacta)'),
  ('Bioseguridad', 'Indicador biológico', 'Verifica con esporas resistentes que el ciclo de esterilización fue eficaz'),
  ('Operatoria', 'Clasificación de Black (I–V) y clase VI de Simon',
      'I fosas y fisuras · II proximales posteriores · III proximales anteriores · IV proximales anteriores con ángulo incisal · V tercio gingival · VI bordes incisales/cúspides'),
  ('Radiología', 'Lámina dura', 'Línea radiopaca de la cortical alveolar alrededor de la raíz'),
];
