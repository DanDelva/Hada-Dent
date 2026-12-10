/// Escenarios de simulación preclínica programados (sin IA).
library;

enum SimLevel { beginner, intermediate, advanced, exam }

String levelLabel(SimLevel l) => switch (l) {
      SimLevel.beginner => 'Principiante',
      SimLevel.intermediate => 'Intermedio',
      SimLevel.advanced => 'Avanzado',
      SimLevel.exam => 'Evaluación académica',
    };

sealed class SimItem {
  const SimItem(this.prompt, this.feedback, {this.topic = ''});
  final String prompt;
  final String feedback;
  final String topic;
}

class McqItem extends SimItem {
  const McqItem(super.prompt, this.options, this.answer, super.feedback, {super.topic});
  final List<String> options;
  final int answer;
}

class OrderItem extends SimItem {
  const OrderItem(super.prompt, this.steps, super.feedback, {super.topic});

  /// Pasos en el orden correcto; la UI los presenta desordenados.
  final List<String> steps;
}

class Orifice {
  const Orifice(this.label, this.x, this.y);
  final String label;
  final double x; // 0..1 (mesial → distal)
  final double y; // 0..1 (vestibular → palatino/lingual)
}

class CanalMapItem extends SimItem {
  const CanalMapItem(super.prompt, this.fdi, this.orifices, super.feedback, {super.topic, this.outline = ChamberShape.triangle});
  final int fdi;
  final List<Orifice> orifices;
  final ChamberShape outline;
}

enum ChamberShape { triangle, trapezoid, oval, round }

class Scenario {
  const Scenario({
    required this.id,
    required this.title,
    required this.category,
    required this.description,
    required this.objectives,
    required this.items,
    this.timeLimitSec = 600,
  });
  final String id;
  final String title;
  final String category;
  final String description;
  final List<String> objectives;
  final List<SimItem> Function(SimLevel level) items;
  final int timeLimitSec;
}

/// Radio de acierto (normalizado) por nivel en el mapa de conductos.
double canalHitRadius(SimLevel l) => switch (l) {
      SimLevel.beginner => 0.14,
      SimLevel.intermediate => 0.11,
      SimLevel.advanced || SimLevel.exam => 0.08,
    };

/// Tiempo límite por nivel (la evaluación es más estricta, pero la puntuación
/// nunca premia la rapidez por encima de la exactitud).
int timeLimitFor(Scenario s, SimLevel l) => switch (l) {
      SimLevel.beginner => 0, // sin límite
      SimLevel.intermediate => s.timeLimitSec * 2,
      SimLevel.advanced => (s.timeLimitSec * 1.5).round(),
      SimLevel.exam => s.timeLimitSec,
    };

List<SimItem> _canals(SimLevel l) => [
      const CanalMapItem('Localiza los orificios de un incisivo central superior (11).', 11, [Orifice('Conducto', 0.5, 0.5)],
          'Los incisivos centrales superiores suelen tener un solo conducto, centrado en la cámara.',
          topic: 'Localización de conductos', outline: ChamberShape.round),
      const CanalMapItem('Localiza los orificios del primer premolar superior (14) con dos conductos.', 14,
          [Orifice('V', 0.5, 0.28), Orifice('P', 0.5, 0.72)],
          'Con frecuencia presenta un conducto vestibular y uno palatino, en el eje vestíbulo-palatino.',
          topic: 'Localización de conductos', outline: ChamberShape.oval),
      const CanalMapItem('Localiza los orificios del primer molar inferior (36).', 36,
          [Orifice('MV', 0.27, 0.3), Orifice('ML', 0.27, 0.7), Orifice('D', 0.73, 0.5)],
          'Configuración frecuente: dos conductos mesiales (MV y ML) y uno distal. Puede haber dos distales.',
          topic: 'Localización de conductos', outline: ChamberShape.trapezoid),
      CanalMapItem(
          l == SimLevel.beginner || l == SimLevel.intermediate
              ? 'Localiza los tres orificios principales del primer molar superior (16).'
              : 'Localiza TODOS los orificios del primer molar superior (16), incluido el conducto adicional.',
          16,
          [
            const Orifice('MV', 0.25, 0.28),
            const Orifice('DV', 0.68, 0.3),
            const Orifice('P', 0.5, 0.8),
            if (l == SimLevel.advanced || l == SimLevel.exam) const Orifice('MV2', 0.33, 0.46),
          ],
          'MV, DV y P forman un triángulo. El MV2 suele hallarse en la línea entre MV y P, en sentido palatino al MV.',
          topic: 'Localización de conductos',
          outline: ChamberShape.triangle),
    ];

final scenarios = <Scenario>[
  Scenario(
    id: 'canales',
    title: 'Localización de conductos',
    category: 'Endodoncia',
    description: 'Toca el piso cameral esquemático para marcar dónde esperas encontrar cada orificio.',
    objectives: ['Reconocer la ubicación típica de orificios', 'Buscar conductos adicionales'],
    items: _canals,
    timeLimitSec: 240,
  ),
  Scenario(
    id: 'apertura',
    title: 'Secuencia de apertura cameral',
    category: 'Endodoncia',
    description: 'Ordena los pasos del acceso endodóntico.',
    objectives: ['Aplicar la secuencia correcta del acceso', 'Identificar pasos críticos'],
    items: (l) => [
      const OrderItem('Ordena la secuencia de acceso cameral.', [
        'Estudio radiográfico preoperatorio',
        'Eliminación de caries y restauraciones defectuosas',
        'Penetración inicial orientada al eje del diente',
        'Eliminación completa del techo cameral',
        'Forma de conveniencia (acceso en línea recta)',
        'Localización de orificios',
      ], 'Primero se planifica con la radiografía y se elimina la caries; el techo se elimina por completo antes de buscar los orificios.',
          topic: 'Apertura cameral'),
      const McqItem('¿Cuál es la forma de apertura típica del primer molar superior?', [
        'Ovoide por palatino',
        'Triangular/trapezoidal con base hacia vestibular en la mitad mesial',
        'Rectangular en distal',
        'Circular central',
      ], 1, 'Sigue la disposición de los orificios MV, DV y P.', topic: 'Apertura cameral'),
      if (l != SimLevel.beginner)
        const McqItem('Al eliminar el techo cameral, ¿qué error debe evitarse?', [
          'Eliminar los cuernos pulpares',
          'Desgastar el piso cameral',
          'Irrigar la cámara',
          'Usar fresa de punta inactiva',
        ], 1, 'Desgastar el piso borra las líneas de desarrollo que guían hacia los orificios y puede causar perforación.',
            topic: 'Apertura cameral'),
    ],
    timeLimitSec: 180,
  ),
  Scenario(
    id: 'diagnostico',
    title: 'Casos de diagnóstico endodóntico',
    category: 'Diagnóstico',
    description: 'Casos educativos ficticios con terminología diagnóstica de la AAE.',
    objectives: ['Integrar signos y pruebas', 'Usar la terminología AAE'],
    items: (l) => [
      const McqItem(
          'Caso A: dolor espontáneo; al frío, dolor intenso que persiste más de 30 segundos tras retirar el estímulo. '
          'Percusión normal; sin hallazgos periapicales. Diagnóstico pulpar:',
          ['Pulpa normal', 'Pulpitis reversible', 'Pulpitis irreversible sintomática', 'Necrosis pulpar'], 2,
          'El dolor que persiste tras retirar el estímulo y el dolor espontáneo orientan a pulpitis irreversible sintomática.',
          topic: 'Diagnóstico pulpar'),
      const McqItem(
          'Caso B: caries reciente; al frío, dolor agudo que desaparece en pocos segundos al retirar el estímulo. Sin dolor espontáneo. Diagnóstico pulpar:',
          ['Pulpitis reversible', 'Pulpitis irreversible asintomática', 'Necrosis pulpar', 'Previamente tratado'], 0,
          'La respuesta que cede rápidamente al retirar el estímulo es compatible con pulpitis reversible.',
          topic: 'Diagnóstico pulpar'),
      const McqItem(
          'Caso C: sin respuesta a pruebas de sensibilidad; asintomático; tracto sinusal con drenaje intermitente y radiolucidez apical. Diagnóstico periapical:',
          ['Periodontitis apical sintomática', 'Absceso apical crónico', 'Absceso apical agudo', 'Tejidos apicales normales'], 1,
          'Inicio gradual, poco malestar y drenaje intermitente por tracto sinusal definen el absceso apical crónico.',
          topic: 'Diagnóstico periapical'),
      const McqItem(
          'Caso D: sin respuesta al frío; dolor intenso a la percusión y al morder; sin inflamación. Diagnóstico periapical:',
          ['Periodontitis apical sintomática', 'Osteítis condensante', 'Absceso apical crónico', 'Tejidos apicales normales'], 0,
          'El dolor a la percusión/masticación sin inflamación difusa es compatible con periodontitis apical sintomática.',
          topic: 'Diagnóstico periapical'),
      if (l == SimLevel.advanced || l == SimLevel.exam)
        const McqItem(
            'Caso E: sin respuesta a pruebas; inicio rápido de dolor e inflamación; sensibilidad a la percusión y palpación. Diagnóstico periapical:',
            ['Absceso apical agudo', 'Absceso apical crónico', 'Periodontitis apical asintomática', 'Pulpitis reversible'], 0,
            'El inicio rápido con dolor e inflamación caracteriza el absceso apical agudo.',
            topic: 'Diagnóstico periapical'),
    ],
    timeLimitSec: 300,
  ),
  Scenario(
    id: 'instrumental',
    title: 'Identificación de instrumental',
    category: 'Instrumental',
    description: 'Identifica el instrumento a partir de su descripción y uso.',
    objectives: ['Reconocer instrumental básico', 'Relacionar instrumento con su función'],
    items: (l) => const [
      McqItem('Instrumento con marcas milimetradas para medir la profundidad del surco:', ['Explorador', 'Sonda periodontal', 'Cucharilla', 'Espaciador'], 1,
          'La sonda periodontal mide profundidad de sondaje.', topic: 'Instrumental'),
      McqItem('Instrumento de punta fina y recta para explorar el piso cameral:', ['Explorador endodóntico', 'Condensador', 'Portagrapas', 'Bruñidor'], 0,
          'El explorador endodóntico (p. ej. DG-16) localiza orificios.', topic: 'Instrumental'),
      McqItem('Instrumento para abrir y posicionar la grapa del dique:', ['Perforadora', 'Portagrapas', 'Arco de Young', 'Pinza de curación'], 1,
          'El portagrapas abre la grapa.', topic: 'Instrumental'),
      McqItem('Instrumento cónico y puntiagudo para crear espacio lateral en la obturación:', ['Espaciador', 'Condensador', 'Lima H', 'Tiranervios'], 0,
          'El espaciador abre espacio para los conos accesorios.', topic: 'Instrumental'),
      McqItem('Instrumento de punta plana para compactar verticalmente la gutapercha:', ['Espaciador', 'Condensador (plugger)', 'Explorador', 'Excavador'], 1,
          'El condensador compacta en sentido vertical.', topic: 'Instrumental'),
    ],
    timeLimitSec: 150,
  ),
  Scenario(
    id: 'materiales',
    title: 'Selección de materiales',
    category: 'Materiales',
    description: 'Elige el material adecuado para cada etapa.',
    objectives: ['Relacionar material con su indicación'],
    items: (l) => const [
      McqItem('Irrigante principal por su capacidad de disolver tejido orgánico:', ['Suero fisiológico', 'Hipoclorito de sodio', 'Alcohol', 'Agua destilada'], 1,
          'El hipoclorito de sodio disuelve tejido orgánico.', topic: 'Irrigación'),
      McqItem('Solución quelante para remover el barrillo dentinario:', ['EDTA', 'Hipoclorito de sodio', 'Peróxido de hidrógeno', 'Suero'], 0,
          'El EDTA actúa sobre el componente inorgánico.', topic: 'Irrigación'),
      McqItem('Material núcleo de la obturación de conductos:', ['Amalgama', 'Gutapercha', 'Ionómero', 'Resina fluida'], 1,
          'La gutapercha con cemento sellador es el estándar.', topic: 'Obturación'),
      McqItem('Para aislar el campo operatorio en endodoncia se usa:', ['Rollos de algodón', 'Dique de hule', 'Gasas', 'Hilo retractor'], 1,
          'El dique de hule es obligatorio en endodoncia.', topic: 'Aislamiento'),
    ],
    timeLimitSec: 120,
  ),
  Scenario(
    id: 'cavidades',
    title: 'Preparación de cavidades: clasificación',
    category: 'Operatoria',
    description: 'Clasifica lesiones según Black.',
    objectives: ['Aplicar la clasificación de Black'],
    items: (l) => const [
      McqItem('Lesión en la cara mesial del 25:', ['Clase I', 'Clase II', 'Clase III', 'Clase V'], 1, 'Proximal de posterior = clase II.', topic: 'Clasificación de Black'),
      McqItem('Lesión en fosas y fisuras oclusales del 46:', ['Clase I', 'Clase II', 'Clase IV', 'Clase VI'], 0, 'Fosas y fisuras = clase I.', topic: 'Clasificación de Black'),
      McqItem('Lesión distal del 12 que compromete el ángulo incisal:', ['Clase III', 'Clase IV', 'Clase II', 'Clase V'], 1, 'Proximal de anterior con ángulo incisal = clase IV.', topic: 'Clasificación de Black'),
      McqItem('Lesión en el tercio gingival vestibular del 33:', ['Clase V', 'Clase III', 'Clase I', 'Clase VI'], 0, 'Tercio gingival = clase V.', topic: 'Clasificación de Black'),
    ],
    timeLimitSec: 120,
  ),
  Scenario(
    id: 'radiologia',
    title: 'Interpretación radiográfica (descriptiva)',
    category: 'Radiología',
    description: 'Interpreta descripciones radiográficas educativas.',
    objectives: ['Reconocer estructuras radiopacas y radiolúcidas normales y patológicas'],
    items: (l) => const [
      McqItem('Línea radiopaca continua que rodea el alveolo:', ['Lámina dura', 'Ligamento periodontal', 'Conducto', 'Seno maxilar'], 0,
          'La lámina dura es la cortical alveolar.', topic: 'Radiología'),
      McqItem('Banda radiolúcida delgada entre la raíz y la lámina dura:', ['Cemento', 'Espacio del ligamento periodontal', 'Esmalte', 'Conducto incisivo'], 1,
          'Corresponde al espacio del ligamento periodontal.', topic: 'Radiología'),
      McqItem('Radiolucidez periapical bien delimitada con pérdida de lámina dura en un diente sin respuesta a pruebas sugiere:',
          ['Hallazgo normal', 'Periodontitis apical (requiere correlación clínica)', 'Esmalte hipermineralizado', 'Seno maxilar'], 1,
          'Sugiere periodontitis apical; el diagnóstico definitivo requiere correlación clínica.', topic: 'Radiología'),
    ],
    timeLimitSec: 120,
  ),
];

Scenario? scenarioById(String id) {
  for (final s in scenarios) {
    if (s.id == id) return s;
  }
  return null;
}

/// Evaluación de un intento de mapa de conductos: cada orificio cuenta una
/// vez; los toques que no coinciden con ningún orificio son errores.
({int hits, int misses, List<String> missed}) scoreCanalMap(CanalMapItem item, List<(double, double)> taps, double radius) {
  final found = <String>{};
  var misses = 0;
  for (final t in taps) {
    Orifice? best;
    var bestD = double.infinity;
    for (final o in item.orifices) {
      final dx = o.x - t.$1, dy = o.y - t.$2;
      final d = dx * dx + dy * dy;
      if (d < bestD) {
        bestD = d;
        best = o;
      }
    }
    if (best != null && bestD <= radius * radius && !found.contains(best.label)) {
      found.add(best.label);
    } else {
      misses++;
    }
  }
  return (
    hits: found.length,
    misses: misses,
    missed: item.orifices.where((o) => !found.contains(o.label)).map((o) => o.label).toList(),
  );
}

/// Puntúa una secuencia: 1 punto por cada paso en su posición correcta.
int scoreOrder(List<String> correct, List<String> answer) {
  var s = 0;
  for (var i = 0; i < correct.length && i < answer.length; i++) {
    if (correct[i] == answer[i]) s++;
  }
  return s;
}

/// Recomendaciones de estudio según los temas con errores.
List<String> recommendationsFor(Map<String, int> errorsByTopic) {
  final sorted = errorsByTopic.entries.where((e) => e.value > 0).toList()..sort((a, b) => b.value.compareTo(a.value));
  if (sorted.isEmpty) return ['¡Excelente! Intenta el siguiente nivel o el modo Evaluación académica.'];
  return [
    for (final e in sorted.take(3))
      'Repasa "${e.key}" (${e.value} ${e.value == 1 ? 'error' : 'errores'}): consulta ENDOLIMPRO, Anatomía o tus tarjetas de estudio.',
  ];
}
