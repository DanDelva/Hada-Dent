# HaDa Dent

Plataforma multiplataforma (Android, iOS, Web, tablet y escritorio) para estudiantes de odontología:
organización académica, aprendizaje guiado (ENDOLIMPRO), simulación preclínica, registros clínicos
académicos anonimizados, inventario de instrumental y materiales, estudio con repetición espaciada,
portafolio, un **Atlas 3D** de anatomía dental y procedimientos (por capas, con cortes e
importación de modelos STL/OBJ/GLB) y un Mentor IA **opcional**.

> **Principio rector: la IA nunca bloquea la app.** Todo se guarda primero en el dispositivo
> (SQLite) y funciona sin conexión y sin IA. La nube (FastAPI propio o Firebase) y la IA son
> complementos que se pueden apagar en cualquier momento.
>
> **Uso personal y 100 % gratuito**: sin APIs de pago, sin tarjeta en Firebase, IA solo local.
> Ver [`docs/USO_GRATUITO.md`](docs/USO_GRATUITO.md).

## Estructura del repositorio

| Carpeta | Contenido |
|---|---|
| `app/` | App Flutter (Material 3, Riverpod, GoRouter, Drift/SQLite, Dio) |
| `backend/` | API FastAPI (auth, sincronización, IA con RAG, documentos, comunidad), Alembic, Docker |
| `firebase/` | Reglas de Firestore y configuración de Hosting (backend alternativo sin servidor) |
| `docs/` | Arquitectura, instalación/despliegue, módulos, seguridad y limitaciones |
| `RESEARCH_OPEN_SOURCE_HADA_DENT.md` | Investigación de repositorios y licencias; evaluación de Firebase |
| `.github/workflows/ci.yml` | CI: análisis, pruebas, build web y APK de depuración, pytest, migraciones en PostgreSQL, imagen Docker |

## Inicio rápido

```bash
# App (requiere Flutter estable)
cd app
flutter pub get
flutter run -d chrome          # o: -d android / -d ios / -d linux / -d windows / -d macos
flutter test

# Backend (opcional)
cd backend
python -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt
python -m pytest -q
uvicorn app.main:app --reload  # http://localhost:8000/docs
```

La app arranca sin backend: el onboarding crea el perfil local y carga contenido educativo inicial.
Para sincronizar entre dispositivos, en **Perfil → Cuenta y sincronización** elige *Servidor HaDa
Dent (FastAPI)* o *Firebase* (con correo y contraseña o **Continuar con Google**). Detalles en
[`docs/INSTALL.md`](docs/INSTALL.md).
La Biblioteca puede importar documentos directamente desde **Google Drive** (solo lectura).
El **Organizador visual** acomoda tus documentos, notas e imágenes en tableros de colores.

## Documentación

- [Guía de uso](docs/GUIA_DE_USO.md): qué hace cada apartado y cómo usarlo (también en la app:
  Perfil → Guía de uso).
- [Uso personal 100 % gratuito](docs/USO_GRATUITO.md): cómo usarla sin ningún cobro.
- [Fuentes anatómicas](docs/FUENTES_ANATOMICAS.md): libros y repositorios de modelos 3D gratuitos,
  sus licencias y cómo importarlos al Atlas 3D.
- [Arquitectura](docs/ARCHITECTURE.md): local-first, motor de sincronización, capa de IA.
- [Instalación y despliegue](docs/INSTALL.md): app, backend con Docker/PostgreSQL, Firebase, IA local.
- [Módulos](docs/MODULES.md): qué hace cada módulo y cómo funciona sin IA.
- [Seguridad y privacidad](docs/SECURITY.md): datos de pacientes, claves, roles, auditoría.
- [Limitaciones conocidas](docs/LIMITATIONS.md): lo que no está implementado o no se verificó.

## Estado verificado

- `flutter test` (86 pruebas): almacenamiento, sincronización (convergencia, conflictos, reintentos,
  paginación), lógica de módulos, Atlas 3D (geometría de las 32 piezas con medidas de Wheeler,
  raíces y conductos, 33 pasos de procedimientos, importación STL/OBJ/GLB, modo explorar), Organizador visual (tableros, bandeja, mover y borrar) y recorrido de **todas las pantallas** sin red ni IA en escritorio
  (1280 px) y móvil (390 px).
- `dart analyze`: sin observaciones.
- `flutter build web --no-web-resources-cdn`: compila; probado en Chromium (onboarding, panel,
  persistencia tras recargar y **funcionamiento sin conexión** gracias a `web/hada_sw.js`).
- Backend: `pytest` (auth, rotación de tokens, sincronización idempotente y conflictos, IA con RAG y
  cuota, documentos, comunidad, tokens de Firebase) y `alembic upgrade head` sobre SQLite.

No verificado en este entorno (sí incluido en CI): APK/IPA, imagen Docker y migraciones sobre
PostgreSQL. Ver [`docs/LIMITATIONS.md`](docs/LIMITATIONS.md).

## Aviso

HaDa Dent es una herramienta **educativa**. No sustituye la supervisión clínica ni el criterio
docente. El contenido de protocolos y bancos de preguntas está marcado como *borrador pendiente de
revisión docente* hasta que tu institución lo valide.
