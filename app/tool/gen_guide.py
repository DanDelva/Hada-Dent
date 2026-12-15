# Genera la guía de uso (Dart para la app y Markdown para docs) desde una sola fuente.
# Uso (desde app/): python3 tool/gen_guide.py lib/core/content/user_guide.dart ../docs/GUIA_DE_USO.md
import json, sys
G = [
 ("Primeros pasos", "rocket", None, [
  ("Qué es HaDa Dent", "Una app de estudio y organización para estudiantes de odontología. Funciona completa sin internet y sin IA; todo se guarda en tu dispositivo. La nube (Firebase o el servidor propio) y la IA local son opcionales."),
  ("Navegación", "La barra inferior tiene cinco pestañas: Inicio, Aprender, Clínica, Mentor IA y Perfil. Dentro de cada pestaña, toca una tarjeta para abrir el módulo y usa la flecha atrás para volver."),
  ("Buscar", "El ícono de lupa (en Inicio y Aprender) busca a la vez en pendientes, tarjetas, notas, documentos, protocolos y registros."),
  ("Privacidad", "Los datos de pacientes deben registrarse con identificadores anónimos y con consentimiento. Los expedientes, odontogramas y radiografías no se sincronizan salvo que lo actives en Ajustes."),
 ]),
 ("Inicio", "home", "/", [
  ("Panel del día", "Muestra tus clases de hoy, los pendientes próximos, los procedimientos guiados en curso y el estado del Mentor IA."),
  ("Accesos rápidos", "Atajos a ENDOLIMPRO, checklist clínico, nuevo odontograma y repaso de tarjetas del día."),
  ("Organizador académico", "Agenda, pendientes (tareas, exámenes, entregas y prácticas con recordatorio), horario semanal y materias con su color."),
  ("Enfoque y ergonomía", "Temporizador Pomodoro y de práctica, registro de minutos de estudio y recordatorios de pausas posturales."),
  ("Calculadoras", "Calificaciones por porcentaje, presupuesto de materiales, conversión de unidades y preparación de soluciones."),
 ]),
 ("Aprender", "school", "/learn", [
  ("ENDOLIMPRO", "Protocolos endodónticos paso a paso. Elige el protocolo y la pieza, sigue cada paso con su lista de verificación y retoma donde lo dejaste."),
  ("Atlas 3D", "Modelos en 3D con estilo realista. «Dientes permanentes en 3D» muestra las 32 piezas por capas: esmalte, dentina, pulpa y conductos, cemento, ligamento, hueso y encía. «Procesos y tratamientos» presenta, paso a paso: progresión de la caries, resina clase I, endodoncia, corona, implante y enfermedad periodontal, cada uno con referencias. Gestos: arrastra para girar, pellizca para acercar y toca dos veces para volver a la vista inicial. Explorar a detalle: toca una parte del modelo o su etiqueta (o elígela en «Explorar a detalle») y la cámara se acerca con una animación, el resto se vuelve casi transparente y aparece su ficha: ilustración microscópica, medidas de esa pieza, composición, histología, función y relevancia clínica; también aparecen sus etiquetas secundarias (cúspides, conductos, ápices). Toca la misma parte otra vez o la X para salir. Los botones de arriba cambian la vista (vestibular, lingual, mesial, distal, oclusal, apical). En el panel puedes encender o apagar capas, cambiar su transparencia y hacer cortes vestibulolingual, mesiodistal u horizontal, con un deslizador para mover el plano. «Tus modelos 3D» importa archivos .stl, .obj, .glb o .gltf (por ejemplo, de repositorios abiertos); se guardan solo en tu dispositivo."),
  ("Anatomía dental", "Fichas de las piezas permanentes y temporales con nomenclatura FDI: raíces, conductos, longitudes promedio y forma de acceso. El botón «Ver en 3D» abre la pieza en el Atlas 3D."),
  ("Simulación preclínica", "Escenarios por nivel (principiante, intermedio, avanzado) con puntaje y retroalimentación; guarda tu historial de intentos."),
  ("Estudio inteligente", "Tarjetas con repetición espaciada (SM-2), cuestionarios por tema o en modo examen, y notas de estudio."),
  ("Biblioteca", "Guarda tus PDF, documentos y apuntes para leerlos sin conexión. Puedes importarlos desde el dispositivo o desde Google Drive (solo lectura) si iniciaste sesión con Google."),
  ("Organizador visual", "Tableros de colores para acomodar a la vista tus documentos de la Biblioteca, tus notas de Estudio y las imágenes que subas (fotos del pizarrón, esquemas, modelos). Crea un tablero por materia, tema o examen con «Nuevo tablero». El botón «Agregar» sube imágenes (varias a la vez o con la cámara), un documento o una nota, y te deja elegir en qué tablero guardarlo; lo que no tiene tablero queda en la «Bandeja». Mantén pulsada una tarjeta y arrástrala a otro tablero, o usa su menú «⋯» para moverla, fijarla arriba, cambiarle el color, editarla o eliminarla. Arriba puedes filtrar por documentos, notas o imágenes, buscar y cambiar entre la vista en columnas y la de mosaico. Eliminar un tablero no borra sus tarjetas: vuelven a la Bandeja. Las imágenes se guardan solo en tu dispositivo; no subas fotos que identifiquen a un paciente."),
 ]),
 ("Clínica", "medical", "/clinic", [
  ("Odontograma digital", "Registro por superficies en dentición permanente, temporal o mixta, con historial de cambios y exportación a PDF."),
  ("Expedientes académicos", "Casos con identificador anónimo, consentimiento, sesiones clínicas supervisadas, hallazgos, odontogramas y radiografías vinculadas."),
  ("Checklists clínicos", "Listas antes, durante y después del procedimiento (incluye el ciclo de esterilización) con registro de cada ejecución."),
  ("Bioseguridad y esterilización", "Guías, bitácora de ciclos de esterilización e incidencias con su prioridad."),
  ("Radiología", "Biblioteca de radiografías educativas: visor con zoom, anotaciones sobre la imagen, comparación lado a lado y autoevaluación. Usa solo imágenes autorizadas y sin datos identificables."),
  ("Portafolio profesional", "Evidencias de prácticas simuladas, preclínicas y clínicas supervisadas, con fotografía o escaneo."),
  ("Inventario de instrumental", "Existencias, préstamos con fecha de devolución, mantenimiento y alertas."),
  ("Materiales y gastos", "Existencias, compras, estadísticas de gasto, presupuesto mensual y listas de materiales por práctica."),
  ("Escáner de listas", "Convierte la lista de materiales de una práctica en una lista editable. En Android lee el texto de una foto directamente en el teléfono; en la web puedes pegar el texto. La IA local solo es una mejora opcional."),
 ]),
 ("Mentor IA", "auto_awesome", "/mentor", [
  ("Qué hace", "Asistente de estudio que responde dudas y puede basarse en tus documentos de la Biblioteca. Solo usa IA local y gratuita (Ollama, llama.cpp o LM Studio en tu equipo o red privada); nunca servicios de pago."),
  ("Cómo activarlo", "En Perfil → Ajustes activa el Mentor IA e indica la dirección de tu servidor local. Si no está disponible, el resto de la app funciona igual."),
 ]),
 ("Perfil", "person", "/profile", [
  ("Cuenta y sincronización", "Modo local (predeterminado), Firebase en plan gratuito o el servidor HaDa Dent. Puedes iniciar sesión con correo o con Google."),
  ("Ajustes", "Rol, tema claro u oscuro, IA local, privacidad, sincronización de datos clínicos, recordatorios, bloqueo con PIN y copias de seguridad (exportar y restaurar)."),
  ("Logros y progreso", "Puntos de experiencia e insignias por completar protocolos, checklists, simulaciones y repasos."),
  ("Reportes y exportación", "Exporta en PDF, Excel o CSV los datos de todos los módulos."),
  ("Grupos y comunidad", "Grupos de estudio con docentes; requiere el servidor HaDa Dent."),
  ("Guía de uso", "Esta guía: qué hace cada apartado, con un acceso directo a cada uno."),
 ]),
 ("Consejos", "lightbulb", None, [
  ("Respaldo", "Exporta una copia de seguridad de vez en cuando desde Ajustes, sobre todo antes de cambiar de teléfono."),
  ("Sin costos", "Todo es gratuito: sin suscripciones, sin APIs de pago y con distribución directa (APK en Android, web en iPhone)."),
  ("Uso educativo", "Los contenidos son de apoyo para estudiar y no sustituyen la supervisión clínica ni el juicio docente."),
 ]),
]
def dq(s): return "'" + s.replace("\\","\\\\").replace("'", "\\'") + "'"
icons={"rocket":"Icons.rocket_launch_rounded","home":"Icons.home_rounded","school":"Icons.school_rounded","medical":"Icons.medical_services_rounded","auto_awesome":"Icons.auto_awesome_rounded","person":"Icons.person_rounded","lightbulb":"Icons.lightbulb_rounded"}
out=["// GENERADO por tool/gen_guide.py (junto con docs/GUIA_DE_USO.md). No editar a mano.","import 'package:material_ui/material_ui.dart';","","class GuideItem {","  const GuideItem(this.title, this.text);","  final String title;","  final String text;","}","","class GuideSection {","  const GuideSection(this.title, this.icon, this.route, this.items);","  final String title;","  final IconData icon;","  final String? route;","  final List<GuideItem> items;","}","","const userGuide = <GuideSection>["]
for t,ic,route,items in G:
    out.append(f"  GuideSection({dq(t)}, {icons[ic]}, {dq(route) if route else 'null'}, [")
    for a,b in items: out.append(f"    GuideItem({dq(a)}, {dq(b)}),")
    out.append("  ]),")
out.append("];")
open(sys.argv[1],'w').write("\n".join(out)+"\n")
md=["# Guía de uso de HaDa Dent","","Qué hace cada apartado de la app y cómo usarlo. La misma guía está dentro de la app en **Perfil → Guía de uso**.",""]
for t,ic,route,items in G:
    md.append(f"## {t}"); md.append("")
    for a,b in items: md.append(f"- **{a}.** {b}")
    md.append("")
open(sys.argv[2],'w').write("\n".join(md))
