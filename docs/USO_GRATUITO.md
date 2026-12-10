# Uso personal 100 % gratuito

HaDa Dent está pensado para **una sola persona** y para que **nunca genere cobros**. Todo lo que
usa es gratuito y de código abierto, o un plan gratuito que **no pide tarjeta**.

## Regla de oro

| ✅ Haz | ❌ No hagas |
|---|---|
| Usa Firebase en el plan **Spark** (gratis, sin tarjeta) | No actives el plan **Blaze** ni vincules una cuenta de facturación en Google Cloud |
| Instala la APK directamente en tu Android | No publiques en Google Play (cuesta USD 25 de registro) |
| En iPhone, usa la versión web ("Agregar a pantalla de inicio") | No pagues el Apple Developer Program |
| Usa IA local (Ollama o llama.cpp en tu computadora) | No conectes APIs de IA de pago (el backend ya las rechaza) |
| Ejecuta el backend, si lo necesitas, en tu propia computadora | No contrates servidores, dominios ni bases de datos en la nube |

## Opción 1 — Solo la app (recomendada, sin configurar nada)

Todo funciona sin internet y sin cuenta: organizador, ENDOLIMPRO, simulación, estudio, odontograma,
expedientes, inventario, materiales, reportes y Mentor con búsqueda local.

- **Respaldo**: Perfil → Ajustes → Copia de seguridad → *Exportar* (archivo JSON). Guárdalo en tu
  Google Drive / correo personal. Para pasar los datos a otro dispositivo, *Importar*.
- **Costo: $0.**

## Opción 2 — Sincronizar tus dispositivos con Firebase (gratis)

Útil si usas la app en el celular y en la computadora.

1. Crea el proyecto en la consola de Firebase **sin** agregar tarjeta (queda en plan Spark).
2. Habilita Authentication → Correo/contraseña y crea Firestore (ver `docs/INSTALL.md`).
3. Publica `firebase/firestore.rules`.
4. En la app: Perfil → Cuenta y sincronización → Firebase.
5. Opcional: **"Continuar con Google"** — habilita el proveedor Google en Authentication (también
   gratis en Spark) y sigue los pasos de `docs/INSTALL.md` ("Inicio de sesión con Google"). En
   Android necesita la firma estable del APK (sección "Firma del APK").

Límites del plan Spark (según la página de precios de Firebase, revisa por si cambian): 50 000
lecturas y 20 000 escrituras de Firestore **por día**, 1 GiB almacenado; Hosting 10 GB de
almacenamiento y 360 MB/día de transferencia. Una persona usa una fracción mínima: la app
sincroniza cada 3 minutos solo los cambios, y las imágenes y PDF no se suben.

**Sin tarjeta no hay forma de que te cobren**: si algún día se alcanzara un límite, el servicio se
pausa hasta el día siguiente y la app sigue funcionando sin conexión con tus datos locales.

> Si Firebase te ofrece "actualizar a Blaze" (por ejemplo para Storage o Functions): **no lo
> hagas**; HaDa Dent no usa esos servicios.

### Traer tus documentos desde Google Drive (gratis)

En la Biblioteca, *Importar → Desde Google Drive* copia tus PDF, Word, PowerPoint y Documentos de
Google a la app (solo lectura; nunca modifica tu Drive). Necesita el Client ID web y habilitar la
"Google Drive API" en tu proyecto, ambas cosas sin costo; pasos en `docs/INSTALL.md`. En Android
también puedes usar *Desde este dispositivo* y elegir Google Drive en el selector de archivos del
sistema, sin configurar nada.

## Opción 3 — Mentor con IA local (gratis, en tu computadora)

Requiere una computadora con ~8 GB de RAM o más. Nada sale de tu equipo.

```bash
# 1. Instala Ollama (https://ollama.com, gratuito) y descarga un modelo:
ollama pull llama3.2

# 2. Backend en modo personal (SQLite, sin Docker ni PostgreSQL):
cd backend
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
cat > .env <<'EOF'
AI_PROVIDER=ollama
OLLAMA_URL=http://localhost:11434
OLLAMA_MODEL=llama3.2
REGISTRATION_CODE=pon-aqui-una-frase-tuya
EOF
uvicorn app.main:app --host 0.0.0.0 --port 8000
```

3. En la app: Perfil → Ajustes → Inteligencia artificial → Servidor = `http://IP-de-tu-PC:8000`
   (desde el celular, ambos en la misma red Wi-Fi). Inicia sesión en *Cuenta* con la opción
   *Servidor HaDa Dent*.

- `REGISTRATION_CODE` evita que otra persona de tu red cree cuentas; tú eres el único usuario y
  administrador.
- El backend **solo acepta** servidores de IA en tu equipo o red local; una URL de internet
  (p. ej. una API de pago) se rechaza al iniciar.
- Cuando la computadora está apagada, la app sigue funcionando y el Mentor usa búsqueda local.

## Instalar la app sin pagar

- **Android**: cada vez que subes cambios a GitHub, el flujo de CI genera el artefacto
  `hada-dent-apk` con `HaDaDent.apk` (pestaña *Actions* → ejecución → *Artifacts*). Descárgalo,
  descomprímelo e instálalo permitiendo "instalar apps desconocidas". También puedes compilarlo en
  tu PC con `flutter build apk --release`.
- **iPhone/iPad**: abre la versión web y usa *Compartir → Agregar a pantalla de inicio*. Funciona
  sin conexión una vez cargada.
- **Versión web gratis en GitHub Pages**: activa una sola vez *Settings → Pages → Source:
  GitHub Actions* en el repositorio. Desde entonces cada cambio se publica solo en
  `https://dandelva.github.io/Hada-Dent/` (flujo `.github/workflows/pages.yml`). Es gratis porque
  el repositorio es público; la página solo contiene la app, tus datos se quedan en tu dispositivo.
  Para usar Google ahí, agrega `https://dandelva.github.io` en los orígenes de JavaScript
  autorizados (ver `docs/INSTALL.md`).
- **Computadora**: `flutter build windows|macos|linux` o la versión web.

## Firma del APK (para que las actualizaciones no borren tus datos)

Android solo instala una versión nueva **encima** de la anterior si ambas están firmadas con la
misma clave. Sin configurar nada, cada compilación de GitHub usa una clave de prueba distinta, y
para actualizar habría que desinstalar (perdiendo los datos locales).

Configúralo una sola vez (gratis):

1. Guarda en un lugar seguro el archivo `hada-dent-release.p12` y su contraseña (se generaron para
   ti; si los pierdes no podrás actualizar sin reinstalar).
2. En GitHub: *Settings → Secrets and variables → Actions → New repository secret*, crea:
   - `HADA_KEYSTORE_BASE64`: el contenido del archivo `hada-dent-release.p12.b64.txt`.
   - `HADA_KEYSTORE_PASSWORD`: la contraseña.
   - `HADA_KEY_ALIAS`: `hadadent`.
3. Desde entonces cada APK sale firmado con tu clave.

Si ya tenías instalada una versión firmada con otra clave: en la app, *Perfil → Ajustes → Copia de
seguridad → Exportar*; desinstala; instala el APK nuevo; *Importar* el respaldo.

**Nunca** subas el `.p12` ni la contraseña al repositorio.

## GitHub

El repositorio es **público**, así que GitHub Actions es gratuito sin límite de minutos en
ejecutores estándar. Si algún día lo haces privado, el plan Free incluye 2 000 minutos al mes y,
mientras no configures un método de pago con límite de gasto mayor a $0, no hay cobros (las
ejecuciones simplemente se detienen). Nunca subas `.env` ni claves: `.gitignore` ya lo impide.
