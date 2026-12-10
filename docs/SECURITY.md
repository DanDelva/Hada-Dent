# Seguridad y privacidad

## Datos de pacientes
- **Minimización**: los expedientes académicos usan un **código anonimizado aleatorio**; la app no
  pide nombre, documento, dirección ni teléfono del paciente.
- **Consentimiento**: cada expediente registra si existe consentimiento informado firmado según el
  protocolo institucional.
- **Solo en el dispositivo por defecto**: los tipos clínicos (`clinical_record`,
  `record_session`, `odontogram`, `radiograph`) no se sincronizan salvo que el usuario lo active
  explícitamente (con confirmación) en Ajustes.
- **Imágenes** (radiografías, fotos) nunca salen del dispositivo: se guardan como blobs locales.
- **IA**: el Mentor advierte si una pregunta parece contener datos identificables. Los datos de
  pacientes **no se usan para entrenar modelos**; el backend no realiza entrenamiento alguno, solo
  inferencia, y la IA local (Ollama/llama.cpp) mantiene los datos en la infraestructura de la
  institución.
- **Bloqueo con PIN**: hash SHA-256 iterado (20 000 rondas) con sal aleatoria de 16 bytes,
  guardado en el almacenamiento seguro del sistema (Keychain/Keystore); comparación en tiempo
  constante y espera progresiva tras 5 intentos fallidos.

## Claves y secretos
- **Ninguna clave de API en el frontend** y **ninguna API de IA de pago**: el backend solo admite
  IA local (Ollama/llama.cpp) en tu equipo o red; la configuración rechaza URLs de internet.
  Las variables del servidor viven en `backend/.env`, excluido del repositorio (plantilla sin
  valores en `.env.example`).
- Los tokens de sesión de la app se guardan con `flutter_secure_storage`.
- La *Web API key* de Firebase que introduce el usuario identifica el proyecto (no es secreta);
  el acceso está protegido por Firebase Auth y `firebase/firestore.rules`.
- El *Client ID web* de Google tampoco es secreto. Google Drive se usa con permiso de **solo
  lectura** (`drive.readonly`); su token de acceso no se guarda en disco y solo se descargan los
  archivos que el usuario elige. Datos de pacientes: no los guardes en Drive sin anonimizar.
- `.gitignore` excluye `.env`, bases de datos locales, keystores, `google-services.json` y
  `GoogleService-Info.plist`.

## Backend
- Contraseñas con **Argon2**; JWT de acceso de corta duración + refresh **rotativo** (si se
  reutiliza un refresh revocado, se revocan todas las sesiones del usuario).
- Límite de intentos de inicio de sesión y registro (10 cada 5 min por clave).
- `JWT_SECRET` obligatorio (≥ 32 caracteres) en producción.
- **Roles**: estudiante, docente, admin (`require_role`). Solo docentes/admin crean grupos; solo
  miembros leen y publican en un grupo; cada usuario solo ve y borra sus documentos y registros.
- **Auditoría** (`AuditLog`): registro, inicio de sesión, subida/borrado de documentos y acciones
  de comunidad.
- Cabeceras de seguridad (`X-Content-Type-Options`, `X-Frame-Options`, `Referrer-Policy`), CORS
  restringido por configuración, tamaño y tipo de archivo validados en subidas.
- Tokens de Firebase verificados con las claves públicas de Google (RS256, `aud`, `iss`, `exp`);
  una cuenta existente solo se vincula por correo si Firebase marca el correo como verificado.
- **Cifrado**: en tránsito mediante TLS en el proxy inverso (obligatorio en producción). En reposo,
  usa el cifrado de disco/volumen del proveedor para PostgreSQL y sus respaldos.

## Reportar vulnerabilidades
Abre un aviso privado de seguridad en el repositorio en lugar de un issue público.
