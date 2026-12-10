import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/sync/sync_service.dart';
import 'theme.dart';

class _Dest {
  const _Dest(this.label, this.icon, this.selected);
  final String label;
  final IconData icon;
  final IconData selected;
}

const _dests = [
  _Dest('Inicio', Icons.home_outlined, Icons.home_rounded),
  _Dest('Aprender', Icons.school_outlined, Icons.school_rounded),
  _Dest('Clínica', Icons.medical_services_outlined, Icons.medical_services_rounded),
  _Dest('Mentor IA', Icons.auto_awesome_outlined, Icons.auto_awesome),
  _Dest('Perfil', Icons.person_outline_rounded, Icons.person_rounded),
];

/// Accesos directos del sidebar de escritorio.
const _quick = [
  ('Organizador', Icons.event_note_rounded, '/organizer'),
  ('ENDOLIMPRO', Icons.healing_rounded, '/learn/endo'),
  ('Odontograma', Icons.grid_view_rounded, '/clinic/odontogram'),
  ('Instrumental', Icons.handyman_rounded, '/clinic/instruments'),
  ('Materiales y gastos', Icons.inventory_2_rounded, '/clinic/materials'),
  ('Estudio', Icons.style_rounded, '/learn/study'),
  ('Buscar', Icons.search_rounded, '/search'),
];

class AppShell extends ConsumerWidget {
  const AppShell({super.key, required this.shell});
  final StatefulNavigationShell shell;

  void _go(int i) => shell.goBranch(i, initialLocation: i == shell.currentIndex);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    if (!wide) {
      return Scaffold(
        body: shell,
        bottomNavigationBar: NavigationBar(
          selectedIndex: shell.currentIndex,
          onDestinationSelected: _go,
          labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
          destinations: [
            for (final d in _dests) NavigationDestination(icon: Icon(d.icon), selectedIcon: Icon(d.selected), label: d.label),
          ],
        ),
      );
    }
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: Row(children: [
        Container(
          width: 248,
          decoration: BoxDecoration(
            color: Theme.of(context).navigationBarTheme.backgroundColor,
            border: Border(right: BorderSide(color: Theme.of(context).dividerTheme.color!)),
          ),
          child: SafeArea(
            child: ListView(padding: const EdgeInsets.all(14), children: [
              Row(children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: HadaColors.blue, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(Icons.health_and_safety_rounded, color: Colors.white, size: 22),
                ),
                const SizedBox(width: 10),
                Text('HaDa Dent', style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
              ]),
              const SizedBox(height: 20),
              for (var i = 0; i < _dests.length; i++)
                _SideItem(
                  icon: i == shell.currentIndex ? _dests[i].selected : _dests[i].icon,
                  label: _dests[i].label,
                  selected: i == shell.currentIndex,
                  onTap: () => _go(i),
                ),
              const Padding(padding: EdgeInsets.fromLTRB(10, 18, 10, 6), child: Text('ACCESOS RÁPIDOS', style: TextStyle(fontSize: 11, letterSpacing: 1.1))),
              for (final q in _quick)
                _SideItem(icon: q.$2, label: q.$1, selected: false, onTap: () => context.go(q.$3), dense: true),
              const SizedBox(height: 16),
              const _SyncBadge(),
            ]),
          ),
        ),
        Expanded(child: ColoredBox(color: scheme.surface.withValues(alpha: 0), child: shell)),
      ]),
    );
  }
}

class _SideItem extends StatelessWidget {
  const _SideItem({required this.icon, required this.label, required this.selected, required this.onTap, this.dense = false});
  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Material(
        color: selected ? scheme.primary.withValues(alpha: 0.12) : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: dense ? 8 : 11),
            child: Row(children: [
              Icon(icon, size: dense ? 18 : 22, color: selected ? scheme.primary : null),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: TextStyle(fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: selected ? scheme.primary : null)),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

class _SyncBadge extends ConsumerWidget {
  const _SyncBadge();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(syncProvider);
    final pending = ref.watch(pendingSyncCountProvider).value ?? 0;
    final (txt, color) = switch (s.phase) {
      SyncPhase.disabled => ('Solo en este dispositivo', HadaColors.green),
      SyncPhase.signedOut => ('Sync: inicia sesión', HadaColors.amber),
      SyncPhase.idle => (pending == 0 ? 'Sincronizado' : '$pending cambios pendientes', HadaColors.green),
      SyncPhase.syncing => ('Sincronizando…', HadaColors.blue),
      SyncPhase.offline => ('Sin conexión ($pending pendientes)', HadaColors.amber),
      SyncPhase.error => ('Sync con error ($pending pendientes)', HadaColors.red),
    };
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => context.go('/profile/account'),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Row(children: [
          Icon(Icons.cloud_sync_rounded, size: 18, color: color),
          const SizedBox(width: 8),
          Expanded(child: Text(txt, style: Theme.of(context).textTheme.bodySmall)),
        ]),
      ),
    );
  }
}
