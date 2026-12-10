# Arquitectura de HaDa Dent

## Visión general

```
┌──────────────────────────── App Flutter (todas las plataformas) ───────────────────────────┐
│  UI (Material 3, GoRouter, Riverpod)                                                        │
│     │                                                                                       │
│  EntityStore (Drift/SQLite) ── entities · outbox · entity_history · kv_store · blobs        │
│     │  escritura local inmediata; nunca espera a la red                                     │
│  SyncService ── cola (outbox) → SyncBackend ──┬── FastApiSyncBackend  (servidor propio)     │
│                                               └── FirestoreSyncBackend (Firebase, REST)     │
│  AiService  ── estado aislado; si falla, el Mentor responde con búsqueda local              │
└─────────────────────────────────────────────────────────────────────────────────────────────┘
           │ HTTPS (JWT propio o ID token de Firebase)
┌──────────┴──────────── Backend FastAPI (opcional) ─────────────────────────────────────────┐
│ /auth  /sync/push /sync/pull  /ai/status /ai/chat /ai/generate  /documents  /community      │
│ SQLAlchemy 2 + Alembic (PostgreSQL en producción, SQLite en desarrollo/pruebas)             │
│ IA gratuita y local: none | ollama | openai_compatible (llama.cpp, LM Studio) — sin APIs de pago │
│ RAG: extracción (PDF/DOCX/PPTX/TXT) → fragmentos → BM25 → respuesta con fuentes             │
└─────────────────────────────────────────────────────────────────────────────────────────────┘
```

## Local-first

- **Almacén genérico de documentos** (`app/lib/core/db/`): cada registro es una entidad
  `{id (UUID v4), type, data (JSON), createdAt, updatedAt, deleted, version, deviceId}`.
  Los módulos guardan sus datos como tipos (`T.task`, `T.instrument`, `T.clinicalRecord`…, ver
  `core/providers.dart`). Esto evita migraciones por cada módulo y permite sincronizar todo con un
  único protocolo.
- **Cada escritura** actualiza `entities`, añade una fila en `entity_history` (historial de
  modificaciones) y deja una entrada en `outbox` (una por entidad: varias ediciones sin conexión
  se compactan en un único envío).
- **Borrado lógico** (tombstones) para que las bajas también se sincronicen.
- `updatedAt` es estrictamente creciente por dispositivo (reloj lógico híbrido simple), lo que
  evita empates en ediciones rápidas.
- **Blobs** (PDF, imágenes de radiografías, fotos) se guardan en la tabla `blobs` del dispositivo
  y **no** se sincronizan (ver limitaciones).
- **Respaldo** completo exportable/importable en JSON desde Ajustes.

## Motor de sincronización (`core/sync/`)

1. `push`: envía lotes del outbox listos según su backoff. El servidor aplica
   **último-en-escribir-gana** (`updatedAt`, desempate por `deviceId`) y responde
   `{accepted: [ids], conflicts: [versión ganadora]}`. Los conflictos se aplican localmente.
2. `pull`: descarga cambios desde un cursor (`server_seq` en FastAPI; `server_time|docName` en
   Firestore) paginando hasta `has_more = false`. Un cambio remoto solo sobrescribe si es más
   nuevo **y** no hay una edición local pendiente más reciente.
3. `markSynced` solo elimina la entrada del outbox si la entidad no cambió mientras se enviaba
   (control de concurrencia por `updatedAt`).
4. Fallos: **backoff exponencial** por entrada (hasta 30 min); se reinicia al recuperar conexión.
5. Disparadores: al iniciar, cada 3 minutos, al volver la conectividad y manualmente.
6. **Idempotencia**: reenviar el mismo cambio no crea duplicados (clave `(user_id, id)`).
7. **Datos clínicos** (`clinical_record`, `record_session`, `odontogram`, `radiograph`) son
   *solo locales* por defecto; sincronizarlos exige activarlo explícitamente en Ajustes.

Las pruebas `app/test/sync_engine_test.dart` cubren convergencia entre dispositivos, conflictos,
envíos obsoletos, borrados, reintentos sin conexión y paginación de 450 registros.

## Firebase como backend (opción sin servidor)

Se evaluó usar Firebase del usuario como backend. Decisión: **híbrida**.

- Sincronización directa con **Firestore por REST** y **Firebase Auth (correo/contraseña) por
  REST**: no hace falta el SDK nativo ni archivos `google-services.json`, por lo que funciona igual
  en Android, iOS, Web y escritorio.
- Datos en `users/{uid}/records/{id}`; las reglas (`firebase/firestore.rules`) solo permiten
  al dueño leer/escribir y validan la forma de cada documento.
- La **IA, el RAG y la comunidad** requieren el backend FastAPI (no se ejecutan en Firestore). El
  backend acepta los **ID tokens de Firebase** (`FIREBASE_PROJECT_ID`), así que una misma cuenta
  de Firebase sirve para ambos.

## Capa de IA

- La app consulta `/ai/status` y expone estados: *Disponible, Conectando, Desconectado, Error,
  Límite de uso, Desactivado*. Estos estados **solo** afectan al módulo de IA.
- Sin IA, el Mentor usa `localAnswer()` (`features/mentor/`): busca en protocolos, anatomía,
  bancos de preguntas, guías de bioseguridad, checklists y documentos del usuario, y cita la
  fuente. Si no encuentra nada, lo dice ("No encontré información suficiente…").
- En el servidor, `/ai/chat` construye un *system prompt* con reglas estrictas (no inventar
  referencias, admitir información insuficiente, no diagnosticar pacientes reales) y, si el
  usuario lo pide, contexto recuperado por BM25 de sus documentos, devolviendo las fuentes.
  Si el usuario tiene documentos pero ninguno es pertinente, responde que no hay información
  suficiente **sin** llamar al modelo.
- Proveedores intercambiables (`backend/app/ai/providers.py`): Ollama y llama.cpp/vLLM
  (OpenAI-compatible) para IA local y gratuita. **No hay integración con APIs de pago** y la
  configuración rechaza URLs que no sean de tu equipo o tu red local.
- Cuota diaria por usuario (`AI_DAILY_QUOTA`) → estado *Límite de uso* (HTTP 429).

## Backend

| Ruta | Descripción |
|---|---|
| `POST /auth/register`, `/auth/login`, `/auth/refresh`, `GET /auth/me` | Argon2, JWT de acceso + refresh rotativo (reutilización ⇒ revoca todo), límite de intentos |
| `POST /sync/push`, `GET /sync/pull` | Protocolo descrito arriba |
| `GET /ai/status`, `POST /ai/chat`, `POST /ai/generate` | Chat con fuentes; generación de tarjetas, quiz, plan, resumen, mapa conceptual, lista de materiales, preguntas abiertas (validada) |
| `POST/GET/DELETE /documents` | Subida (máx. 25 MB; PDF/DOCX/PPTX/TXT/MD), extracción e indexado |
| `/community/groups…` | Grupos con código de 8 caracteres; docentes/admin crean grupos; publicaciones solo para miembros |
| `GET /health` | Salud |

Modelos: `User, RefreshToken, Record, UserSeq, Document, Chunk, AiUsage, Group, Membership,
Post, AuditLog`. Migraciones con Alembic (`backend/alembic/versions`).

## Estructura de la app

```
app/lib/
  app/          tema (paleta #2563EB…), router (StatefulShellRoute), shell (barra inferior / lateral)
  core/         db, sync, auth (sesión nube + PIN), ai, settings, content (dientes FDI, búsqueda),
                export (PDF/XLSX/CSV), util (semilla, extracción de texto, notificaciones), widgets
  features/     un directorio por módulo (ver docs/MODULES.md)
```

Navegación: en móvil, barra inferior *Inicio · Aprender · Clínica · Mentor IA · Perfil*; en
pantallas ≥ 900 px, barra lateral con accesos rápidos.

## Atlas 3D (`features/atlas3d/`)

Motor 3D propio en Dart, sin paquetes nuevos ni WebGL, para que funcione igual en Android, web y
escritorio y sin conexión:

- **Geometría** (`engine/mesh.dart`): mallas generadas con *lofts* de superelipses, tubos y
  elipsoides. `Mesh.carve` recorta volúmenes (cavidades, accesos, preparaciones) subdividiendo los
  triángulos del borde para que el corte quede limpio.
- **Modelos** (`models/`): `tooth_model.dart` genera cada pieza FDI con las tablas de Wheeler
  (corona, cuello, raíces, conductos, cámara, ligamento, hueso alveolar). `procedures.dart` arma
  los pasos de cada tema a partir de esas piezas.
- **Materiales** (`engine/materials.dart`, `models/tissue_paint.dart`): cada tejido tiene un
  material (difusa envolvente para translucidez, especular Blinn, brillo de borde) y una **pintura
  procedural** por vértice con ruido 3D: gradiente del esmalte, fisuras pigmentadas, dentina
  veteada, hueso trabecular, encía con punteado, metales cepillados. Se calcula una vez y se guarda
  en caché.
- **Render** (`engine/renderer.dart`): proyección en CPU y `Canvas.drawVertices` con orden del
  pintor; tres luces de estudio y sombra de contacto. Usa un plano de corte con recorte
  Sutherland–Hodgman, capas con transparencia y etiquetas en columnas.
- **Realismo**: reflejo de un entorno de estudio con efecto Fresnel (`Surface.reflect`) y
  oclusión ambiental aproximada por concavidad de la malla (`Mesh.cavity`, `shadeCavities`), que
  oscurece fisuras, furcas y surcos; también se aplica a los modelos importados.
- **Modo explorar**: el visor guarda los triángulos dibujados en cada cuadro (`PickBuffer`) para
  saber qué capa se tocó (prefiere la sólida más cercana a la translúcida de delante). Al enfocar
  una capa se animan el encuadre (`Scene3D.layerFrame`), la transparencia del resto, un giro
  suave y una franja de luz; la ficha sale de `models/tissue_info.dart` y la ilustración de
  `tissue_detail.dart` (dibujada con `CustomPainter`, sin imágenes externas).
- **Importación** (`engine/model_import.dart`): STL binario/ASCII, OBJ y glTF 2.0/GLB (búferes
  incrustados, sin Draco). Se procesa en un *isolate* (`compute`), se simplifica por agrupamiento
  en rejilla y se guarda como STL en el almacén local de blobs. Estos documentos no se sincronizan.

## Diseño visual: "liquid glass"

`app/lib/app/glass.dart` define el estilo de vidrio líquido:

- **Fondo** de color suave (degradado + manchas difusas de la paleta HaDa Dent) pintado en
  coordenadas de pantalla: cada página lleva su propio fondo, pero todas coinciden, así que se ve
  como un único fondo fijo, y las transiciones no dejan ver la página anterior.
- **Barra de navegación flotante** (móvil) y **panel lateral** (escritorio) de vidrio esmerilado
  con desenfoque real; el elemento activo se marca con una "lente" de vidrio animada.
- **Tarjetas, campos, chips y pestañas** translúcidos con borde de luz (brillo especular), botones
  en forma de cápsula, hojas inferiores de vidrio.
- Transición de páginas: fundido con leve escala; en iOS/macOS la nativa con gesto de volver
  (`cupertino_ui`, BSD-3).
- **Rendimiento**: el desenfoque (costoso) solo se usa en la barra, el panel lateral y las hojas;
  las tarjetas usan translucidez sin desenfoque para que las listas largas sigan fluidas.
