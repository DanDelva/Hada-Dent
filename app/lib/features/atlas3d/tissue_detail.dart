import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'models/tissue_info.dart';

/// Ficha a detalle de una capa (modo explorar del Atlas 3D).
class TissueDetailCard extends StatelessWidget {
  const TissueDetailCard({super.key, required this.detail, required this.color, required this.onClose});

  final TissueDetail detail;
  final Color color;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget heading(String s) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(s, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
    );
    Widget bullets(List<String> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final i in items)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 7, right: 8),
                  child: CircleAvatar(radius: 2.5, backgroundColor: scheme.primary),
                ),
                Expanded(child: Text(i, style: t.bodyMedium)),
              ],
            ),
          ),
      ],
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 10, 6, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 8, backgroundColor: color),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(detail.title, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                ),
                IconButton(tooltip: 'Salir del detalle', icon: const Icon(Icons.close_rounded), onPressed: onClose),
              ],
            ),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(detail.summary, style: t.bodyMedium),
                  if (detail.micro != null) ...[
                    const SizedBox(height: 12),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: SizedBox(
                        height: 170,
                        width: double.infinity,
                        child: Semantics(
                          label: 'Ilustración microscópica: ${detail.microCaption}',
                          child: CustomPaint(painter: MicroPainter(detail.micro!)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(detail.microCaption, style: t.bodySmall?.copyWith(fontStyle: FontStyle.italic)),
                  ],
                  if (detail.facts.isNotEmpty) ...[
                    heading('Medidas'),
                    for (final (k, v) in detail.facts)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 2),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(flex: 5, child: Text(k, style: t.bodySmall)),
                            const SizedBox(width: 8),
                            Expanded(
                              flex: 4,
                              child: Text(v, style: t.bodySmall?.copyWith(fontWeight: FontWeight.w700)),
                            ),
                          ],
                        ),
                      ),
                  ],
                  if (detail.composition.isNotEmpty) ...[heading('Composición'), Text(detail.composition, style: t.bodyMedium)],
                  if (detail.histology.isNotEmpty) ...[heading('Histología'), bullets(detail.histology)],
                  if (detail.function.isNotEmpty) ...[heading('Función'), Text(detail.function, style: t.bodyMedium)],
                  if (detail.clinical.isNotEmpty) ...[heading('Relevancia clínica'), bullets(detail.clinical)],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ilustraciones esquemáticas de histología (dibujadas, sin imágenes externas).
class MicroPainter extends CustomPainter {
  MicroPainter(this.kind);
  final MicroKind kind;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(7);
    switch (kind) {
      case MicroKind.enamel:
        _enamel(canvas, size);
      case MicroKind.dentin:
        _dentin(canvas, size);
      case MicroKind.pulp:
        _pulp(canvas, size, rnd);
      case MicroKind.cementum:
        _cementum(canvas, size, rnd);
      case MicroKind.pdl:
        _pdl(canvas, size, rnd);
      case MicroKind.bone:
        _bone(canvas, size, rnd);
      case MicroKind.gingiva:
        _gingiva(canvas, size, rnd);
      case MicroKind.caries:
        _caries(canvas, size);
      case MicroKind.implant:
        _implant(canvas, size, rnd);
    }
  }

  static Paint _fill(int c) => Paint()..color = Color(c);
  static Paint _stroke(int c, double w) => Paint()
    ..color = Color(c)
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round;

  void _label(Canvas canvas, String text, Offset at, {bool right = false}) {
    final tp = TextPainter(
      text: TextSpan(
        text: text,
        style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: 160);
    final o = right ? at - Offset(tp.width + 8, 0) : at;
    canvas.drawRRect(
      RRect.fromRectAndRadius(Rect.fromLTWH(o.dx, o.dy, tp.width + 8, tp.height + 4), const Radius.circular(5)),
      _fill(0xDDFFFFFF),
    );
    tp.paint(canvas, o + const Offset(4, 2));
  }

  void _enamel(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, _fill(0xFFE2D8BF));
    const dx = 26.0, dy = 24.0;
    final head = _fill(0xFFFAF6EA), tail = _fill(0xFFEFE7D2), line = _stroke(0xFFB9AC8C, 1.2);
    for (var r = -1; r * dy < s.height + dy; r++) {
      for (var c = -1; c * dx < s.width + dx; c++) {
        final cx = c * dx + (r.isOdd ? dx / 2 : 0), cy = r * dy;
        final tailPath = Path()
          ..moveTo(cx - 8, cy + 3)
          ..lineTo(cx + 8, cy + 3)
          ..lineTo(cx + 5, cy + 21)
          ..lineTo(cx - 5, cy + 21)
          ..close();
        canvas.drawPath(tailPath, tail);
        canvas.drawPath(tailPath, line);
        canvas.drawCircle(Offset(cx, cy), 9.5, head);
        canvas.drawCircle(Offset(cx, cy), 9.5, line);
      }
    }
    _label(canvas, 'Cabeza del prisma', const Offset(8, 8));
    _label(canvas, 'Cola (interprismático)', Offset(s.width - 8, s.height - 24), right: true);
  }

  void _dentin(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, _fill(0xFFE5C891));
    canvas.drawRect(Rect.fromLTWH(0, 0, s.width, 16), _fill(0xFFF5F1E6));
    canvas.drawRect(Rect.fromLTWH(0, s.height - 34, s.width, 10), _fill(0xFFF0E2C4));
    final halo = _stroke(0xFFF5E6C2, 6), tubule = _stroke(0xFF7B5A2E, 2);
    for (var x = 10.0; x < s.width; x += 16) {
      final p = Path()..moveTo(x, s.height - 30);
      p.cubicTo(x + 9, s.height * 0.6, x - 9, s.height * 0.35, x + 2, 16);
      canvas.drawPath(p, halo);
      canvas.drawPath(p, tubule);
    }
    for (var x = 4.0; x < s.width; x += 16) {
      canvas.drawOval(Rect.fromLTWH(x, s.height - 24, 12, 22), _fill(0xFFC98790));
      canvas.drawCircle(Offset(x + 6, s.height - 10), 3, _fill(0xFF5B2333));
    }
    _label(canvas, 'Unión amelodentinaria', const Offset(8, 20));
    _label(canvas, 'Túbulos', Offset(s.width - 8, s.height * 0.42), right: true);
    _label(canvas, 'Predentina · odontoblastos', Offset(s.width - 8, s.height - 52), right: true);
  }

  void _pulp(Canvas canvas, Size s, math.Random rnd) {
    canvas.drawRect(Offset.zero & s, _fill(0xFFF3C6C8));
    canvas.drawRect(Rect.fromLTWH(0, 0, s.width, 16), _fill(0xFFE5C891));
    canvas.drawRect(Rect.fromLTWH(0, 16, s.width, 5), _fill(0xFFF0E2C4));
    for (var x = 2.0; x < s.width; x += 8) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, 22, 6, 22), const Radius.circular(3)), _fill(0xFFD07D8A));
      canvas.drawCircle(Offset(x + 3, 38), 2, _fill(0xFF5B2333));
    }
    // Zona pobre en células (de Weil) y zona rica en células.
    canvas.drawRect(Rect.fromLTWH(0, 44, s.width, 14), _fill(0xFFF8DCDD));
    for (var i = 0; i < s.width / 3; i++) {
      canvas.drawCircle(Offset(rnd.nextDouble() * s.width, 60 + rnd.nextDouble() * 18), 1.6, _fill(0xFF8E3A4C));
    }
    // Núcleo: vasos y nervios.
    for (var i = 0; i < 6; i++) {
      final c = Offset(20 + rnd.nextDouble() * (s.width - 40), 95 + rnd.nextDouble() * (s.height - 110));
      canvas.drawOval(Rect.fromCenter(center: c, width: 18, height: 12), _stroke(0xFFB3172E, 2.5));
      canvas.drawCircle(c, 2.2, _fill(0xFFB3172E));
    }
    final nerve = _stroke(0xFFE8B931, 2.2);
    for (var k = 0; k < 2; k++) {
      final y = 100.0 + k * 30;
      final p = Path()..moveTo(0, y);
      for (var x = 0.0; x <= s.width; x += 20) {
        p.quadraticBezierTo(x + 10, y + (k.isEven ? 8 : -8), x + 20, y);
      }
      canvas.drawPath(p, nerve);
    }
    _label(canvas, 'Capa odontoblástica', const Offset(8, 24));
    _label(canvas, 'Zona pobre / rica en células', Offset(s.width - 8, 52), right: true);
    _label(canvas, 'Núcleo: vasos y nervios', Offset(8, s.height - 22));
  }

  void _cementum(Canvas canvas, Size s, math.Random rnd) {
    final w = s.width;
    canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.32, s.height), _fill(0xFFE5C891));
    canvas.drawRect(Rect.fromLTWH(w * 0.32, 0, w, s.height), _fill(0xFFF1B9BE));
    // Cemento: delgado arriba (acelular), grueso abajo (celular).
    final cem = Path()
      ..moveTo(w * 0.32, 0)
      ..lineTo(w * 0.4, 0)
      ..lineTo(w * 0.42, s.height * 0.45)
      ..lineTo(w * 0.56, s.height)
      ..lineTo(w * 0.32, s.height)
      ..close();
    canvas.drawPath(cem, _fill(0xFFD9BE86));
    final inc = _stroke(0xFFC2A46B, 1);
    for (var k = 1; k < 4; k++) {
      final p = Path()
        ..moveTo(w * 0.32 + k * 0.02 * w, 0)
        ..lineTo(w * (0.34 + k * 0.02), s.height * 0.45)
        ..lineTo(w * (0.36 + k * 0.045), s.height);
      canvas.drawPath(p, inc);
    }
    for (var i = 0; i < 6; i++) {
      final c = Offset(w * (0.37 + rnd.nextDouble() * 0.12), s.height * (0.62 + rnd.nextDouble() * 0.33));
      canvas.drawOval(Rect.fromCenter(center: c, width: 8, height: 5), _fill(0xFF6B4A2A));
      for (var j = 0; j < 4; j++) {
        final a = rnd.nextDouble() * math.pi * 2;
        canvas.drawLine(c, c + Offset(math.cos(a) * 7, math.sin(a) * 7), _stroke(0xFF6B4A2A, 0.8));
      }
    }
    final fiber = _stroke(0xFFC0566A, 1.6);
    for (var y = 6.0; y < s.height; y += 11) {
      final x0 = y < s.height * 0.45 ? w * 0.38 : w * (0.42 + 0.14 * (y - s.height * 0.45) / (s.height * 0.55)) - 4;
      canvas.drawLine(Offset(x0, y), Offset(w, y - 14), fiber);
    }
    _label(canvas, 'Dentina', const Offset(6, 6));
    _label(canvas, 'Acelular', Offset(w * 0.42, s.height * 0.22));
    _label(canvas, 'Celular (cementocitos)', Offset(6, s.height - 22));
    _label(canvas, 'Fibras de Sharpey', Offset(w - 6, 6), right: true);
  }

  void _pdl(Canvas canvas, Size s, math.Random rnd) {
    final w = s.width;
    canvas.drawRect(Offset.zero & s, _fill(0xFFF1B9BE));
    canvas.drawRect(Rect.fromLTWH(0, 0, w * 0.24, s.height), _fill(0xFFD9BE86));
    canvas.drawRect(Rect.fromLTWH(w * 0.76, 0, w * 0.24, s.height), _fill(0xFFEDE3CC));
    final fiber = _stroke(0xFFC0566A, 2);
    for (var y = 10.0; y < s.height + 30; y += 12) {
      canvas.drawLine(Offset(w * 0.24, y), Offset(w * 0.76, y - 28), fiber);
    }
    for (var i = 0; i < 14; i++) {
      final c = Offset(w * (0.28 + rnd.nextDouble() * 0.44), rnd.nextDouble() * s.height);
      canvas.drawOval(Rect.fromCenter(center: c, width: 9, height: 4), _fill(0xFF5B2333));
    }
    canvas.drawCircle(Offset(w * 0.5, s.height * 0.55), 7, _stroke(0xFFB3172E, 2.5));
    for (var i = 0; i < 10; i++) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(w * (0.8 + rnd.nextDouble() * 0.17), rnd.nextDouble() * s.height), width: 7, height: 4),
        _fill(0xFF8C7B5C),
      );
    }
    _label(canvas, 'Cemento', const Offset(6, 6));
    _label(canvas, 'Fibras oblicuas', Offset(w * 0.33, s.height - 22));
    _label(canvas, 'Hueso', Offset(w - 6, 6), right: true);
  }

  void _bone(Canvas canvas, Size s, math.Random rnd) {
    canvas.drawRect(Offset.zero & s, _fill(0xFFC2584C));
    // Trabéculas.
    final tr = _fill(0xFFEFE5CC);
    for (var i = 0; i < 26; i++) {
      final c = Offset(rnd.nextDouble() * s.width, 50 + rnd.nextDouble() * (s.height - 50));
      final p = Path();
      const k = 7;
      for (var j = 0; j <= k; j++) {
        final a = j / k * math.pi * 2;
        final r = 9 + rnd.nextDouble() * 12;
        final pt = c + Offset(math.cos(a) * r * 1.6, math.sin(a) * r * 0.6);
        j == 0 ? p.moveTo(pt.dx, pt.dy) : p.lineTo(pt.dx, pt.dy);
      }
      canvas.drawPath(p..close(), tr);
      canvas.drawCircle(c, 1.8, _fill(0xFF6E5A3A));
    }
    // Cortical con osteonas.
    canvas.drawRect(Rect.fromLTWH(0, 0, s.width, 44), _fill(0xFFF3EBD6));
    for (var x = 18.0; x < s.width; x += 34) {
      for (var r = 4.0; r <= 14; r += 4) {
        canvas.drawCircle(Offset(x, 22), r, _stroke(0xFFCDBE9A, 1));
      }
      canvas.drawCircle(Offset(x, 22), 2.5, _fill(0xFF9C4A3E));
    }
    _label(canvas, 'Cortical (osteonas)', const Offset(8, 50));
    _label(canvas, 'Trabéculas y médula', Offset(s.width - 8, s.height - 22), right: true);
  }

  void _gingiva(Canvas canvas, Size s, math.Random rnd) {
    canvas.drawRect(Offset.zero & s, _fill(0xFFF6CDCF));
    final epi = Path()
      ..moveTo(0, 0)
      ..lineTo(s.width, 0)
      ..lineTo(s.width, 70);
    for (var x = s.width; x >= 0; x -= 4) {
      epi.lineTo(x, 70 + 26 * math.pow(math.sin(x / 22), 6).toDouble());
    }
    epi.close();
    canvas.drawPath(epi, _fill(0xFFE59AA2));
    canvas.save();
    canvas.clipPath(epi);
    for (var y = 18.0; y < 100; y += 7) {
      for (var x = (y ~/ 7).isOdd ? 4.0 : 0.0; x < s.width; x += 9) {
        canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 7, height: math.max(2.0, 6 - (100 - y) / 25)), _fill(0xFFC46C7A));
      }
    }
    canvas.restore();
    canvas.drawRect(Rect.fromLTWH(0, 0, s.width, 12), _fill(0xFFFBEDEA));
    final fiber = _stroke(0xFFE0A4AA, 1.4);
    for (var y = 112.0; y < s.height; y += 9) {
      final p = Path()..moveTo(0, y);
      for (var x = 0.0; x <= s.width; x += 24) {
        p.quadraticBezierTo(x + 12, y + 5 - rnd.nextDouble() * 10, x + 24, y);
      }
      canvas.drawPath(p, fiber);
    }
    canvas.drawCircle(Offset(s.width * 0.7, s.height - 30), 7, _stroke(0xFFB3172E, 2.4));
    _label(canvas, 'Capa queratinizada', const Offset(8, 14));
    _label(canvas, 'Crestas epiteliales', Offset(s.width - 8, 74), right: true);
    _label(canvas, 'Lámina propia', Offset(8, s.height - 22));
  }

  void _caries(Canvas canvas, Size s) {
    final w = s.width;
    canvas.drawRect(Offset.zero & s, _fill(0xFFE5C891));
    canvas.drawRect(Rect.fromLTWH(0, 0, w, 60), _fill(0xFFF5F1E6));
    final tub = _stroke(0xFFC9A66B, 1);
    for (var x = 8.0; x < w; x += 12) {
      canvas.drawLine(Offset(x, 60), Offset(x, s.height), tub);
    }
    final enamelCone = Path()
      ..moveTo(w * 0.36, 0)
      ..lineTo(w * 0.64, 0)
      ..lineTo(w * 0.53, 60)
      ..lineTo(w * 0.47, 60)
      ..close();
    canvas.drawPath(enamelCone, _fill(0xFFB98A5A));
    final dentinCone = Path()
      ..moveTo(w * 0.28, 60)
      ..lineTo(w * 0.72, 60)
      ..lineTo(w * 0.55, s.height - 12)
      ..lineTo(w * 0.45, s.height - 12)
      ..close();
    canvas.drawPath(dentinCone, _fill(0xFF8A5A33));
    _label(canvas, 'Esmalte: cono con base en la superficie', const Offset(6, 6));
    _label(canvas, 'Dentina: se extiende en la UAD', Offset(6, s.height - 22));
  }

  void _implant(Canvas canvas, Size s, math.Random rnd) {
    final w = s.width;
    canvas.drawRect(Offset.zero & s, _fill(0xFFEDE3CC));
    final ti = Path()..moveTo(0, 0);
    for (var y = 0.0; y <= s.height; y += 20) {
      ti
        ..lineTo(w * 0.32, y)
        ..lineTo(w * 0.42, y + 10);
    }
    ti
      ..lineTo(0, s.height + 10)
      ..close();
    canvas.drawPath(ti, _fill(0xFF9AA3AD));
    canvas.drawPath(ti, _stroke(0xFF6B7480, 1.2));
    for (var i = 0; i < 18; i++) {
      canvas.drawOval(
        Rect.fromCenter(center: Offset(w * (0.5 + rnd.nextDouble() * 0.45), rnd.nextDouble() * s.height), width: 7, height: 4),
        _fill(0xFF8C7B5C),
      );
    }
    _label(canvas, 'Titanio', const Offset(6, 6));
    _label(canvas, 'Hueso en contacto directo (sin ligamento)', Offset(w - 6, s.height - 22), right: true);
  }

  @override
  bool shouldRepaint(covariant MicroPainter old) => old.kind != kind;
}
