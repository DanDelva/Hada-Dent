import 'package:material_ui/material_ui.dart';

import 'glass.dart';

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
  final base = ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    brightness: b,
  );
  // Liquid glass: superficies translúcidas sobre el fondo de color (ver glass.dart).
  final glass = GlassTint.fill(dark);
  final rim = dark
      ? Colors.white.withValues(alpha: 0.12)
      : Colors.white.withValues(alpha: 0.85);
  final solid = dark ? const Color(0xFF131C33) : const Color(0xFFF8FAFF);
  const capsule = StadiumBorder();
  return base.copyWith(
    scaffoldBackgroundColor: Colors.transparent,
    canvasColor: solid,
    appBarTheme: AppBarTheme(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleTextStyle: base.textTheme.titleLarge?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -0.3,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: glass,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: GlassBorder(borderRadius: BorderRadius.circular(22), dark: dark),
    ),
    listTileTheme: const ListTileThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: glass,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: rim),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: scheme.primary, width: 1.6),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        shape: capsule,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      ),
    ),
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(shape: capsule, elevation: 0),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        shape: capsule,
        backgroundColor: glass,
        side: BorderSide(color: rim),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(shape: capsule),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(shape: const CircleBorder()),
    ),
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      shape: capsule,
      elevation: 2,
      highlightElevation: 4,
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: SegmentedButton.styleFrom(
        backgroundColor: glass,
        side: BorderSide(color: rim),
      ),
    ),
    chipTheme: base.chipTheme.copyWith(
      shape: StadiumBorder(side: BorderSide(color: rim)),
      backgroundColor: glass,
      side: BorderSide(color: rim),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: solid.withValues(alpha: 0.96),
      surfaceTintColor: Colors.transparent,
      shape: GlassBorder(borderRadius: BorderRadius.circular(28), dark: dark),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: Colors.transparent,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: solid.withValues(alpha: 0.97),
      surfaceTintColor: Colors.transparent,
      shape: GlassBorder(borderRadius: BorderRadius.circular(18), dark: dark),
    ),
    menuTheme: MenuThemeData(
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(solid.withValues(alpha: 0.97)),
        surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
        shape: WidgetStatePropertyAll(
          GlassBorder(borderRadius: BorderRadius.circular(18), dark: dark),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: dark ? const Color(0xFF1E293B) : HadaColors.navy,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.tab,
      indicator: ShapeDecoration(
        shape: GlassBorder(borderRadius: BorderRadius.circular(20), dark: dark),
        color: dark
            ? Colors.white.withValues(alpha: 0.12)
            : Colors.white.withValues(alpha: 0.85),
      ),
      labelColor: scheme.primary,
      splashBorderRadius: BorderRadius.circular(20),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: glass,
      indicatorColor: scheme.primary.withValues(alpha: 0.14),
      surfaceTintColor: Colors.transparent,
      elevation: 0,
    ),
    dividerTheme: DividerThemeData(
      color: dark
          ? Colors.white.withValues(alpha: 0.08)
          : const Color(0x1A0F172A),
      space: 1,
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: GlassPageTransitionsBuilder(),
        TargetPlatform.fuchsia: GlassPageTransitionsBuilder(),
        TargetPlatform.linux: GlassPageTransitionsBuilder(),
        TargetPlatform.windows: GlassPageTransitionsBuilder(),
        TargetPlatform.iOS: GlassPageTransitionsBuilder(cupertino: true),
        TargetPlatform.macOS: GlassPageTransitionsBuilder(cupertino: true),
      },
    ),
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
