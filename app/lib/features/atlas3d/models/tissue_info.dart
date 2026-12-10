import 'tooth_model.dart';

/// Ilustración microscópica que acompaña a la ficha de un tejido.
enum MicroKind { enamel, dentin, pulp, cementum, pdl, bone, gingiva, caries, implant }

/// Ficha "a detalle" de una capa del Atlas 3D (modo explorar).
class TissueDetail {
  const TissueDetail({
    required this.title,
    required this.summary,
    this.composition = '',
    this.histology = const [],
    this.function = '',
    this.clinical = const [],
    this.facts = const [],
    this.micro,
    this.microCaption = '',
  });

  final String title;
  final String summary;
  final String composition;
  final List<String> histology;
  final String function;
  final List<String> clinical;

  /// Medidas de la pieza que se está viendo (nombre, valor).
  final List<(String, String)> facts;
  final MicroKind? micro;
  final String microCaption;
}

String _mm(double v) => '${v.toStringAsFixed(1).replaceAll('.', ',')} mm';

/// Ficha de la capa [layer]; con [tooth] agrega medidas de esa pieza.
///
/// Fuentes generales: Nanci, *Ten Cate's Oral Histology*; Berkovitz, *Oral
/// Anatomy, Histology and Embryology*; Newman y Carranza, *Clinical
/// Periodontology*; Gargiulo et al. 1961 (inserción supracrestal);
/// Garberoglio y Brännström 1976 (densidad de túbulos).
TissueDetail? tissueDetail(String layer, {ToothModel? tooth}) {
  final m = tooth;
  switch (layer) {
    case 'enamel':
      return TissueDetail(
        title: 'Esmalte',
        summary:
            'El tejido más mineralizado del cuerpo. Cubre la corona anatómica y termina en filo en la unión '
            'amelocementaria. Es acelular: una vez formado no se regenera.',
        composition: '≈ 96 % mineral (cristales de hidroxiapatita) y ≈ 4 % agua y matriz orgánica (en peso).',
        histology: const [
          'Prismas o varillas de ≈ 4–8 µm, en corte transversal con forma de "ojo de cerradura".',
          'Estrías de Retzius (crecimiento) que llegan a la superficie como periquimatías.',
          'Bandas de Hunter-Schreger por el cambio de dirección de los prismas.',
          'Penachos y laminillas cerca de la unión amelodentinaria.',
          'Lo forman los ameloblastos, que desaparecen cuando el diente erupciona.',
        ],
        function: 'Resiste la masticación y el desgaste, y protege a la dentina, que es más blanda.',
        clinical: const [
          'Desmineralización inicial (mancha blanca): reversible con flúor e higiene.',
          'El grabado ácido disuelve parte de los prismas y crea microretención para la adhesión.',
          'Las fosas y fisuras retienen biopelícula: zona frecuente de caries en posteriores.',
        ],
        facts: [
          if (m != null) ('Espesor axial (modelo)', _mm(m.eAx)),
          if (m != null) ('Espesor en cúspides/borde (modelo)', _mm(m.eOcc)),
          if (m != null) ('Altura de la corona', _mm(m.crownLen)),
          const ('Máximo habitual en cúspides', '≈ 2,5 mm'),
        ],
        micro: MicroKind.enamel,
        microCaption: 'Prismas del esmalte en corte transversal (patrón en "ojo de cerradura").',
      );
    case 'dentin':
      return TissueDetail(
        title: 'Dentina',
        summary:
            'Forma el cuerpo del diente bajo el esmalte y el cemento. Junto con la pulpa forma el complejo '
            'dentinopulpar: es un tejido vivo y sensible.',
        composition: '≈ 70 % mineral, ≈ 20 % matriz orgánica (sobre todo colágeno tipo I) y ≈ 10 % agua (en peso).',
        histology: const [
          'Túbulos dentinarios en forma de S, de la pulpa hasta la unión amelodentinaria, con la prolongación del odontoblasto.',
          'Densidad: ≈ 45 000 túbulos/mm² junto a la pulpa y ≈ 20 000/mm² junto al esmalte.',
          'Dentina peritubular (más mineralizada) e intertubular; predentina sin mineralizar junto a la pulpa.',
          'Primaria (durante la formación), secundaria (fisiológica, toda la vida) y terciaria (reactiva o reparadora).',
        ],
        function: 'Da soporte elástico al esmalte, protege a la pulpa y transmite estímulos (sensibilidad).',
        clinical: const [
          'Sensibilidad dentinaria: movimiento del fluido en los túbulos expuestos (teoría hidrodinámica).',
          'La caries avanza más rápido en dentina que en esmalte, siguiendo los túbulos.',
          'Adhesión: la resina infiltra el colágeno desmineralizado y forma la capa híbrida.',
          'Ante agresiones lentas se forma dentina terciaria que aleja a la pulpa del estímulo.',
        ],
        facts: [
          if (m != null) ('Techo de la cámara sobre la UAC (modelo)', _mm(m.pulpRoof)),
          if (m != null) ('Dentina + esmalte sobre la cámara', '≈ ${_mm(m.crownLen - m.pulpRoof)}'),
          if (m != null) ('Longitud de la raíz', _mm(m.rootLen)),
        ],
        micro: MicroKind.dentin,
        microCaption: 'Túbulos dentinarios con la prolongación del odontoblasto y dentina peritubular.',
      );
    case 'pulp':
      final canals = m == null ? const <String>[] : [for (final (n, _) in m.canalPaths()) n];
      return TissueDetail(
        title: 'Pulpa dental',
        summary:
            'Tejido conectivo laxo, vascularizado e inervado, que ocupa la cámara pulpar (corona) y los conductos '
            'radiculares, y se comunica con el periodonto por el foramen apical.',
        histology: const [
          'Capa odontoblástica en la periferia (en empalizada).',
          'Zona pobre en células (de Weil) con el plexo nervioso de Raschkow.',
          'Zona rica en células (fibroblastos y células madre).',
          'Núcleo pulpar con vasos, nervios y fibroblastos.',
          'Fibras A-delta (dolor agudo y localizado) y C (dolor sordo e irradiado).',
        ],
        function: 'Formativa (dentina), nutritiva, sensitiva y defensiva.',
        clinical: const [
          'Pulpitis reversible o irreversible y necrosis: base del diagnóstico endodóntico.',
          'Los cuernos pulpares bajo las cúspides se exponen con facilidad al preparar cavidades.',
          'La cámara se reduce con la edad por depósito de dentina secundaria.',
        ],
        facts: [
          if (m != null) ('Conductos en esta pieza (modelo)', canals.isEmpty ? '—' : '${canals.length}: ${canals.join(', ')}'),
          if (m != null) ('Configuración habitual', m.info.canals),
          if (m != null) ('Techo de la cámara sobre la UAC', _mm(m.pulpRoof)),
        ],
        micro: MicroKind.pulp,
        microCaption: 'Zonas de la pulpa, de la dentina (arriba) al núcleo con vasos y nervios.',
      );
    case 'cementum':
      return TissueDetail(
        title: 'Cemento',
        summary: 'Tejido mineralizado delgado que cubre la raíz. En él se insertan las fibras del ligamento periodontal.',
        composition: '≈ 45–50 % mineral; el resto, colágeno y agua.',
        histology: const [
          'Cemento acelular de fibras extrínsecas: tercios cervical y medio.',
          'Cemento celular (cementocitos en lagunas): tercio apical y furcas.',
          'Fibras de Sharpey: extremos de las fibras del ligamento atrapados en el cemento.',
          'En la UAC: ≈ 60 % el cemento cubre al esmalte, ≈ 30 % borde a borde y ≈ 10 % deja dentina expuesta.',
        ],
        function: 'Ancla el diente al alvéolo, repara la raíz y compensa el desgaste con aposición apical.',
        clinical: const [
          'Raspado y alisado radicular en periodontitis.',
          'Hipercementosis y reabsorciones radiculares.',
          'Si queda dentina expuesta en el cuello, puede haber sensibilidad.',
        ],
        facts: [
          const ('Espesor cervical', '≈ 20–50 µm'),
          const ('Espesor apical', '≈ 150–200 µm'),
          if (m != null) ('Raíces', m.info.roots),
          if (m != null && m.multiRoot) ('Tronco radicular (UAC a furca)', _mm(m.trunk)),
        ],
        micro: MicroKind.cementum,
        microCaption: 'Dentina, cemento acelular y celular (cementocitos) y fibras de Sharpey hacia el ligamento.',
      );
    case 'pdl':
      return TissueDetail(
        title: 'Ligamento periodontal',
        summary:
            'Tejido conectivo denso que une el cemento con el hueso alveolar. Amortigua y transmite las fuerzas '
            'de la masticación.',
        histology: const [
          'Grupos de fibras principales: crestales, horizontales, oblicuas (las más numerosas), apicales e interradiculares.',
          'Fibroblastos, cementoblastos, osteoblastos y restos epiteliales de Malassez.',
          'Vasos sanguíneos y receptores propioceptivos.',
        ],
        function: 'Soporte y amortiguación, propiocepción, nutrición y remodelado del cemento y del hueso.',
        clinical: const [
          'Ensanchamiento del espacio en la radiografía por trauma oclusal o infección.',
          'En la periodontitis se pierde la inserción de sus fibras.',
          'Si desaparece, el diente se fusiona con el hueso (anquilosis).',
        ],
        facts: const [('Ancho habitual', '≈ 0,15–0,38 mm (menor en el tercio medio)'), ('Ancho en el modelo', '0,22 mm')],
        micro: MicroKind.pdl,
        microCaption: 'Fibras oblicuas entre el cemento (izquierda) y el hueso alveolar (derecha).',
      );
    case 'bone':
      return TissueDetail(
        title: 'Hueso alveolar',
        summary:
            'Proceso alveolar de los maxilares que aloja las raíces. Aquí se muestra como un bloque cortado a '
            'mitad del espacio con los dientes vecinos.',
        histology: const [
          'Hueso alveolar propiamente dicho: reviste el alvéolo, recibe fibras de Sharpey; en la radiografía es la lámina dura.',
          'Corticales vestibular y lingual (hueso compacto).',
          'Hueso esponjoso entre ellas: trabéculas con médula ósea.',
          'Osteoblastos, osteocitos en lagunas y osteoclastos (remodelado continuo).',
        ],
        function: 'Sostiene al diente y se adapta a las fuerzas; se reabsorbe si el diente se pierde.',
        clinical: const [
          'En salud, la cresta queda ≈ 1,5–2 mm apical a la unión amelocementaria.',
          'Pérdida ósea horizontal o vertical en la periodontitis.',
          'Dehiscencias y fenestraciones donde la cortical vestibular es delgada.',
          'El movimiento ortodóncico se basa en su remodelado.',
        ],
        facts: [
          const ('Cresta en el modelo', '1,8 mm apical a la UAC'),
          const ('Inserción supracrestal (Gargiulo)', '≈ 2,04 mm (epitelio de unión + tejido conectivo)'),
          if (m != null) ('Festoneado proximal (modelo)', _mm(0.85 * m.scallopHeight)),
        ],
        micro: MicroKind.bone,
        microCaption: 'Cortical (arriba) y hueso esponjoso con trabéculas, médula y osteocitos.',
      );
    case 'gingiva':
      return TissueDetail(
        title: 'Encía',
        summary:
            'Mucosa masticatoria que rodea el cuello de los dientes y cubre el proceso alveolar. Sella el '
            'periodonto frente a la cavidad bucal.',
        histology: const [
          'Epitelio plano estratificado queratinizado (o paraqueratinizado) con crestas epiteliales.',
          'Epitelio del surco y epitelio de unión, no queratinizados, unidos al diente.',
          'Lámina propia con fibras gingivales: dentogingivales, circulares y transeptales.',
        ],
        function: 'Protección mecánica y barrera frente a bacterias; mantiene la inserción alrededor del cuello.',
        clinical: const [
          'Zonas: encía marginal (libre), papila interdental, encía adherida con punteado y mucosa alveolar.',
          'Gingivitis: enrojecimiento, edema y sangrado al sondaje; es reversible.',
          'Recesión gingival y agrandamientos.',
        ],
        facts: [
          const ('Surco gingival sano', '≈ 0,5–3 mm al sondaje'),
          if (m != null) ('Altura de la papila (modelo)', _mm(m.scallopHeight)),
          if (m != null) ('Pieza', '${m.info.fullName} (FDI ${m.fdi})'),
        ],
        micro: MicroKind.gingiva,
        microCaption: 'Epitelio queratinizado con crestas epiteliales sobre la lámina propia.',
      );
    case 'caries':
      return const TissueDetail(
        title: 'Caries y lesiones',
        summary:
            'Enfermedad mediada por la biopelícula: los ácidos de las bacterias que fermentan azúcares '
            'desmineralizan el esmalte y luego la dentina.',
        histology: [
          'Esmalte: zona superficial, cuerpo de la lesión, zona oscura y zona translúcida.',
          'Dentina: zona necrótica, infectada, afectada (desmineralizada, remineralizable) y dentina esclerótica.',
        ],
        clinical: [
          'Se elimina la dentina infectada y se conserva la afectada cuando es posible (mínima intervención).',
          'Clasificación ICDAS para la detección visual.',
        ],
        micro: MicroKind.caries,
        microCaption: 'Avance de la lesión: del esmalte a la dentina siguiendo los túbulos.',
      );
    case 'implant':
      return const TissueDetail(
        title: 'Implante y pilar',
        summary: 'Tornillo de titanio colocado en el hueso que, tras la oseointegración, sostiene un pilar y una corona.',
        histology: [
          'Oseointegración: contacto directo hueso-implante, sin ligamento periodontal.',
          'Alrededor del pilar, la mucosa forma un sello con fibras paralelas (no insertadas).',
        ],
        clinical: [
          'Sin ligamento no hay propiocepción ni movilidad fisiológica.',
          'Riesgo de mucositis y periimplantitis: control de biopelícula.',
        ],
        micro: MicroKind.implant,
        microCaption: 'Hueso en contacto directo con las espiras del implante.',
      );
    case 'restoration':
      return const TissueDetail(
        title: 'Restauración',
        summary: 'Material que reemplaza el tejido perdido y devuelve forma y función (resina compuesta, cerámica, etc.).',
        clinical: ['Sellado marginal y adaptación a la anatomía oclusal.', 'Control de contactos y oclusión al terminar.'],
      );
    case 'lesion':
      return const TissueDetail(
        title: 'Lesión periapical',
        summary:
            'Inflamación del periodonto apical por infección del conducto; en la radiografía se ve como una '
            'zona oscura alrededor del ápice.',
        clinical: ['Su resolución depende de desinfectar y sellar el sistema de conductos.'],
      );
    case 'calculus':
      return const TissueDetail(
        title: 'Biopelícula y cálculo',
        summary: 'La biopelícula se adhiere al diente; al mineralizarse forma el cálculo (sarro), supra o subgingival.',
        clinical: ['El cálculo no causa la enfermedad por sí solo, pero retiene biopelícula; se elimina con raspado.'],
      );
    case 'material':
      return const TissueDetail(
        title: 'Materiales',
        summary: 'Materiales de la etapa mostrada: ácido, adhesivo, irrigantes, gutapercha, etc.',
      );
    case 'instrument':
      return const TissueDetail(
        title: 'Instrumentos',
        summary: 'Instrumental de la etapa mostrada (limas, sonda, aguja de irrigación, etc.).',
      );
  }
  return null;
}
