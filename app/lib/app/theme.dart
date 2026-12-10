import 'package:material_ui/material_ui.dart';

/// Sistema visual HaDa Dent.
abstract final class HadaColors {
  static const blue = Color(0xFF2563EB);
  static const navy = Color(0xFF0F172A);
  static const white = Color(0xFFFFFFFF);
  static const slate = Color(0xFFF1F5F9);
  static const green = Color(0xFF10B981);
  static const amber = Color(0xFFF59E0B);
  static const red = Color(0xFFEF4444);
  static const violet = Color(0xFF7C3AED);
  static const teal = Color(0xFF0D9488);
  static const pink = Color(0xFFDB2777);
}

ThemeData buildTheme(Brightness b) {
  final dark = b == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: HadaColors.blue,
    brightness: b,
    primary: dark ? const Color(0xFF60A5FA) : HadaColors.blue,
    surface: dark ? HadaColors.navy : HadaColors.white,
    error: HadaColors.red,
  );
  final base = ThemeData(useMaterial3: true, colorScheme: scheme, brightness: b);
  final bg = dark ? const Color(0xFF0B1120) : HadaColors.slate;
  return base.copyWith(
    scaffoldBackgroundColor: bg,
    appBarTheme: AppBarTheme(
      backgroundColor: bg,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700, color: scheme.onSurface),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: dark ? const Color(0xFF111A2E) : HadaColors.white,
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: dark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF111A2E) : HadaColors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: dark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0)),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10))),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: dark ? const Color(0xFF0F172A) : HadaColors.white,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    dividerTheme: DividerThemeData(color: dark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0), space: 1),
    pageTransitionsTheme: const PageTransitionsTheme(builders: {
      TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
      TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
    }),
  );
}

/// Semáforo de estado (disponible / próximo / vencido).
enum Signal { green, amber, red, neutral }

Color signalColor(Signal s) => switch (s) {
      Signal.green => HadaColors.green,
      Signal.amber => HadaColors.amber,
      Signal.red => HadaColors.red,
      Signal.neutral => const Color(0xFF94A3B8),
    };
