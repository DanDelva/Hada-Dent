# Módulos

Todos los módulos guardan sus datos localmente y funcionan **sin conexión y sin IA**. Donde la IA
aporta algo, es un paso opcional con alternativa local. Código en `app/lib/features/<módulo>/`.

## Inicio (dashboard) — `dashboard/`
Carga solo de la base local (no espera a red ni IA): alertas (pendientes vencidos, sobrecarga académica,
préstamos vencidos, instrumental dañado, materiales por agotarse, presupuesto excedido), horario de hoy, pendientes, procedimientos para
continuar, tarjetas por repasar, gasto del mes, XP y estado del Mentor IA.

## Aprender
- **ENDOLIMPRO** (`endolimpro/`): 7 protocolos de endodoncia (diagnóstico, aislamiento, apertura,
  conductometría, instrumentación, obturación, restauración) con objetivo, explicación,
  instrumental, materiales, pasos, errores frecuentes, bioseguridad y referencias generales.
  **Modo guiado** paso a paso con cronómetro, temporizadores por paso, notas y reanudación.
  Marcados como *borrador pendiente de revisión docente*.
- **Anatomía dental** (`anatomy/`): arcadas permanente (32) y temporal (20) con nomenclatura FDI;
  ficha por pieza (raíces, conductos habituales, notas clínicas) y diagrama interactivo
  con rotación; botón **Ver en 3D** que abre la pieza en el Atlas 3D.
- **Atlas 3D** (`atlas3d/`): visor 3D propio (sin dependencias ni red) con estilo realista.
  - **Anatomía**: las 32 piezas permanentes con medidas de Wheeler, raíces y conductos según
    Vertucci, por capas (esmalte, dentina, pulpa, cemento, ligamento, hueso, encía) con
    transparencia, corte en tres ejes y vistas (vestibular, lingual, mesial, distal, oclusal).
    Encía con papilas y hueso alveolar como bloque cortado (corticales y trabéculas).
  - **Explorar a detalle**: al tocar una parte (o elegirla en la lista), la cámara se acerca con
    una animación, el resto se vuelve casi transparente, una franja de luz recorre el tejido y
    aparece su ficha: ilustración histológica, medidas de la pieza, composición, histología,
    función y relevancia clínica.
  - **Procedimientos paso a paso** (6 temas, 33 pasos): progresión de la caries, restauración con
    resina, endodoncia, corona, implante y periodonto (sano, gingivitis, periodontitis, sondaje),
    cada uno con explicación y referencias.
  - **Tus modelos 3D**: importa STL, OBJ, GLB o glTF (máx. 60 MB). Se simplifican a ~30 000
    triángulos y se guardan **solo en el dispositivo**. Fuentes gratuitas en
    [`FUENTES_ANATOMICAS.md`](FUENTES_ANATOMICAS.md).
- **Simulación preclínica** (`simulations/`): escenarios (canales, apertura, diagnóstico,
  instrumental, materiales, cavidades, radiología) con preguntas, ordenamiento de pasos y mapa
  de conductos tocando la cámara pulpar; niveles principiante/intermedio/avanzado/examen,
  puntuación, retroalimentación e historial.
- **Estudio** (`study/`): tarjetas con repetición espaciada **SM-2**, cuestionarios y examen
  simulado desde un banco local con fuentes, notas y mapas conceptuales. Con IA (opcional):
  generar tarjetas/quiz/resumen/plan desde tus documentos; **el usuario revisa cada elemento antes
  de guardarlo**.
- **Biblioteca** (`library/`): importa PDF/DOCX/PPTX/TXT/MD (máx. 25 MB); extrae el texto
  (DOCX/PPTX/TXT en el dispositivo) para la búsqueda local; visor de PDF; indexado opcional en el
  servidor para el RAG.
- **Organizador visual** (`boards/`): tableros de colores (tipo `board`, con nombre, color y
  orden) que reúnen documentos de la Biblioteca, notas de Estudio e imágenes propias (tipo
  `board_image`, guardadas como blobs locales de hasta 15 MB). Cada tarjeta solo guarda en su
  registro el tablero (`boardId`), si está fijada y su color; lo que no tiene tablero o apunta a uno
  borrado aparece en la Bandeja. Vista en columnas con arrastrar y soltar, o en mosaico; filtros
  por tipo y búsqueda. Eliminar un tablero devuelve sus tarjetas a la Bandeja. Sin IA ni red.

## Clínica
- **Odontograma** (`odontogram/`): dentición permanente, temporal o mixta; estados por superficie
  (caries, restauración, endodoncia, ausente, etc.); resumen y exportación.
- **Expedientes académicos** (`records/`): código anonimizado aleatorio (no derivado de datos
  personales), consentimiento registrado, sesiones y validación docente. Sin nombres ni
  identificadores directos.
- **Checklists clínicos** (`checklists/`): antes/durante/después (incluye verificación de pasos
  críticos con el docente); cada ejecución queda registrada.
- **Bioseguridad** (`biosafety/`): guías, bitácora de esterilización (ciclo, indicador, resultado)
  e incidencias con severidad.
- **Radiología educativa** (`radiology/`): importa radiografías autorizadas, anota estructuras,
  invierte, ajusta brillo y contraste y compara dos imágenes.
- **Instrumental** (`instruments/`): inventario con estado, esterilización y préstamos con
  vencimiento.
- **Materiales y gastos** (`materials/`): existencias con mínimo, compras, listas por práctica,
  presupuesto mensual y estadísticas (fl_chart).
- **Escáner de listas** (`scanner/`): OCR en el dispositivo con ML Kit (Android/iOS) o texto pegado
  en otras plataformas → parser local que detecta cantidades, unidades y categorías → lista
  editable → importación a materiales. La IA es solo un refinamiento opcional.
- **Portafolio** (`portfolio/`): evidencias separadas por modo *simulado / preclínico / clínico
  supervisado*, metas y exportación.

## Mentor IA — `mentor/`
Chat con estados visibles. Con IA: respuestas del servidor con fuentes de tus documentos. Sin IA:
búsqueda local con cita de la fuente o "No encontré información suficiente". Advierte si el texto
parece contener datos de pacientes.

## Perfil
- **Guía de uso** (`guide/`): qué hace cada apartado, con botón para ir a cada uno. Se genera
  desde `app/tool/gen_guide.py` junto con [`GUIA_DE_USO.md`](GUIA_DE_USO.md).
- **Organizador** (`organizer/`): agenda mensual, pendientes (tareas, exámenes, entregas,
  prácticas) ordenados por urgencia, horario semanal, materias y calificaciones, detección local
  de sobrecarga y plan de estudio automático (sin IA).
- **Enfoque y ergonomía** (`focus/`): pomodoro (estudio/práctica), recordatorios de postura con
  notificación local, guía de micropausas y estiramientos, y registro de sesiones.
- **Logros** (`gamification/`): XP, niveles, rachas e insignias. **Nunca premia la velocidad** en
  procedimientos: se recompensa completar checklists, seguir protocolos y estudiar.
- **Reportes** (`reports/`): académico, instrumental, materiales, endodoncia, evaluaciones,
  bioseguridad, clínico (anonimizado) y enfoque, en **PDF, Excel y CSV**.
- **Comunidad** (`community/`): grupos de estudio con código, publicaciones; roles
  estudiante/docente/admin. Requiere el servidor; el último contenido queda en caché local.
- **Búsqueda universal** (`search/`): protocolos, pasos, piezas dentales, preguntas, guías,
  checklists, escenarios y todos tus registros.
- **Calculadoras** (`calculators/`): promedio ponderado y nota necesaria, presupuesto, conversión
  de unidades y temperatura, soluciones (%↔mg/ml, diluciones C1V1 = C2V2).
- **Ajustes y cuenta** (`settings/`): perfil, tema claro/oscuro, IA y servidor, sincronización de
  datos clínicos (desactivada por defecto), PIN, notificaciones, respaldo JSON, proveedor de
  sincronización (FastAPI o Firebase).
