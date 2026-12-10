import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/providers.dart';
import '../../core/widgets/common.dart';
import 'gamification.dart';

class AchievementsScreen extends ConsumerWidget {
  const AchievementsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final g = ref.watch(gamificationProvider);
    final events = [...?ref.watch(docsProvider(T.xp)).value]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Logros y progreso')),
      body: g.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (g) => PageBody(children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(child: Text('Nivel ${g.level}', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800))),
                  const SizedBox(width: 8),
                  Flexible(child: Pill('Racha ${g.streak} días', color: HadaColors.amber)),
                ]),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: g.progress.clamp(0, 1), minHeight: 10, borderRadius: BorderRadius.circular(8)),
                const SizedBox(height: 6),
                Text('${g.xp} XP · faltan ${g.levelEnd - g.xp} XP para el nivel ${g.level + 1}', style: t.bodySmall),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          const DisclaimerBanner('La XP premia la constancia, la exactitud y completar los checklists de seguridad, nunca la velocidad.'),
          const SectionTitle('Logros'),
          ResponsiveGrid(minItemWidth: 240, children: [
            for (final b in g.badges)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: (b.unlocked ? HadaColors.amber : const Color(0xFF94A3B8)).withValues(alpha: 0.18),
                    child: Icon(b.unlocked ? Icons.emoji_events_rounded : Icons.lock_outline_rounded, color: b.unlocked ? HadaColors.amber : const Color(0xFF94A3B8)),
                  ),
                  title: Text(b.title, style: TextStyle(fontWeight: FontWeight.w700, color: b.unlocked ? null : const Color(0xFF94A3B8))),
                  subtitle: Text(b.description),
                ),
              ),
          ]),
          const SectionTitle('Actividad reciente'),
          if (events.isEmpty) const Text('Completa protocolos, checklists, simulaciones y repasos para ganar XP.'),
          for (final e in events.take(30))
            ListTile(
              dense: true,
              leading: const Icon(Icons.bolt_rounded, color: HadaColors.violet),
              title: Text('${e.data['note'] ?? ''}'.isEmpty ? '${e.data['source']}' : '${e.data['note']}'),
              subtitle: Text(fmtDateTime(e.createdAt)),
              trailing: Text('+${e.data['points']} XP', style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
        ]),
      ),
    );
  }
}
