# Limitaciones conocidas y alternativas

Este documento cumple la regla "si una función avanzada no es viable, implementar una alternativa
funcional y documentar la limitación".

## Funcionalidad

| Tema | Estado actual | Alternativa / siguiente paso |
|---|---|---|
| **Atlas 3D** | Visor 3D propio con modelos **paramétricos** (medidas promedio de Wheeler, conductos según Vertucci): son representativos, no copias de dientes reales; la dentición temporal solo está en 2D. No se incluyen modelos de escaneo de terceros. Render en CPU: modelos importados de más de ~30 000 triángulos se simplifican. glTF sin compresión Draco/meshopt ni archivos `.bin` externos; no se importan texturas. | Descargar modelos reales gratuitos (NIH 3D, Z-Anatomy, etc.) e importarlos: ver [`FUENTES_ANATOMICAS.md`](FUENTES_ANATOMICAS.md). |
| **Contenido educativo** | Protocolos, preguntas y guías redactados a partir de principios generales, con referencias bibliográficas generales. | Marcado como *borrador pendiente de revisión docente*: tu institución debe validarlo antes de usarlo como material oficial. |
| **Blobs** (PDF, radiografías, fotos) | Solo en el dispositivo donde se importaron; no se sincronizan. | Deliberado por privacidad y tamaño. Siguiente paso: almacenamiento de objetos cifrado (S3/MinIO) con sincronización opt-in. |
| **Texto de PDF en el dispositivo** | DOCX/PPTX/TXT/MD se extraen localmente; el texto de PDF no. | El PDF se ve en el visor y, si hay servidor, se indexa allí (pypdf) para el RAG. |
| **OCR** | ML Kit en Android/iOS. En Web y escritorio no hay OCR. | Pegar el texto de la lista: el mismo parser local la convierte en materiales. |
| **Notificaciones** | Locales en Android/iOS/macOS/Linux; en Web no se programan. | El dashboard muestra siempre los recordatorios y alertas. |
| **Comunidad** | Requiere el backend FastAPI (no funciona solo con Firebase). Sin conexión muestra la última copia en caché. | — |
| **IA con Firebase** | Firestore no ejecuta IA/RAG. | Desplegar el backend con `FIREBASE_PROJECT_ID` para usar la misma cuenta. |
| **Conflictos** | Último-en-escribir-gana por registro completo (con historial local de versiones). | Suficiente para datos personales de un usuario en varios dispositivos; fusión por campo sería una mejora futura. |
| **Límite de intentos** | Backend: en memoria por proceso. PIN: se reinicia al cerrar la app. | Para varias réplicas del API, usar Redis para el *rate limiting*. |
| **Cifrado en reposo en el dispositivo** | SQLite local sin cifrar; protegido por el sandbox del sistema y el PIN de la app. Tokens en almacenamiento seguro. | Evaluar SQLCipher (`sqlcipher_flutter_libs`) si la institución lo exige. |

## No verificado en el entorno de desarrollo

El entorno donde se construyó no tenía Android SDK, Xcode ni demonio Docker. Por eso **no se
verificaron aquí**:

- Build de APK/AAB e IPA (el job `android` de CI genera un APK de depuración).
- Imagen Docker del backend (CI la construye).
- Migraciones sobre PostgreSQL (CI ejecuta `alembic upgrade head` contra PostgreSQL 17); se
  verificaron sobre SQLite.
- Proveedores de IA reales (Ollama, llama.cpp): las pruebas usan un proveedor simulado
  que valida el contrato (contexto, fuentes, cuota, errores).

Sí se verificó: `dart analyze`, `flutter test` (todas las pantallas en 1280 px y 390 px sin red ni
IA), `flutter build web` probado en Chromium (incluido el modo sin conexión), `pytest` del backend y `alembic upgrade head` en
SQLite.
