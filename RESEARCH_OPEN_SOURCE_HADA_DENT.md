# Investigación de repositorios y tecnologías open source — HaDa Dent

> Fecha de la investigación: 10 de diciembre de 2026.
> Método: consulta directa de las APIs oficiales de **pub.dev** y **PyPI** (versión, fecha de
> publicación, licencia SPDX y restricciones de SDK obtenidas en vivo), documentación oficial de
> Firebase y búsqueda web. El acceso directo a `github.com`/`api.github.com` estaba bloqueado por la red
> del entorno de desarrollo, así que **las licencias de repositorios que no publican en pub.dev/PyPI
> están marcadas como "a verificar"** y no se integran como código hasta confirmarlas.

## 1. Criterios y clasificación

Cada componente se clasificó como:

| Clase | Significado |
|---|---|
| **OSS** | Open source gratuito (licencia OSI). Se puede integrar. |
| **OSS-SA** | Open source con *share-alike* (GPL / CC BY-SA). Solo se usa como dato/activo separado o no se usa. |
| **NC** | Licencia no comercial (CC BY-NC…). Solo uso educativo interno, nunca empaquetado. |
| **Freemium** | Servicio gratuito con cuota. Opcional, nunca obligatorio. |
| **Comercial** | De pago. Descartado como dependencia obligatoria. |

Se evaluó: licencia, mantenimiento (fecha del último release), compatibilidad (SDK Dart ≥ 3.12 /
Python ≥ 3.11), documentación, calidad (pub points), seguridad, dependencias, costo, integración y
utilidad real.

## 2. Frontend Flutter (verificado en pub.dev, 10/12/2026)

SDK elegido: **Flutter 3.50.2 stable / Dart 3.14.2** (release 05/12/2026).

| Paquete | Versión | Último release | Licencia | Pub points | Uso en HaDa Dent | Decisión |
|---|---|---|---|---|---|---|
| flutter_riverpod | 3.5.0 | 2026-11-06 | MIT | 140 | Gestión de estado | ✅ Integrado |
| go_router | 18.2.0 | 2026-12-07 | BSD-3 | — | Navegación declarativa, shell móvil/escritorio | ✅ Integrado |
| drift (+ drift_flutter 0.3.1) | 2.36.0 | 2026-12-09 | MIT | 160 | SQLite local, base del modelo *local-first* | ✅ Integrado |
| sqlite3_flutter_libs | 0.6.0+eol | 2026-02-15 | MIT | — | **EOL**: reemplazado por los *build hooks* de `sqlite3` que usa `drift_flutter` | ❌ No usar |
| dio | 5.11.1 | 2026-09-04 | MIT | 160 | Cliente HTTP con timeouts/cancelación (IA, sync) | ✅ Integrado |
| flutter_secure_storage | 11.2.0 | 2026-09-16 | BSD-3 | — | Tokens de sesión cifrados (Keychain/Keystore) | ✅ Integrado |
| google_sign_in (+ google_sign_in_web) | 7.2.0 / 1.1.3 | — | BSD-3 (Flutter Authors) | — | "Continuar con Google" → Firebase Auth por REST (gratis en Spark) | ✅ Integrado |
| fl_chart | 1.3.2 | 2026-11-27 | MIT | 150 | Estadísticas de gastos, estudio, simulaciones | ✅ Integrado |
| pdf / printing | 3.13.1 / 5.15.1 | 2026-09-19 | Apache-2.0 | 160 | Reportes PDF | ✅ Integrado |
| excel | 4.0.6 | **2024-08-20** | MIT | 115 | Exportación XLSX | ⚠️ Sin releases en 2 años. Se integra con prueba propia; alternativa: CSV |
| csv | 8.0.2 | 2026-12-06 | MIT | — | Exportación CSV | ✅ Integrado |
| uuid | 4.7.0 | 2026-12-09 | MIT | — | IDs v4 únicos para sincronización sin colisiones | ✅ Integrado |
| intl | 0.20.3 | 2026-06-25 | BSD-3 | — | Fechas/moneda en español | ✅ Integrado |
| table_calendar | 3.3.0 | 2026-10-01 | Apache-2.0 | 150 | Calendario académico | ✅ Integrado |
| flutter_local_notifications | 23.0.4 | 2026-11-23 | BSD-3 | 150 | Recordatorios (tareas, préstamos, descansos) | ✅ Integrado (móvil/escritorio) |
| file_picker | 13.6.1 | 2026-12-09 | MIT | — | Importar documentos/imágenes | ✅ Integrado |
| image_picker | 1.2.4 | 2026-10-06 | Apache-2.0 | — | Fotos de instrumental y listas | ✅ Integrado |
| google_mlkit_text_recognition | 1.0.3 | 2026-11-13 | MIT (plugin) | 150 | OCR on-device del escáner de materiales | ✅ Integrado **solo Android/iOS**; el modelo ML Kit es gratuito pero propietario de Google. En web/escritorio el escáner usa entrada de texto pegado |
| model_viewer_plus | 1.10.0 | 2025-11-26 | Apache-2.0 | 150 | Visor 3D glTF (`<model-viewer>` de Google, Apache-2.0) | ❌ No necesario: el Atlas 3D usa un motor propio en Dart (sin WebView ni dependencias) que ya importa STL/OBJ/GLB. Ver `docs/FUENTES_ANATOMICAS.md` |
| photo_view | 0.15.0 | 2024-04-17 | MIT | 150 | Zoom de radiografías | ⚠️ Sin mantenimiento reciente → se usa `InteractiveViewer` nativo de Flutter (sin dependencia) |
| connectivity_plus | 7.3.2 | 2026-10-01 | BSD-3 | — | Detección de red para la cola de sync | ✅ Integrado |
| shared_preferences | 2.5.6 | 2026-10-05 | BSD-3 | — | Preferencias no sensibles | ✅ Integrado |
| share_plus | 13.3.1 | 2026-10-01 | BSD-3 | — | Compartir reportes | ✅ Integrado |
| freezed | 4.0.3 | 2026-10-17 | MIT | — | Modelos inmutables | ❌ No necesario: Drift ya genera clases de datos inmutables con `copyWith` |
| syncfusion_flutter_pdfviewer | 35.2.17 | 2026-12-08 | **Comercial (Syncfusion Community License)** | 140 | Visor PDF | ❌ Descartado (licencia comercial) |
| flutter_animate | 4.5.2 | 2024-11-25 | BSD-3 | 150 | Microinteracciones | ❌ Se usan animaciones implícitas nativas |
| firebase_core / firebase_auth / cloud_firestore | 5.2.0 / 7.1.0 / 7.2.0 | 2026-11-16 | BSD-3 | 150 | Backend Firebase | 🟡 **No** se usan los plugins nativos: se usa la API REST de Firebase (ver §6) para soportar también Linux/Windows y no requerir `flutterfire configure` |

## 3. Backend Python (verificado en PyPI, 10/12/2026)

| Paquete | Versión | Fecha | Licencia | Uso | Decisión |
|---|---|---|---|---|---|
| fastapi | 0.166.0 | 2026-12-09 | MIT | API | ✅ |
| uvicorn | 0.56.0 | 2026-12-07 | BSD-3 | Servidor ASGI | ✅ |
| sqlalchemy | 2.1.10 | 2026-12-04 | MIT | ORM | ✅ |
| alembic | 1.20.1 | 2026-10-22 | MIT | Migraciones | ✅ |
| pydantic / pydantic-settings | 2.14.4 / 2.16.4 | 2026-11/12 | MIT | Validación y configuración por variables de entorno | ✅ |
| psycopg | 3.3.10 | 2026-12-08 | **LGPL-3.0** | Driver PostgreSQL | ✅ (LGPL usado como librería dinámica, sin modificar: compatible) |
| pgvector | 0.5.1 | 2026-10-09 | MIT | Búsqueda vectorial en PostgreSQL (RAG) | 🟡 Opcional (activable con embeddings) |
| pyjwt | 2.15.1 | 2026-09-28 | MIT | JWT propio + verificación de ID tokens de Firebase | ✅ |
| argon2-cffi | 25.1.0 | 2025-06-03 | MIT | Hash de contraseñas (Argon2id) | ✅ |
| httpx | 0.29.0 | 2026-11-26 | BSD-3 | Cliente a proveedores de IA con timeout | ✅ |
| pypdf | 7.3.1 | 2026-12-08 | BSD-3 | Extracción de texto PDF | ✅ |
| python-docx | 1.2.0 | 2025-06-16 | MIT | Extracción DOCX | ✅ |
| python-pptx | 1.0.2 | 2024-08-07 | MIT | Extracción PPTX | ✅ (estable, formato maduro) |
| firebase-admin | 7.8.0 | 2026-11-12 | Apache-2.0 | Admin SDK | ❌ No necesario: la verificación del ID token se hace con PyJWT + certificados públicos de Google |
| slowapi | 0.1.10 | 2026-06-13 | MIT | Rate limiting | ❌ Se implementó un limitador propio en memoria (sin dependencia) |
| pytest | 9.2.0 | 2026-10-27 | MIT | Pruebas | ✅ |

## 4. Odontología, anatomía y radiología

| Proyecto | URL | Licencia | Estado | Ventajas | Riesgos | Decisión |
|---|---|---|---|---|---|---|
| react-odontogram (biomathcode) | https://github.com/biomathcode/react-odontogram | MIT (según README) | Activo | FDI/Universal/Palmer, SVG | Es React, no Flutter | 📚 Referencia de diseño. El odontograma de HaDa Dent es un `CustomPainter` propio (5 superficies por pieza, FDI, temporal/permanente) |
| tooth (paquete R, CRAN) | https://cran.r-project.org/web/packages/tooth/ | MIT | Activo | Validación de notación FDI | R | 📚 Referencia para validar la numeración FDI |
| jquery-odontogram (Adhiana46) | github.com/Adhiana46 | **a verificar** | — | — | Licencia no confirmada | ❌ No integrado |
| Módulos odontograma de Odoo | apps.odoo.com | OPL-1 (propietaria) | — | — | Propietario | ❌ Descartado |
| Dental Scope | github.com/Yoosseph/dental-scope | **a verificar** | Reciente | Explorador 3D de un diente con pulpa y conductos | Licencia/código no verificados | 🟡 Candidato de referencia |
| BodyParts3D (DBCLS) | https://lifesciencedb.jp/bp3d/ | CC BY-SA 2.1 JP | Estable | Mallas anatómicas reales | *Share-alike*: los .glb derivados deben publicarse bajo CC BY-SA con atribución | 🟡 Fuente recomendada para los .glb del módulo 3D (como **activo separado** con atribución) |
| Z-Anatomy | https://www.z-anatomy.com | CC BY-SA 4.0 | Activo | Atlas completo, exportable a glTF | *Share-alike* | 🟡 Igual que BodyParts3D |
| ProsthoObjects3D (Zenodo) | https://zenodo.org/records/18488594 | **a verificar** | 2026 | STL de escaneos intraorales | Licencia no confirmada; datos de pacientes | ❌ No integrado |
| Modelos de CGTrader | cgtrader.com | Royalty-free comercial | — | — | No es licencia abierta | ❌ Descartado |
| DENTEX (panorámicas) | https://github.com/ibrahimethemhamamci/DENTEX | Datos **CC BY-NC-SA 4.0** (código MIT) | 2023 | 1005 panorámicas anotadas en FDI | No comercial; estudios reportan falsos positivos/negativos en etiquetas | 🟡 Solo para uso académico interno; **no** se empaqueta. La biblioteca de radiología trabaja con imágenes que el usuario/docente importa |
| dwv (DICOM Web Viewer) | github.com/ivmartel/dwv | **a verificar** (posible GPL-3.0) | Activo | Visor DICOM web | Copyleft probable | ❌ No integrado hasta confirmar |
| Cornerstone3D / OHIF | github.com/cornerstonejs | MIT (no verificado en vivo) | Activo | Estándar de facto en visores DICOM web | JS, pesado para móvil | 🟡 Opción futura para DICOM real vía WebView |

**Conclusión §4:** no existe un repositorio open source maduro y con licencia verificada que resuelva
odontograma + endodoncia + simulación en Flutter. Se desarrollaron como código propio (MIT del
proyecto), usando los anteriores como referencia.

## 5. Inteligencia artificial

| Proyecto | Licencia | Tipo | Integración |
|---|---|---|---|
| Ollama (https://ollama.com) | MIT | OSS, local | ✅ Proveedor `ollama` del backend (perfil opcional de Docker Compose) |
| llama.cpp (https://github.com/ggml-org/llama.cpp) | MIT | OSS, local | ✅ Cubierto por el proveedor `openai_compatible` (`llama-server` expone API compatible) |
| Modelos GGUF (p. ej. Qwen, Llama, Gemma) | Varía por modelo (Apache-2.0, licencias comunitarias) | — | ⚠️ Verificar la licencia del modelo elegido; no se empaqueta ninguno |
| API Anthropic / OpenAI / otros | Comercial con cuota | Freemium/Comercial | ❌ Descartado: el proyecto es de uso personal y debe ser 100 % gratuito. Solo IA local (Ollama / llama.cpp) |
| pgvector | PostgreSQL License | OSS | 🟡 Opcional para embeddings |
| BM25 (implementación propia) | MIT del proyecto | OSS | ✅ Recuperación por defecto del RAG: funciona **sin** modelo de embeddings ni GPU |
| ONNX Runtime | MIT | OSS | 🟡 Futuro: embeddings on-device |
| Tesseract OCR | Apache-2.0 | OSS | 🟡 Alternativa servidor al OCR de ML Kit |

## 6. Evaluación de Firebase como backend (solicitada por el usuario)

### Estado de los planes (fuentes oficiales de Firebase)
- **Spark (gratis):** Authentication y Cloud Firestore con cuota diaria de **50.000 lecturas,
  20.000 escrituras, 20.000 borrados, 1 GiB almacenado** y 10 GiB de salida/mes; una sola base
  gratuita por proyecto. Cuotas reinician a medianoche hora del Pacífico.
- **Cloud Storage for Firebase exige el plan Blaze**: desde el **3 de febrero de 2026** los proyectos
  Spark perdieron lectura/escritura del bucket por defecto (errores 402/403).
- **Cloud Functions** también exige Blaze.

### Comparativa

| Criterio | Firebase (Spark) | FastAPI + PostgreSQL propio |
|---|---|---|
| Costo inicial | 0 € | 0 € en local; requiere hosting para producción |
| Autenticación | Excelente (email, Google, recuperación de contraseña) | Propia (Argon2 + JWT) |
| Sincronización de datos | Firestore, reglas por usuario | Endpoint `/sync` propio con LWW y deduplicación |
| Archivos (fotos, PDF, radiografías) | ❌ Requiere Blaze | ✅ Almacenamiento propio (disco/S3 compatible) |
| IA con claves seguras | ❌ Functions requiere Blaze; las claves no pueden ir en la app | ✅ Proxy de IA en el backend |
| RAG / documentos | ❌ | ✅ |
| Comunidad (grupos, roles) | Posible con reglas complejas | ✅ |
| Funciona en Linux/Windows | Plugins nativos no; **API REST sí** | ✅ |
| Datos clínicos | Requiere evaluar cumplimiento de la institución | Control total de residencia de datos |

### Decisión: arquitectura híbrida y conectable
1. **El dispositivo (SQLite/Drift) es la fuente de verdad.** Todo funciona sin backend.
2. **Firebase (tu proyecto) se integra como backend de sincronización e identidad opcional** mediante
   la **API REST** (Identity Toolkit + Firestore REST), lo que:
   - no requiere plugins nativos ni `google-services.json`;
   - funciona en Android, iOS, Web, Linux, Windows y macOS;
   - solo necesita el `apiKey` web (no es secreto) y el `projectId`, ingresados en *Ajustes → Sincronización*
     o por `--dart-define`.
   - Los datos se guardan en `users/{uid}/records/{entity_id}`, protegidos por `firebase/firestore.rules`
     (cada usuario solo accede a su ruta).
3. **FastAPI** sigue siendo necesario para: proxy de IA (claves de API seguras), RAG sobre documentos,
   comunidad y archivos. **Acepta ID tokens de Firebase** (verificados con los certificados públicos de
   Google), así que el estudiante usa una sola cuenta.
4. Con Spark se mantiene costo 0: no se usa Storage ni Functions. Las fotos/radiografías quedan locales
   (o en el backend FastAPI).
5. **Datos de pacientes:** los expedientes académicos se sincronizan **solo** con identificadores
   anonimizados; la sincronización de expedientes está desactivada por defecto.

## 7. Riesgos y pendientes de verificación
- Confirmar licencias marcadas "a verificar" antes de cualquier integración de código.
- Los modelos 3D CC BY-SA requieren atribución visible y redistribución bajo la misma licencia.
- Los protocolos educativos incluidos son **borradores** con referencias bibliográficas reales y
  estado "pendiente de revisión docente"; no sustituyen la supervisión clínica.
- `excel` sin mantenimiento reciente: si falla en una futura versión de Dart, se conserva CSV/PDF.

## 8. Fuentes
- pub.dev API (`/api/packages/<nombre>` y `/score`), consultada el 10/12/2026.
- PyPI JSON API (`/pypi/<nombre>/json`), consultada el 10/12/2026.
- Firebase — FAQ cambios de Cloud Storage: https://firebase.google.com/docs/storage/faqs-storage-changes-announced-sept-2024
- Firebase — Planes de precios: https://firebase.google.com/docs/projects/billing/firebase-pricing-plans y https://firebase.google.com/pricing
- Firestore pricing: https://cloud.google.com/firestore/pricing
- DENTEX: https://github.com/ibrahimethemhamamci/DENTEX · https://huggingface.co/datasets/ibrahimhamamci/DENTEX · https://arxiv.org/pdf/2305.19112
- react-odontogram: https://awesome.ecosyste.ms/projects/github.com%2Fbiomathcode%2Freact-odontogram
- tooth (CRAN): https://cran.r-project.org/web/packages/tooth/readme/README.html
- Dental Scope: https://zeli.app/story/49886535
- ProsthoObjects3D: https://zenodo.org/records/18488594
