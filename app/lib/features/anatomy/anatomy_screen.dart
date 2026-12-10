import 'dart:math' as math;

import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/content/teeth.dart';
import '../../core/widgets/common.dart';

class AnatomyScreen extends StatefulWidget {
  const AnatomyScreen({super.key});
  @override
  State<AnatomyScreen> createState() => _AnatomyScreenState();
}

class _AnatomyScreenState extends State<AnatomyScreen> {
  bool _primary = false;

  @override
  Widget build(BuildContext context) {
    final upper = _primary ? primaryUpperRow : permanentUpperRow;
    final lower = _primary ? primaryLowerRow : permanentLowerRow;
    return Scaffold(
      appBar: AppBar(title: const Text('Anatomía dental')),
      body: PageBody(children: [
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Permanente (32)')),
            ButtonSegment(value: true, label: Text('Temporal (20)')),
          ],
          selected: {_primary},
          onSelectionChanged: (s) => setState(() => _primary = s.first),
        ),
        const SizedBox(height: 12),
        Text('Nomenclatura FDI (ISO 3950). Toca una pieza para ver su anatomía.', style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Column(children: [
                Text('Maxilar', style: Theme.of(context).textTheme.labelSmall),
                _ArchRow(teeth: upper),
                const SizedBox(width: 560, child: Divider(height: 18, thickness: 2)),
                _ArchRow(teeth: lower),
                Text('Mandíbula', style: Theme.of(context).textTheme.labelSmall),
                const SizedBox(height: 4),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('← derecha del paciente', style: Theme.of(context).textTheme.labelSmall),
                  const SizedBox(width: 120),
                  Text('izquierda del paciente →', style: Theme.of(context).textTheme.labelSmall),
                ]),
              ]),
            ),
          ),
        ),
        const SectionTitle('Biblioteca de piezas'),
        for (final t in allTeeth.where((t) => t.primary == _primary))
          ListTile(
            leading: CircleAvatar(child: Text('${t.fdi}', style: const TextStyle(fontSize: 13))),
            title: Text(t.fullName),
            subtitle: Text('${t.roots} · ${t.canals}'),
            onTap: () => context.push('/learn/anatomy/${t.fdi}'),
          ),
        const SectionTitle('Referencias'),
        for (final r in anatomyReferences) Text('• $r', style: Theme.of(context).textTheme.bodySmall),
      ]),
    );
  }
}

class _ArchRow extends StatelessWidget {
  const _ArchRow({required this.teeth});
  final List<int> teeth;
  @override
  Widget build(BuildContext context) {
    final half = teeth.length ~/ 2;
    return Row(mainAxisSize: MainAxisSize.min, children: [
      for (var i = 0; i < teeth.length; i++) ...[
        if (i == half) const SizedBox(width: 10),
        Padding(
          padding: const EdgeInsets.all(2),
          child: Tooltip(
            message: teethByFdi[teeth[i]]!.fullName,
            child: InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: () => context.push('/learn/anatomy/${teeth[i]}'),
              child: Container(
                width: 32,
                height: 42,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: _classColor(teethByFdi[teeth[i]]!.cls).withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: _classColor(teethByFdi[teeth[i]]!.cls).withValues(alpha: 0.5)),
                ),
                child: Text('${teeth[i]}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
              ),
            ),
          ),
        ),
      ],
    ]);
  }
}

Color _classColor(ToothClass c) => switch (c) {
      ToothClass.incisor => HadaColors.blue,
      ToothClass.canine => HadaColors.violet,
      ToothClass.premolar => HadaColors.teal,
      ToothClass.molar => HadaColors.green,
    };

enum ToothView { frontal, lateral, occlusal, section }

String viewLabel(ToothView v) => switch (v) {
      ToothView.frontal => 'Frontal (vestibular)',
      ToothView.lateral => 'Lateral (proximal)',
      ToothView.occlusal => 'Superior (oclusal)',
      ToothView.section => 'Corte interno',
    };

const structures = {
  'enamel': ('Esmalte', 'Tejido más mineralizado del cuerpo; recubre la corona anatómica.'),
  'dentin': ('Dentina', 'Forma el cuerpo del diente; tejido mineralizado con túbulos que rodea la pulpa.'),
  'pulp': ('Pulpa cameral', 'Tejido conectivo con vasos y nervios alojado en la cámara pulpar.'),
  'canals': ('Conductos radiculares', 'Continuación de la cavidad pulpar en las raíces hasta el foramen apical.'),
  'cementum': ('Cemento', 'Tejido mineralizado que recubre la raíz y ancla las fibras del ligamento periodontal.'),
  'apex': ('Ápice', 'Extremo de la raíz donde se encuentra el foramen apical.'),
};

class ToothDetailScreen extends StatefulWidget {
  const ToothDetailScreen({super.key, required this.fdi});
  final int fdi;
  @override
  State<ToothDetailScreen> createState() => _ToothDetailScreenState();
}

class _ToothDetailScreenState extends State<ToothDetailScreen> {
  ToothView _view = ToothView.section;
  String? _selected = 'canals';
  bool _labels = true;
  double _rotation = 0;

  @override
  Widget build(BuildContext context) {
    final t = teethByFdi[widget.fdi];
    if (t == null) return Scaffold(appBar: AppBar(), body: const EmptyState(icon: Icons.error_outline, title: 'Pieza no válida'));
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text('Pieza ${t.fdi}'), actions: [
        if (!t.primary)
          TextButton.icon(
            onPressed: () => context.push('/learn/atlas3d/tooth/${t.fdi}'),
            icon: const Icon(Icons.view_in_ar_rounded),
            label: const Text('Ver en 3D'),
          ),
      ]),
      body: PageBody(children: [
        Text(t.fullName, style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        Text('${t.dentition} · ${t.arch} · cuadrante ${t.quadrant}', style: tt.bodySmall),
        const SizedBox(height: 12),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: SegmentedButton<ToothView>(
            segments: [for (final v in ToothView.values) ButtonSegment(value: v, label: Text(viewLabel(v)))],
            selected: {_view},
            onSelectionChanged: (s) => setState(() => _view = s.first),
          ),
        ),
        const SizedBox(height: 12),
        Card(
          clipBehavior: Clip.antiAlias,
          child: SizedBox(
            height: 360,
            child: InteractiveViewer(
              maxScale: 5,
              minScale: 0.6,
              child: Center(
                child: Transform.rotate(
                  angle: _rotation,
                  child: CustomPaint(
                    size: const Size(240, 330),
                    painter: ToothPainter(info: t, view: _view, selected: _selected, labels: _labels, ink: Theme.of(context).colorScheme.onSurface),
                  ),
                ),
              ),
            ),
          ),
        ),
        Row(children: [
          const Icon(Icons.rotate_right_rounded, size: 18),
          Expanded(
            child: Slider(value: _rotation, min: -math.pi, max: math.pi, onChanged: (v) => setState(() => _rotation = v)),
          ),
          FilterChip(label: const Text('Etiquetas'), selected: _labels, onSelected: (v) => setState(() => _labels = v)),
        ]),
        Text('Pellizca o usa la rueda para hacer zoom; arrastra para desplazar.', style: tt.bodySmall),
        const SectionTitle('Estructuras'),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final s in structures.entries)
            ChoiceChip(label: Text(s.value.$1), selected: _selected == s.key, onSelected: (v) => setState(() => _selected = v ? s.key : null)),
        ]),
        if (_selected != null) Padding(padding: const EdgeInsets.only(top: 8), child: Text(structures[_selected]!.$2)),
        const SectionTitle('Anatomía'),
        _Info('Raíces', t.roots),
        _Info('Conductos', t.canals),
        if (t.avgLengthMm != null)
          _Info('Longitud promedio', '${t.avgLengthMm} mm (corona ${t.crownMm} mm · raíz ${t.rootMm} mm) — valores de referencia'),
        if (t.accessOutline.isNotEmpty) _Info('Forma de apertura', t.accessOutline),
        for (final n in t.notes) _Info('Nota', n),
        const SizedBox(height: 12),
        const DisclaimerBanner('Diagramas esquemáticos con fines educativos; la anatomía real varía. Confirma con radiografías y bibliografía. '
            'Visor 3D: el módulo admite modelos glTF con licencia verificada (ver RESEARCH_OPEN_SOURCE_HADA_DENT.md).'),
      ]),
    );
  }
}

class _Info extends StatelessWidget {
  const _Info(this.k, this.v);
  final String k;
  final String v;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 130, child: Text(k, style: const TextStyle(fontWeight: FontWeight.w600))),
          Expanded(child: Text(v)),
        ]),
      );
}

/// Diagrama paramétrico de una pieza según su clase y vista.
class ToothPainter extends CustomPainter {
  ToothPainter({required this.info, required this.view, required this.selected, required this.labels, required this.ink});
  final ToothInfo info;
  final ToothView view;
  final String? selected;
  final bool labels;
  final Color ink;

  static const enamelC = Color(0xFFF8FAFC);
  static const dentinC = Color(0xFFF1E3C6);
  static const pulpC = Color(0xFFE57373);
  static const cementC = Color(0xFFD8C3A0);
  static const hi = HadaColors.blue;

  int get _rootCount {
    if (info.cls == ToothClass.molar) {
      if (view == ToothView.lateral) return info.upper ? 2 : 1; // proximal: MV + P (sup.) / M (inf.)
      return 2;
    }
    if (info.cls == ToothClass.premolar && info.upper && info.position == 4 && !info.primary) return view == ToothView.lateral ? 2 : 1;
    return 1;
  }

  @override
  void paint(Canvas canvas, Size s) {
    // Los dientes superiores se dibujan con la corona hacia abajo.
    canvas.save();
    if (info.upper && view != ToothView.occlusal) {
      canvas.translate(0, s.height);
      canvas.scale(1, -1);
    }
    if (view == ToothView.occlusal) {
      _occlusal(canvas, s);
    } else {
      _longitudinal(canvas, s);
    }
    canvas.restore();
    if (labels && view != ToothView.occlusal) _labelsFor(canvas, s);
  }

  Paint _fill(Color c, String key) => Paint()..color = selected == key ? Color.lerp(c, hi, 0.55)! : c;
  Paint get _stroke => Paint()
    ..color = ink.withValues(alpha: 0.55)
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5;

  double get _crownW => switch (info.cls) {
        ToothClass.incisor => view == ToothView.lateral ? 0.36 : 0.42,
        ToothClass.canine => 0.44,
        ToothClass.premolar => 0.48,
        ToothClass.molar => 0.70,
      };

  void _longitudinal(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final cw = w * _crownW;
    final cx = w / 2;
    final crownTop = h * 0.04, cej = h * 0.36, apex = h * 0.96;
    final roots = _rootCount;
    // Raíces
    final rootPaths = <Path>[];
    for (var i = 0; i < roots; i++) {
      final span = cw * 0.86;
      final rw = roots == 1 ? cw * 0.62 : span / roots * 0.8;
      final rx = roots == 1 ? cx : cx - span / 2 + span / roots * (i + 0.5);
      final tip = rx + (roots == 1 ? 0 : (i == 0 ? -w * 0.04 : w * 0.04));
      final p = Path()
        ..moveTo(rx - rw / 2, cej)
        ..quadraticBezierTo(rx - rw / 2, (cej + apex) / 2, tip - 3, apex)
        ..quadraticBezierTo(tip, apex + 4, tip + 3, apex)
        ..quadraticBezierTo(rx + rw / 2, (cej + apex) / 2, rx + rw / 2, cej)
        ..close();
      rootPaths.add(p);
      canvas.drawPath(p, _fill(view == ToothView.section ? dentinC : cementC, view == ToothView.section ? 'dentin' : 'cementum'));
      if (view == ToothView.section) {
        canvas.drawPath(
            p,
            Paint()
              ..color = selected == 'cementum' ? hi : cementC
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3);
      }
      canvas.drawPath(p, _stroke);
      if (selected == 'apex') canvas.drawCircle(Offset(tip, apex), 7, Paint()..color = hi.withValues(alpha: 0.5));
    }
    // Corona
    final crown = Path()
      ..moveTo(cx - cw * 0.40, cej)
      ..quadraticBezierTo(cx - cw * 0.56, h * 0.20, cx - cw * 0.46, crownTop + 8)
      ..quadraticBezierTo(cx, crownTop - (info.cls == ToothClass.canine ? 10 : 0), cx + cw * 0.46, crownTop + 8)
      ..quadraticBezierTo(cx + cw * 0.56, h * 0.20, cx + cw * 0.40, cej)
      ..close();
    canvas.drawPath(crown, _fill(enamelC, 'enamel'));
    canvas.drawPath(crown, _stroke);
    if (view != ToothView.section) return;
    // Dentina coronaria
    final dentin = Path()
      ..moveTo(cx - cw * 0.34, cej)
      ..quadraticBezierTo(cx - cw * 0.46, h * 0.21, cx - cw * 0.36, crownTop + 22)
      ..quadraticBezierTo(cx, crownTop + 14, cx + cw * 0.36, crownTop + 22)
      ..quadraticBezierTo(cx + cw * 0.46, h * 0.21, cx + cw * 0.34, cej)
      ..close();
    canvas.drawPath(dentin, _fill(dentinC, 'dentin'));
    // Cámara pulpar
    final chW = cw * (info.cls == ToothClass.molar ? 0.5 : 0.26);
    final chamber = Path()
      ..moveTo(cx - chW / 2, cej + h * 0.02)
      ..lineTo(cx - chW / 2, h * 0.22)
      ..quadraticBezierTo(cx - chW / 4, h * 0.17, cx, h * 0.21)
      ..quadraticBezierTo(cx + chW / 4, h * 0.17, cx + chW / 2, h * 0.22)
      ..lineTo(cx + chW / 2, cej + h * 0.02)
      ..close();
    canvas.drawPath(chamber, _fill(pulpC, 'pulp'));
    // Conductos
    final canalPaint = Paint()
      ..color = selected == 'canals' ? hi : pulpC
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 4;
    for (var i = 0; i < roots; i++) {
      final span = cw * 0.86;
      final rx = roots == 1 ? cx : cx - span / 2 + span / roots * (i + 0.5);
      final tip = rx + (roots == 1 ? 0 : (i == 0 ? -w * 0.04 : w * 0.04));
      final startX = roots == 1 ? cx : cx + (i == 0 ? -chW / 3 : chW / 3);
      final p = Path()
        ..moveTo(startX, cej + h * 0.02)
        ..quadraticBezierTo(rx, (cej + apex) / 2, tip, apex - 4);
      canvas.drawPath(p, canalPaint);
    }
  }

  void _occlusal(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final c = Offset(w / 2, h / 2);
    final r = switch (info.cls) {
      ToothClass.incisor => Rect.fromCenter(center: c, width: w * 0.70, height: h * 0.28),
      ToothClass.canine => Rect.fromCenter(center: c, width: w * 0.60, height: h * 0.40),
      ToothClass.premolar => Rect.fromCenter(center: c, width: w * 0.62, height: h * 0.52),
      ToothClass.molar => Rect.fromCenter(center: c, width: w * 0.84, height: h * 0.64),
    };
    final outline = RRect.fromRectAndRadius(r, Radius.circular(r.shortestSide * 0.4));
    canvas.drawRRect(outline, _fill(enamelC, 'enamel'));
    canvas.drawRRect(outline, _stroke);
    if (info.posterior) {
      final groove = Paint()
        ..color = ink.withValues(alpha: 0.35)
        ..strokeWidth = 1.5;
      canvas.drawLine(Offset(r.left + r.width * 0.2, c.dy), Offset(r.right - r.width * 0.2, c.dy), groove);
      if (info.cls == ToothClass.molar) canvas.drawLine(Offset(c.dx, r.top + r.height * 0.2), Offset(c.dx, r.bottom - r.height * 0.2), groove);
    }
    final tp = TextPainter(
      text: TextSpan(
          text: 'V\n\n\n\n\n${info.upper ? 'P' : 'L'}',
          style: TextStyle(color: ink.withValues(alpha: 0.6), fontWeight: FontWeight.w700)),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout(minWidth: w);
    tp.paint(canvas, Offset(0, r.top - 24));
  }

  void _labelsFor(Canvas canvas, Size s) {
    final up = info.upper;
    double y(double f) => up ? s.height * (1 - f) : s.height * f;
    final items = <(String, double)>[
      ('Corona', 0.18),
      ('Unión cemento-esmalte', 0.36),
      ('Raíz', 0.62),
      ('Ápice', 0.95),
    ];
    for (final (txt, f) in items) {
      final tp = TextPainter(
        text: TextSpan(text: txt, style: TextStyle(fontSize: 10.5, color: ink.withValues(alpha: 0.75))),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: 80);
      tp.paint(canvas, Offset(s.width - tp.width, y(f) - tp.height / 2));
      canvas.drawLine(Offset(s.width - tp.width - 18, y(f)), Offset(s.width - tp.width - 4, y(f)), Paint()..color = ink.withValues(alpha: 0.4));
    }
  }

  @override
  bool shouldRepaint(covariant ToothPainter old) =>
      old.view != view || old.selected != selected || old.labels != labels || old.info.fdi != info.fdi || old.ink != ink;
}
