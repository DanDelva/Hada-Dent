# Instalación y despliegue

## 1. App Flutter

Requisitos: Flutter estable (probado con Flutter 3.50 / Dart 3.14). Para Android, Android SDK +
JDK 17; para iOS/macOS, Xcode.

```bash
cd app
flutter pub get
flutter run -d chrome                     # Web
flutter run -d android                    # Android (emulador o dispositivo)
flutter run -d linux|windows|macos        # Escritorio
flutter test                              # Pruebas
```

### Builds de producción

```bash
# Web autocontenida (CanvasKit empaquetado: funciona sin depender de CDNs externos)
flutter build web --release --no-web-resources-cdn

# Android
flutter build apk --release               # o: flutter build appbundle
# iOS
flutter build ipa
```

Para Android/iOS de producción configura tu propia firma (`key.properties`, keystore) **fuera del
repositorio**; `.gitignore` ya excluye esos archivos.

La web usa SQLite en WebAssembly (`web/sqlite3.wasm`, `web/drift_worker.js`, tomados de las
releases oficiales de `sqlite3.dart` y `drift`). Si actualizas `drift`/`sqlite3`, actualiza también
esos dos archivos con las versiones correspondientes.

### URL del backend

Se configura en la app (**Perfil → Ajustes → Inteligencia artificial → Servidor**) o al compilar:

```bash
flutter build web --dart-define=HADA_API_URL=https://api.tu-dominio.edu
```

La app avisa si la URL no usa HTTPS.

## 2. Backend FastAPI (opcional)

Necesario para: IA/RAG, comunidad y sincronización con servidor propio.

### Desarrollo

```bash
cd backend
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements-dev.txt
python -m pytest -q
uvicorn app.main:app --reload      # http://localhost:8000/docs
```

En desarrollo usa SQLite (`hada.db`) y crea las tablas al iniciar; si no defines `JWT_SECRET`,
genera uno aleatorio (las sesiones se invalidan al reiniciar) y lo advierte en el log.

### Producción con Docker Compose

```bash
cd backend
cp .env.example .env       # completa JWT_SECRET, POSTGRES_PASSWORD, CORS_ORIGINS…
docker compose up -d --build
# IA local con Ollama:
docker compose --profile ai up -d
docker compose exec ollama ollama pull llama3.2
```

- El contenedor ejecuta `alembic upgrade head` antes de iniciar `uvicorn`, con usuario no root.
- Con `ENV=production` la app **exige** `JWT_SECRET` (≥ 32 caracteres) y no crea tablas
  automáticamente (solo migraciones).
- Pon el API detrás de un proxy con TLS (Caddy, Nginx, Traefik) y limita `CORS_ORIGINS` al dominio
  de la app web.
- Respaldos: programa `pg_dump` del volumen `pgdata` (p. ej. diario, con retención y cifrado del
  destino).

### Variables de entorno

| Variable | Uso |
|---|---|
| `ENV` | `development` · `production` · `test` |
| `DATABASE_URL` | p. ej. `postgresql+psycopg://hada:…@db:5432/hada` |
| `JWT_SECRET` | Obligatorio en producción |
| `CORS_ORIGINS` | Orígenes permitidos, separados por coma |
| `REGISTRATION_CODE` | Si se define, el registro exige este código institucional |
| `TEACHER_CODE` | Código que otorga rol docente al registrarse |
| `FIREBASE_PROJECT_ID` | Acepta ID tokens de Firebase Auth de ese proyecto |
| `AI_PROVIDER` | `none` · `ollama` · `openai_compatible` (solo servidores locales) |
| `AI_DAILY_QUOTA` | Consultas de IA por usuario y día |
| `OLLAMA_URL`, `OLLAMA_MODEL` | IA local con Ollama |
| `OPENAI_BASE_URL`, `OPENAI_API_KEY`, `OPENAI_MODEL` | Servidores compatibles (llama.cpp `llama-server`, vLLM, LM Studio) |

El primer usuario registrado se convierte en **administrador**.

### IA local con llama.cpp

```bash
llama-server -m modelo.gguf --port 8080
# .env
AI_PROVIDER=openai_compatible
OPENAI_BASE_URL=http://host.docker.internal:8080/v1
OPENAI_MODEL=modelo
```

## 3. Firebase (alternativa sin servidor para sincronizar)

1. Crea un proyecto en la consola de Firebase.
2. **Authentication → Sign-in method →** habilita *Correo electrónico/contraseña*.
3. **Firestore Database →** crea la base (modo producción).
4. Publica las reglas e (opcional) el hosting web:
   ```bash
   npm i -g firebase-tools
   firebase login
   cd firebase
   firebase use --add            # elige tu proyecto
   firebase deploy --only firestore:rules
   # Web: primero compila la app (cd ../app && flutter build web --release --no-web-resources-cdn)
   firebase deploy --only hosting
   ```
5. En la app: **Perfil → Cuenta y sincronización → Firebase**, introduce el *Project ID* y la
   *Web API key* (Configuración del proyecto → General). La Web API key de Firebase identifica el
   proyecto y no es un secreto; la protección real son las reglas de Firestore y Auth.
6. Para usar también IA/comunidad con la misma cuenta, despliega el backend con
   `FIREBASE_PROJECT_ID=<tu proyecto>`.

### Inicio de sesión con Google (opcional, gratis en Spark)

La app usa el plugin oficial `google_sign_in` (BSD-3) para obtener un *ID token* de Google y lo
intercambia por una sesión de Firebase con la API REST `accounts:signInWithIdp`; no se agrega el
SDK de Firebase ni `google-services.json`. Disponible en **Android** y en la **web/PWA** (iPhone).

1. **Authentication → Sign-in method → Agregar proveedor → Google →** habilitar, elegir el correo
   de asistencia y guardar.
2. En ese mismo proveedor abre *Configuración del SDK web* y copia el **ID de cliente web**
   (termina en `.apps.googleusercontent.com`; no es secreto).
3. En la app: **Perfil → Cuenta y sincronización → Firebase →** *Client ID web de Google*.
   (Alternativa al compilar: `--dart-define=GOOGLE_CLIENT_ID=...`.)
4. **Android** — Google solo acepta APK firmados con una clave registrada:
   - configura la firma estable del APK (ver `docs/USO_GRATUITO.md`, "Firma del APK");
   - en Firebase: *Configuración del proyecto → Tus apps → Agregar app → Android*, paquete
     `com.hadadent.hada_dent` y la huella **SHA-1** de tu clave de firma (con la clave generada
     para este proyecto: `5E:6B:82:3D:68:5E:4D:9F:0E:56:C9:E8:89:2A:28:8B:28:77:5C:96`). No hace
     falta descargar `google-services.json`.
   - Para obtener la huella de otra clave: `keytool -list -v -storetype PKCS12 -keystore tu.p12`.
5. **Web** — en Google Cloud Console (*APIs y servicios → Credenciales*), abre el cliente
   *Web client (auto created by Google Service)* y en **Orígenes de JavaScript autorizados**
   agrega `https://<proyecto>.web.app`, `https://<proyecto>.firebaseapp.com`,
   `https://dandelva.github.io` si usas GitHub Pages (y
   `http://localhost:<puerto>` si pruebas en local). En la web el botón es el oficial de Google.

Si el Client ID pertenece a otro proyecto, agrégalo en el proveedor Google de Firebase en
*Lista de entidades permitidas de ID de cliente de proyectos externos*. Si ya tenías una cuenta con
correo y contraseña usando el mismo Gmail, Firebase la vincula a Google (mismo usuario, mismos
datos).

### Importar documentos desde Google Drive (opcional, gratis)

En **Aprender → Biblioteca → Importar → Desde Google Drive** puedes explorar tu Drive (Mi unidad y
Compartidos conmigo), buscar y copiar documentos a la biblioteca local: PDF, Word, PowerPoint, TXT,
Markdown y CSV; los Documentos de Google se exportan a Word, las Presentaciones a PowerPoint y las
Hojas a CSV. Lo importado queda en el dispositivo y funciona sin conexión; volver a importar un
archivo lo actualiza.

1. Usa el mismo **Client ID web** de "Continuar con Google" (la pantalla de Drive también lo pide
   si falta). En Android hace falta además la app Android con el SHA-1 (paso 4 de arriba).
2. En Google Cloud Console, con el proyecto de tu Firebase: *APIs y servicios → Biblioteca →*
   **Google Drive API → Habilitar**. La API de Drive no tiene costo.
3. *APIs y servicios → Pantalla de consentimiento de OAuth*: si está en modo **Prueba**, agrega tu
   Gmail en *Usuarios de prueba*. Como es una app personal sin verificar, Google mostrará "Google no
   verificó esta app": elige *Avanzado → Ir a HaDa Dent* (es tu propia app).

Privacidad: se pide solo `drive.readonly` (la app no puede modificar ni borrar nada), el token de
acceso vive solo en memoria y únicamente se descargan los archivos que tocas. *Desvincular Google
Drive* (menú ⋮ de la pantalla) revoca el permiso.

No se versiona ningún archivo con credenciales (`google-services.json`, `.env`, keystores).
