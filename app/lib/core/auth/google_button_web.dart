import 'package:google_sign_in_web/web_only.dart' as web;
import 'package:material_ui/material_ui.dart';

/// Botón oficial de Google (obligatorio en web: el navegador solo permite abrir
/// el flujo de Google desde su propio botón).
Widget googleSignInButton({required bool dark}) => SizedBox(
      height: 44,
      child: web.renderButton(
        configuration: web.GSIButtonConfiguration(
          type: web.GSIButtonType.standard,
          theme: dark ? web.GSIButtonTheme.filledBlack : web.GSIButtonTheme.outline,
          size: web.GSIButtonSize.large,
          text: web.GSIButtonText.continueWith,
          shape: web.GSIButtonShape.pill,
          locale: 'es',
        ),
      ),
    );
