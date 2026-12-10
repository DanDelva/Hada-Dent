# Reglas permanentes del proyecto HaDa Dent

- **Todo debe ser 100 % gratuito y no generar ningún cobro.** Uso personal: una sola persona.
  - No agregar APIs, servicios en la nube, SDKs ni dependencias de pago (ni "de pago por uso").
  - IA solo local y gratuita (Ollama, llama.cpp, LM Studio). El backend rechaza URLs de IA que no
    sean de localhost/red privada (`backend/app/config.py: is_local_url`); no quitar esa protección.
  - Firebase solo en plan Spark (sin tarjeta). No usar servicios que exijan Blaze (Storage nuevo,
    Functions, etc.).
  - Distribución sin costo: APK directa en Android, web/PWA en iPhone; nada de tiendas de pago.
  - Toda librería nueva debe tener licencia de código abierto verificada y ser gratuita.
- **Local-first**: la app debe funcionar completa sin internet y sin IA; la IA nunca bloquea nada.
- **Privacidad**: datos clínicos anonimizados y solo locales por defecto; sin secretos en el repo.
- Idioma de la interfaz y la documentación: español.
- Verificación antes de dar algo por terminado: `cd app && dart analyze lib test && flutter test`;
  `cd backend && python -m pytest -q`.
- Guía de costos para el usuario: `docs/USO_GRATUITO.md`.
