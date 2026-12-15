import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/auth/session.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/sync/sync_service.dart';
import '../../core/widgets/common.dart';
import '../gamification/gamification.dart';

/// Pestaña "Aprender": módulos de formación (todos funcionan sin IA).
class LearnHub extends ConsumerWidget {
  const LearnHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cards = ref.watch(docsProvider(T.flashcard)).value ?? [];
    final now = DateTime.now();
    final due = cards.where((c) {
      final d = parseDate(c.data['due']);
      return d == null || !d.isAfter(now);
    }).length;
    final inProgress = (ref.watch(docsProvider(T.procedureSession)).value ?? []).where((s) => s.data['finishedAt'] == null).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Aprender'), actions: [
        IconButton(tooltip: 'Buscar', onPressed: () => context.push('/search'), icon: const Icon(Icons.search_rounded)),
      ]),
      body: PageBody(children: [
        ResponsiveGrid(minItemWidth: 160, children: [
          StatCard(label: 'Tarjetas para repasar hoy', value: '$due', icon: Icons.style_rounded, onTap: () => context.push('/learn/study/flashcards')),
          StatCard(
              label: 'Procedimientos en curso',
              value: '$inProgress',
              icon: Icons.play_circle_rounded,
              color: HadaColors.teal,
              onTap: () => context.push('/learn/endo')),
        ]),
        const SectionTitle('Módulos'),
        const ResponsiveGrid(children: [
          ModuleTile(title: 'ENDOLIMPRO', subtitle: 'Protocolos endodónticos guiados paso a paso', icon: Icons.medical_services_rounded, route: '/learn/endo', color: HadaColors.blue),
          ModuleTile(title: 'Atlas 3D', subtitle: 'Dientes por capas, cortes y tratamientos paso a paso en 3D', icon: Icons.threed_rotation_rounded, route: '/learn/atlas3d', color: HadaColors.navy),
          ModuleTile(title: 'Anatomía dental', subtitle: 'Dientes FDI permanentes y temporales, raíces y conductos', icon: Icons.view_in_ar_rounded, route: '/learn/anatomy', color: HadaColors.teal),
          ModuleTile(title: 'Simulación preclínica', subtitle: 'Escenarios por nivel con puntaje y retroalimentación', icon: Icons.sports_esports_rounded, route: '/learn/simulations', color: HadaColors.violet),
          ModuleTile(title: 'Estudio inteligente', subtitle: 'Flashcards con repetición espaciada, cuestionarios y notas', icon: Icons.school_rounded, route: '/learn/study', color: HadaColors.amber),
          ModuleTile(title: 'Biblioteca', subtitle: 'Tus PDF y apuntes, disponibles sin conexión', icon: Icons.local_library_rounded, route: '/learn/library', color: HadaColors.pink),
          ModuleTile(title: 'Organizador visual', subtitle: 'Tableros con tus documentos, notas e imágenes', icon: Icons.dashboard_customize_rounded, route: '/learn/boards', color: HadaColors.violet),
          ModuleTile(title: 'Radiología', subtitle: 'Visor, anotaciones y autoevaluación', icon: Icons.blur_on_rounded, route: '/clinic/radiology', color: HadaColors.navy),
          ModuleTile(title: 'Enfoque y ergonomía', subtitle: 'Pomodoro, temporizadores y pausas posturales', icon: Icons.timer_rounded, route: '/focus', color: HadaColors.green),
          ModuleTile(title: 'Calculadoras', subtitle: 'Promedios, calificaciones, presupuestos y unidades', icon: Icons.calculate_rounded, route: '/calculators', color: HadaColors.blue),
        ]),
      ]),
    );
  }
}

/// Pestaña "Clínica": registros académicos, inventario y bioseguridad.
class ClinicHub extends ConsumerWidget {
  const ClinicHub({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(docsProvider(T.clinicalRecord)).value?.length ?? 0;
    final loans = (ref.watch(docsProvider(T.loan)).value ?? []).where((l) => l.data['returnedAt'] == null).length;
    final lowStock = (ref.watch(docsProvider(T.material)).value ?? []).where((m) {
      final min = toDouble(m.data['minStock']);
      return min > 0 && toDouble(m.data['stock']) <= min;
    }).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Clínica')),
      body: PageBody(children: [
        const DisclaimerBanner(
            'Uso académico. Los expedientes usan identificadores anónimos; no registres nombres ni datos que identifiquen al paciente. No sustituye la supervisión clínica.'),
        const SizedBox(height: 12),
        ResponsiveGrid(minItemWidth: 160, children: [
          StatCard(label: 'Expedientes académicos', value: '$records', icon: Icons.folder_shared_rounded, onTap: () => context.push('/clinic/records')),
          StatCard(label: 'Préstamos activos', value: '$loans', icon: Icons.handshake_rounded, color: HadaColors.amber, onTap: () => context.push('/clinic/instruments')),
          StatCard(
              label: 'Materiales con poco stock',
              value: '$lowStock',
              icon: Icons.inventory_2_rounded,
              color: lowStock > 0 ? HadaColors.red : HadaColors.green,
              onTap: () => context.push('/clinic/materials')),
        ]),
        const SectionTitle('Práctica clínica'),
        const ResponsiveGrid(children: [
          ModuleTile(title: 'Odontograma digital', subtitle: 'Registro por superficies con historial y PDF', icon: Icons.grid_view_rounded, route: '/clinic/odontogram'),
          ModuleTile(title: 'Expedientes académicos', subtitle: 'IDs anónimos, consentimiento, sesiones y hallazgos', icon: Icons.folder_shared_rounded, route: '/clinic/records', color: HadaColors.teal),
          ModuleTile(title: 'Checklists clínicos', subtitle: 'Antes, durante y después del procedimiento', icon: Icons.fact_check_rounded, route: '/clinic/checklists', color: HadaColors.green),
          ModuleTile(title: 'Bioseguridad y esterilización', subtitle: 'Guías, bitácora de ciclos e incidentes', icon: Icons.health_and_safety_rounded, route: '/clinic/biosafety', color: HadaColors.red),
          ModuleTile(title: 'Radiología', subtitle: 'Biblioteca de radiografías y anotaciones', icon: Icons.blur_on_rounded, route: '/clinic/radiology', color: HadaColors.navy),
          ModuleTile(title: 'Portafolio profesional', subtitle: 'Evidencias simuladas, preclínicas y clínicas supervisadas', icon: Icons.workspace_premium_rounded, route: '/clinic/portfolio', color: HadaColors.violet),
        ]),
        const SectionTitle('Instrumental y materiales'),
        const ResponsiveGrid(children: [
          ModuleTile(title: 'Inventario de instrumental', subtitle: 'Existencias, préstamos, mantenimiento y alertas', icon: Icons.construction_rounded, route: '/clinic/instruments', color: HadaColors.amber),
          ModuleTile(title: 'Materiales y gastos', subtitle: 'Compras, stock, presupuesto y estadísticas', icon: Icons.inventory_2_rounded, route: '/clinic/materials', color: HadaColors.pink),
          ModuleTile(title: 'Escáner de listas', subtitle: 'Convierte la lista de materiales en una lista editable', icon: Icons.document_scanner_rounded, route: '/clinic/scanner', color: HadaColors.blue),
        ]),
      ]),
    );
  }
}

/// Pestaña "Perfil".
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final g = ref.watch(gamificationProvider).value;
    final session = ref.watch(sessionProvider).value;
    final sync = ref.watch(syncProvider);
    final t = Theme.of(context).textTheme;
    final initials = s.userName.trim().isEmpty
        ? 'HD'
        : s.userName.trim().split(RegExp(r'\s+')).take(2).map((w) => w[0].toUpperCase()).join();
    return Scaffold(
      appBar: AppBar(title: const Text('Perfil')),
      body: PageBody(children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(children: [
              CircleAvatar(radius: 30, backgroundColor: HadaColors.blue, child: Text(initials, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 20))),
              const SizedBox(width: 16),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(s.userName.isEmpty ? 'Estudiante' : s.userName, style: t.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                  Text([s.university, if (s.semester.isNotEmpty) '${s.semester}º semestre', s.role == 'teacher' ? 'Docente' : 'Estudiante']
                      .where((e) => e.isNotEmpty)
                      .join(' · ')),
                  if (g != null) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      Pill('Nivel ${g.level}'),
                      Pill('${g.xp} XP', color: HadaColors.violet),
                      Pill('Racha ${g.streak} d', color: HadaColors.amber),
                    ]),
                  ],
                ]),
              ),
            ]),
          ),
        ),
        const SectionTitle('Cuenta y datos'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.cloud_sync_rounded),
              title: const Text('Cuenta y sincronización'),
              subtitle: Text(switch (s.syncProvider) {
                SyncProvider.none => 'Solo en este dispositivo',
                _ => session == null ? 'Sin sesión' : '${session.email} · ${syncPhaseLabel(sync.phase)}',
              }),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/profile/account'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.settings_rounded),
              title: const Text('Ajustes'),
              subtitle: const Text('Tema, IA, privacidad, PIN y respaldos'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/profile/settings'),
            ),
          ]),
        ),
        const SectionTitle('Progreso'),
        Card(
          child: Column(children: [
            ListTile(
              leading: const Icon(Icons.emoji_events_rounded, color: HadaColors.amber),
              title: const Text('Logros y progreso'),
              subtitle: Text(g == null ? 'Calculando…' : '${g.badges.where((b) => b.unlocked).length} de ${g.badges.length} logros'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/profile/achievements'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.summarize_rounded, color: HadaColors.blue),
              title: const Text('Reportes y exportación'),
              subtitle: const Text('PDF, Excel y CSV de todos los módulos'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/profile/reports'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.menu_book_rounded, color: HadaColors.teal),
              title: const Text('Guía de uso'),
              subtitle: const Text('Qué hace cada apartado de la app'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/profile/guide'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.workspace_premium_rounded, color: HadaColors.violet),
              title: const Text('Portafolio profesional'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => context.push('/clinic/portfolio'),
            ),
          ]),
        ),
        const SectionTitle('Comunidad'),
        Card(
          child: ListTile(
            leading: const Icon(Icons.groups_rounded, color: HadaColors.teal),
            title: const Text('Grupos y comunidad'),
            subtitle: const Text('Grupos de estudio con docentes (requiere servidor HaDa Dent)'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.push('/profile/community'),
          ),
        ),
        const SizedBox(height: 24),
        Center(child: Text('HaDa Dent · herramienta educativa. No sustituye la supervisión clínica.', style: t.bodySmall, textAlign: TextAlign.center)),
      ]),
    );
  }
}

String syncPhaseLabel(SyncPhase p) => switch (p) {
      SyncPhase.disabled => 'Sincronización desactivada',
      SyncPhase.signedOut => 'Sin sesión',
      SyncPhase.idle => 'Sincronizado',
      SyncPhase.syncing => 'Sincronizando…',
      SyncPhase.offline => 'Sin conexión (guardado local)',
      SyncPhase.error => 'Error, se reintentará',
    };
