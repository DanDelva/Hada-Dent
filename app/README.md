# HaDa Dent — app Flutter

App local-first (Android, iOS, Web, Windows, macOS, Linux). Ver la documentación general en
[`../README.md`](../README.md) y [`../docs/`](../docs/).

```bash
flutter pub get
flutter run -d chrome
flutter test
dart analyze lib test
flutter build web --release --no-web-resources-cdn
```

Código: `lib/app` (tema, rutas, shell), `lib/core` (base local, sincronización, IA, sesión,
contenido, exportación), `lib/features/<módulo>`.

Si cambias el esquema de Drift (`lib/core/db/database.dart`), regenera el código con
`dart run build_runner build`.
