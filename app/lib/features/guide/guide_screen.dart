import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/content/user_guide.dart';
import '../../core/widgets/common.dart';

/// Guía de uso: qué hace cada apartado de la app.
class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Guía de uso')),
      body: PageBody(children: [
        Text('Qué hace cada apartado de HaDa Dent y cómo usarlo.', style: t.bodyMedium),
        const SizedBox(height: 8),
        for (final s in userGuide)
          Card(
            clipBehavior: Clip.antiAlias,
            child: ExpansionTile(
              leading: Icon(s.icon),
              title: Text(s.title, style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
              subtitle: Text(s.items.map((i) => i.title).join(' · '), maxLines: 1, overflow: TextOverflow.ellipsis),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final i in s.items)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(i.title, style: t.titleSmall),
                      const SizedBox(height: 2),
                      Text(i.text, style: t.bodyMedium?.copyWith(height: 1.4)),
                    ]),
                  ),
                if (s.route != null)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      onPressed: () => context.go(s.route!),
                      icon: const Icon(Icons.arrow_forward_rounded),
                      label: Text('Ir a ${s.title}'),
                    ),
                  ),
              ],
            ),
          ),
      ]),
    );
  }
}
