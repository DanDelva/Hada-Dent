import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';
import '../../core/ai/ai_service.dart';
import '../../core/providers.dart';
import '../../core/settings.dart';
import '../../core/widgets/common.dart';
import '../endolimpro/protocols.dart';
import '../gamification/gamification.dart';
import '../instruments/instruments_logic.dart';
import '../materials/materials_logic.dart';
import '../organizer/organizer_logic.dart';
import '../organizer/organizer_screen.dart';

/// Inicio. Se construye solo con datos locales: nunca espera a la IA ni a la red.
class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(settingsProvider);
    final now = DateTime.now();
    final tasks = (ref.watch(docsProvider(T.task)).value ?? []).map(TaskItem.new).toList();
    final subjects = {for (final d in ref.watch(docsProvider(T.subject)).value ?? []) d.id: SubjectItem(d)};
    final slots = (ref.watch(docsProvider(T.scheduleSlot)).value ?? []).map(SlotItem.new).where((x) => x.weekday == now.weekday).toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
    final pending = sortByUrgency(tasks.where((t) => !t.done).toList());
    final overdue = pending.where((t) => t.overdue(now)).length;
    final warnings = detectOverload(tasks, now: now);
    final cards = ref.watch(docsProvider(T.flashcard)).value ?? [];
    final dueCards = cards.where((c) {
      final d = parseDate(c.data['due']);
      return d == null || !d.isAfter(now);
    }).length;
    final sessions = (ref.watch(docsProvider(T.procedureSession)).value ?? []).where((x) => x.data['finishedAt'] == null).toList();
    final instruments = (ref.watch(docsProvider(T.instrument)).value ?? []).map(Instrument.new).toList();
    final loans = (ref.watch(docsProvider(T.loan)).value ?? []).map(Loan.new).toList();
    final lateLoans = loans.where((l) => l.active && loanSignal(l, now: now) == Signal.red).length;
    final redInstruments = instruments.where((i) => instrumentSignal(i, loans, now: now) == Signal.red).length;
    final materials = (ref.watch(docsProvider(T.material)).value ?? []).map(MaterialItem.new).toList();
    final low = materials.where((m) => m.low || (m.out && m.minStock > 0)).length;
    final purchases = (ref.watch(docsProvider(T.purchase)).value ?? []).map(Purchase.new).toList();
    final spent = spentInMonth(purchases, now);
    final g = ref.watch(gamificationProvider).value;
    final ai = ref.watch(aiProvider);
    final t = Theme.of(context).textTheme;
    final greeting = now.hour < 12 ? 'Buenos días' : (now.hour < 19 ? 'Buenas tardes' : 'Buenas noches');

    final alerts = <Widget>[
      if (overdue > 0) _Alert(Icons.assignment_late_rounded, '$overdue pendiente(s) vencido(s)', HadaColors.red, '/organizer?tab=1'),
      for (final w in warnings) _Alert(Icons.warning_amber_rounded, w, HadaColors.amber, '/organizer'),
      if (lateLoans > 0) _Alert(Icons.handshake_rounded, '$lateLoans préstamo(s) de instrumental vencido(s)', HadaColors.red, '/clinic/instruments'),
      if (redInstruments > 0 && lateLoans == 0)
        _Alert(Icons.construction_rounded, '$redInstruments instrumento(s) dañados, perdidos o con problema', HadaColors.red, '/clinic/instruments'),
      if (low > 0) _Alert(Icons.inventory_2_rounded, '$low material(es) por agotarse', HadaColors.amber, '/clinic/materials'),
      if (s.monthlyBudget > 0 && spent > s.monthlyBudget)
        _Alert(Icons.account_balance_wallet_rounded, 'Presupuesto mensual excedido (${fmtMoney(spent)} de ${fmtMoney(s.monthlyBudget)})', HadaColors.red,
            '/clinic/materials?tab=2'),
    ];

    return Scaffold(
      appBar: AppBar(
        title: Text('HaDa Dent', style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800, color: HadaColors.blue)),
        actions: [
          IconButton(tooltip: 'Buscar', onPressed: () => context.push('/search'), icon: const Icon(Icons.search_rounded)),
          IconButton(tooltip: 'Enfoque', onPressed: () => context.push('/focus'), icon: const Icon(Icons.timer_outlined)),
        ],
      ),
      body: PageBody(children: [
        Text('$greeting${s.userName.isEmpty ? '' : ', ${s.userName.split(' ').first}'}', style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        Text('${weekdaysLong[now.weekday - 1]} ${now.day} de ${monthsLong[now.month - 1]}', style: t.bodyMedium),
        const SizedBox(height: 12),
        InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => context.push('/search'),
          child: InputDecorator(
            decoration: const InputDecoration(prefixIcon: Icon(Icons.search_rounded), hintText: 'Buscar protocolos, dientes, materiales, tareas…'),
            child: Text('Buscar protocolos, dientes, materiales, tareas…', style: t.bodyMedium?.copyWith(color: t.bodySmall?.color)),
          ),
        ),
        const SizedBox(height: 12),
        ResponsiveGrid(minItemWidth: 150, children: [
          StatCard(label: 'Pendientes', value: '${pending.length}', icon: Icons.checklist_rounded, color: overdue > 0 ? HadaColors.red : HadaColors.blue, onTap: () => context.push('/organizer?tab=1')),
          StatCard(label: 'Tarjetas por repasar', value: '$dueCards', icon: Icons.style_rounded, color: HadaColors.amber, onTap: () => context.push('/learn/study/flashcards')),
          StatCard(label: 'Gasto del mes', value: fmtMoney(spent), icon: Icons.payments_rounded, color: HadaColors.green, onTap: () => context.push('/clinic/materials?tab=2')),
          StatCard(
            label: g == null ? 'Nivel' : 'Nivel ${g.level} · racha ${g.streak} d',
            value: g == null ? '—' : '${g.xp} XP',
            icon: Icons.emoji_events_rounded,
            color: HadaColors.violet,
            onTap: () => context.push('/profile/achievements'),
          ),
        ]),
        if (alerts.isNotEmpty) ...[const SectionTitle('Alertas'), ...alerts],
        SectionTitle('Hoy en tu horario', trailing: TextButton(onPressed: () => context.push('/organizer?tab=2'), child: const Text('Horario'))),
        if (slots.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.event_available_rounded),
              title: const Text('Sin clases registradas para hoy'),
              subtitle: const Text('Agrega tus materias y horario en el organizador.'),
              onTap: () => context.push('/organizer?tab=2'),
            ),
          )
        else
          Card(
            child: Column(children: [
              for (final sl in slots)
                ListTile(
                  dense: true,
                  leading: Container(width: 6, height: 32, decoration: BoxDecoration(color: Color(subjects[sl.subjectId]?.color ?? 0xFF2563EB), borderRadius: BorderRadius.circular(4))),
                  title: Text(subjects[sl.subjectId]?.name ?? 'Materia'),
                  subtitle: Text('${sl.start}–${sl.end}${sl.room.isEmpty ? '' : ' · ${sl.room}'}'),
                ),
            ]),
          ),
        SectionTitle('Próximos pendientes', trailing: TextButton(onPressed: () => context.push('/organizer?tab=1'), child: const Text('Ver todo'))),
        if (pending.isEmpty)
          Card(
            child: ListTile(
              leading: const Icon(Icons.add_task_rounded),
              title: const Text('Sin pendientes'),
              subtitle: const Text('Registra tareas, exámenes, entregas y prácticas.'),
              onTap: () => context.push('/organizer?tab=1'),
            ),
          )
        else
          for (final task in pending.take(4)) TaskTile(task: task, subject: subjects[task.subjectId]),
        if (sessions.isNotEmpty) ...[
          const SectionTitle('Continuar procedimiento'),
          for (final x in sessions.take(3))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.play_circle_rounded, color: HadaColors.teal),
                title: Text(protocolById('${x.data['protocolId']}')?.title ?? 'Procedimiento'),
                subtitle: Text('Diente ${x.data['fdi'] ?? '—'} · paso ${toInt(x.data['currentStep']) + 1}'),
                trailing: const Icon(Icons.chevron_right_rounded),
                onTap: () => context.push('/learn/endo/session/${x.id}'),
              ),
            ),
        ],
        const SectionTitle('Accesos rápidos'),
        const ResponsiveGrid(minItemWidth: 260, children: [
          ModuleTile(title: 'ENDOLIMPRO', subtitle: 'Protocolo guiado', icon: Icons.medical_services_rounded, route: '/learn/endo'),
          ModuleTile(title: 'Checklist clínico', subtitle: 'Antes, durante y después', icon: Icons.fact_check_rounded, route: '/clinic/checklists', color: HadaColors.green),
          ModuleTile(title: 'Odontograma', subtitle: 'Nuevo registro', icon: Icons.grid_view_rounded, route: '/clinic/odontogram', color: HadaColors.teal),
          ModuleTile(title: 'Repaso del día', subtitle: 'Flashcards SM-2', icon: Icons.style_rounded, route: '/learn/study/flashcards', color: HadaColors.amber),
        ]),
        const SectionTitle('Mentor HaDa IA'),
        Card(
          child: ListTile(
            leading: Icon(Icons.auto_awesome_rounded, color: ai.status == AiStatus.available ? HadaColors.green : const Color(0xFF94A3B8)),
            title: Text('Estado: ${aiStatusLabel(ai.status)}'),
            subtitle: Text(ai.status == AiStatus.available
                ? 'Pregunta sobre tus apuntes con fuentes citadas.'
                : 'La app funciona completa sin IA. El Mentor ofrece búsqueda local mientras tanto.'),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => context.go('/mentor'),
          ),
        ),
      ]),
    );
  }
}

class _Alert extends StatelessWidget {
  const _Alert(this.icon, this.text, this.color, this.route);
  final IconData icon;
  final String text;
  final Color color;
  final String route;
  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          leading: Icon(icon, color: color),
          title: Text(text),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: () => context.push(route),
        ),
      );
}
