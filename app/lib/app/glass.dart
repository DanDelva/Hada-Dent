import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

/// Estilo "liquid glass" de HaDa Dent: superficies translúcidas y esmeriladas
/// sobre un fondo de color suave, con un borde de luz (brillo especular).
///
/// Rendimiento: el desenfoque real (BackdropFilter) solo se usa en pocas
/// superficies (barra de navegación, barra lateral, hojas inferiores). Las
/// tarjetas usan relleno translúcido + borde de luz, sin desenfoque, para que
/// las listas largas sigan siendo fluidas en móviles modestos y en la web.

bool _isDark(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark;

/// Pinta el fondo de color de la app en coordenadas de pantalla.
///
/// Cada página dibuja su propio fondo (para que las transiciones no muestren la
/// página anterior), pero como se pinta en coordenadas globales, todas las
/// superficies coinciden y el fondo se percibe como uno solo y fijo.
class GlassBackground extends LeafRenderObjectWidget {
  const GlassBackground({super.key});

  @override
  RenderObject createRenderObject(BuildContext context) =>
      RenderGlassBackground(_isDark(context), MediaQuery.sizeOf(context));

  @override
  void updateRenderObject(
    BuildContext context,
    RenderGlassBackground renderObject,
  ) {
    renderObject
      ..dark = _isDark(context)
      ..screen = MediaQuery.sizeOf(context);
  }
}

class RenderGlassBackground extends RenderBox {
  RenderGlassBackground(this._dark, this._screen);

  bool _dark;
  set dark(bool v) {
    if (v == _dark) return;
    _dark = v;
    markNeedsPaint();
  }

  Size _screen;
  set screen(Size v) {
    if (v == _screen) return;
    _screen = v;
    markNeedsPaint();
  }

  @override
  bool get sizedByParent => true;

  @override
  Size computeDryLayout(BoxConstraints constraints) => constraints.biggest;

  @override
  void paint(PaintingContext context, Offset offset) {
    final canvas = context.canvas;
    final origin = localToGlobal(Offset.zero);
    canvas.save();
    canvas.clipRect(offset & size);
    canvas.translate(offset.dx - origin.dx, offset.dy - origin.dy);
    final screen = _screen.isEmpty ? size : _screen;
    paintGlassWallpaper(canvas, screen, dark: _dark);
    canvas.restore();
  }
}

/// Fondo: degradado base + manchas de color difusas (paleta HaDa Dent).
void paintGlassWallpaper(Canvas canvas, Size s, {required bool dark}) {
  final full = Offset.zero & s;
  canvas.drawRect(
    full,
    Paint()
      ..shader = LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: dark
            ? const [Color(0xFF0A1022), Color(0xFF0F172A), Color(0xFF111433)]
            : const [Color(0xFFEAF1FF), Color(0xFFF3F6FB), Color(0xFFF2EEFF)],
      ).createShader(full),
  );
  final m = s.shortestSide;
  final blobs = dark
      ? const [
          (0.08, 0.05, 0.95, Color(0xFF2563EB), 0.42),
          (0.95, 0.35, 0.80, Color(0xFF0D9488), 0.26),
          (0.15, 0.85, 0.90, Color(0xFF7C3AED), 0.32),
          (0.90, 0.95, 0.60, Color(0xFFDB2777), 0.14),
        ]
      : const [
          (0.05, 0.02, 1.00, Color(0xFF60A5FA), 0.55),
          (1.00, 0.30, 0.85, Color(0xFF34D399), 0.34),
          (0.10, 0.90, 0.95, Color(0xFFA78BFA), 0.42),
          (0.95, 0.98, 0.70, Color(0xFFFBBF24), 0.22),
        ];
  for (final (fx, fy, fr, color, a) in blobs) {
    final c = Offset(s.width * fx, s.height * fy);
    final r = m * fr;
    canvas.drawCircle(
      c,
      r,
      Paint()
        ..shader = RadialGradient(
          colors: [
            color.withValues(alpha: a),
            color.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r)),
    );
  }
}

/// Envuelve una página con el fondo de color (ver [GlassPageTransitionsBuilder]).
class GlassBackdrop extends StatelessWidget {
  const GlassBackdrop({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      const RepaintBoundary(child: GlassBackground()),
      child,
    ],
  );
}

/// Transición de páginas: fundido con leve escala ("líquido"), o la de iOS
/// (con gesto de volver) en Apple. Cada página lleva su propio fondo opaco.
class GlassPageTransitionsBuilder extends PageTransitionsBuilder {
  const GlassPageTransitionsBuilder({this.cupertino = false});
  final bool cupertino;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final page = GlassBackdrop(child: child);
    if (cupertino) {
      return const CupertinoPageTransitionsBuilder().buildTransitions(
        route,
        context,
        animation,
        secondaryAnimation,
        page,
      );
    }
    final curved = CurvedAnimation(
      parent: animation,
      curve: Curves.easeOutCubic,
      reverseCurve: Curves.easeInCubic,
    );
    return FadeTransition(
      opacity: curved,
      child: ScaleTransition(
        scale: Tween<double>(begin: 0.975, end: 1).animate(curved),
        child: page,
      ),
    );
  }
}

/// Colores del vidrio según el tema.
class GlassTint {
  static Color fill(bool dark, {bool strong = false}) => dark
      ? Colors.white.withValues(alpha: strong ? 0.10 : 0.065)
      : Colors.white.withValues(alpha: strong ? 0.72 : 0.58);

  static List<Color> rim(bool dark) => dark
      ? [
          Colors.white.withValues(alpha: 0.32),
          Colors.white.withValues(alpha: 0.06),
          Colors.white.withValues(alpha: 0.16),
        ]
      : [
          Colors.white.withValues(alpha: 1),
          Colors.white.withValues(alpha: 0.45),
          Colors.white.withValues(alpha: 0.85),
        ];

  static Color shadow(bool dark) => dark
      ? Colors.black.withValues(alpha: 0.35)
      : const Color(0xFF1E3A8A).withValues(alpha: 0.10);
}

void _paintRim(Canvas canvas, RRect rrect, bool dark, {double width = 1.2}) {
  final paint = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = width
    ..shader = LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: GlassTint.rim(dark),
      stops: const [0, 0.55, 1],
    ).createShader(rrect.outerRect);
  canvas.drawRRect(rrect.deflate(width / 2), paint);
}

/// Borde de tarjetas con brillo especular (degradado de luz en el contorno).
class GlassBorder extends RoundedRectangleBorder {
  const GlassBorder({
    super.borderRadius = BorderRadius.zero,
    this.dark = false,
  });
  final bool dark;

  @override
  GlassBorder copyWith({
    BorderSide? side,
    BorderRadiusGeometry? borderRadius,
  }) =>
      GlassBorder(borderRadius: borderRadius ?? this.borderRadius, dark: dark);

  @override
  GlassBorder scale(double t) =>
      GlassBorder(borderRadius: borderRadius * t, dark: dark);

  @override
  void paint(Canvas canvas, Rect rect, {TextDirection? textDirection}) {
    _paintRim(canvas, borderRadius.resolve(textDirection).toRRect(rect), dark);
  }

  @override
  bool operator ==(Object other) =>
      other is GlassBorder &&
      other.dark == dark &&
      other.borderRadius == borderRadius;

  @override
  int get hashCode => Object.hash(borderRadius, dark);
}

/// Superficie de vidrio esmerilado con desenfoque real del contenido de atrás.
class Glass extends StatelessWidget {
  const Glass({
    super.key,
    required this.child,
    this.borderRadius = const BorderRadius.all(Radius.circular(26)),
    this.blur = 24,
    this.padding,
    this.strong = false,
    this.shadow = true,
  });
  final Widget child;
  final BorderRadius borderRadius;
  final double blur;
  final EdgeInsetsGeometry? padding;
  final bool strong;
  final bool shadow;

  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final fill = GlassTint.fill(dark, strong: strong);
    Widget body = CustomPaint(
      foregroundPainter: _RimPainter(borderRadius, dark),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              fill,
              fill.withValues(alpha: fill.a * 0.7),
            ],
          ),
        ),
        child: padding == null
            ? child
            : Padding(padding: padding!, child: child),
      ),
    );
    body = ClipRRect(
      borderRadius: borderRadius,
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: blur, sigmaY: blur),
        child: body,
      ),
    );
    if (!shadow) return body;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: [
          BoxShadow(
            color: GlassTint.shadow(dark),
            blurRadius: 30,
            offset: const Offset(0, 12),
          ),
        ],
      ),
      child: body,
    );
  }
}

class _RimPainter extends CustomPainter {
  _RimPainter(this.radius, this.dark);
  final BorderRadius radius;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) =>
      _paintRim(canvas, radius.toRRect(Offset.zero & size), dark, width: 1.3);
  @override
  bool shouldRepaint(_RimPainter old) =>
      old.radius != radius || old.dark != dark;
}

/// "Lente" de vidrio para el elemento seleccionado (más claro y brillante).
class GlassLens extends StatelessWidget {
  const GlassLens({
    super.key,
    this.borderRadius = const BorderRadius.all(Radius.circular(22)),
  });
  final BorderRadius borderRadius;
  @override
  Widget build(BuildContext context) {
    final dark = _isDark(context);
    final primary = Theme.of(context).colorScheme.primary;
    return CustomPaint(
      foregroundPainter: _RimPainter(borderRadius, dark),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: dark
                ? [
                    Colors.white.withValues(alpha: 0.20),
                    primary.withValues(alpha: 0.18),
                  ]
                : [
                    Colors.white.withValues(alpha: 0.95),
                    primary.withValues(alpha: 0.10),
                  ],
          ),
          boxShadow: [
            BoxShadow(
              color: primary.withValues(alpha: dark ? 0.30 : 0.18),
              blurRadius: 16,
              offset: const Offset(0, 4),
            ),
          ],
        ),
      ),
    );
  }
}

/// Barra de navegación flotante de vidrio con lente animada.
class GlassNavBar extends StatelessWidget {
  const GlassNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onSelected,
  });
  final List<GlassNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 0),
        child: Align(
          alignment: Alignment.bottomCenter,
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Glass(
              borderRadius: BorderRadius.circular(32),
              blur: 26,
              child: SizedBox(
                height: 66,
                child: LayoutBuilder(
                  builder: (context, c) {
                    final w = c.maxWidth / items.length;
                    return Stack(
                      children: [
                        AnimatedPositioned(
                          duration: const Duration(milliseconds: 420),
                          curve: Curves.easeOutBack,
                          left: w * selectedIndex + 5,
                          top: 5,
                          bottom: 5,
                          width: w - 10,
                          child: const GlassLens(
                            borderRadius: BorderRadius.all(Radius.circular(27)),
                          ),
                        ),
                        Row(
                          children: [
                            for (var i = 0; i < items.length; i++)
                              Expanded(
                                child: Semantics(
                                  button: true,
                                  selected: i == selectedIndex,
                                  label: items[i].label,
                                  excludeSemantics: true,
                                  child: InkResponse(
                                    onTap: () => onSelected(i),
                                    radius: 34,
                                    highlightShape: BoxShape.circle,
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        AnimatedScale(
                                          scale: i == selectedIndex ? 1.12 : 1,
                                          duration: const Duration(
                                            milliseconds: 300,
                                          ),
                                          curve: Curves.easeOutBack,
                                          child: Icon(
                                            i == selectedIndex
                                                ? items[i].selectedIcon
                                                : items[i].icon,
                                            size: 24,
                                            color: i == selectedIndex
                                                ? scheme.primary
                                                : scheme.onSurface.withValues(
                                                    alpha: 0.72,
                                                  ),
                                          ),
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          items[i].label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: i == selectedIndex
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                            color: i == selectedIndex
                                                ? scheme.primary
                                                : scheme.onSurface.withValues(
                                                    alpha: 0.72,
                                                  ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class GlassNavItem {
  const GlassNavItem(this.label, this.icon, this.selectedIcon);
  final String label;
  final IconData icon;
  final IconData selectedIcon;
}
