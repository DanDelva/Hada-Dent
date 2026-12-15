import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../core/settings.dart';
import '../features/anatomy/anatomy_screen.dart';
import '../features/atlas3d/atlas_screen.dart';
import '../features/guide/guide_screen.dart';
import '../features/biosafety/biosafety_screen.dart';
import '../features/calculators/calculators_screen.dart';
import '../features/checklists/checklists_screen.dart';
import '../features/community/community_screen.dart';
import '../features/dashboard/dashboard_screen.dart';
import '../features/endolimpro/endo_screen.dart';
import '../features/endolimpro/guided_procedure_screen.dart';
import '../features/focus/focus_screen.dart';
import '../features/gamification/achievements_screen.dart';
import '../features/hubs/hubs.dart';
import '../features/instruments/instruments_screen.dart';
import '../features/boards/boards_screen.dart';
import '../features/library/drive_screen.dart';
import '../features/library/library_screen.dart';
import '../features/materials/materials_screen.dart';
import '../features/mentor/mentor_screen.dart';
import '../features/odontogram/odontogram_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/organizer/organizer_screen.dart';
import '../features/portfolio/portfolio_screen.dart';
import '../features/radiology/radiology_screen.dart';
import '../features/records/records_screen.dart';
import '../features/reports/reports_screen.dart';
import '../features/scanner/scanner_screen.dart';
import '../features/search/search_screen.dart';
import '../features/settings/account_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/simulations/simulations_screen.dart';
import '../features/study/flashcards_screen.dart';
import '../features/study/quiz_screen.dart';
import '../features/study/study_screen.dart';
import 'shell.dart';

/// Estado de desbloqueo por PIN durante la sesión de la app.
class UnlockNotifier extends Notifier<bool> {
  @override
  bool build() => false;
  void unlock() => state = true;
  void lock() => state = false;
}

final unlockedProvider = NotifierProvider<UnlockNotifier, bool>(UnlockNotifier.new);

/// Si hay PIN configurado (se resuelve al iniciar la app).
final pinEnabledProvider = Provider<bool>((ref) => false);

GoRoute _r(String path, Widget Function(GoRouterState s) b, {List<RouteBase> routes = const []}) =>
    GoRoute(path: path, builder: (c, s) => b(s), routes: routes);

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(settingsProvider.select((s) => s.onboarded), (_, _) => refresh.value++);
  ref.listen(unlockedProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (context, state) {
      final onboarded = ref.read(settingsProvider).onboarded;
      final loc = state.matchedLocation;
      if (!onboarded) return loc == '/welcome' ? null : '/welcome';
      final locked = ref.read(pinEnabledProvider) && !ref.read(unlockedProvider);
      if (locked) return loc == '/lock' ? null : '/lock';
      if (loc == '/welcome' || loc == '/lock') return '/';
      return null;
    },
    routes: [
      _r('/welcome', (_) => const OnboardingScreen()),
      _r('/lock', (_) => const LockScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          StatefulShellBranch(routes: [
            _r('/', (_) => const DashboardScreen(), routes: [
              _r('organizer', (s) => OrganizerScreen(initialTab: int.tryParse(s.uri.queryParameters['tab'] ?? '') ?? 0)),
              _r('search', (s) => SearchScreen(initial: s.uri.queryParameters['q'] ?? '')),
              _r('focus', (_) => const FocusScreen()),
              _r('calculators', (_) => const CalculatorsScreen()),
            ]),
          ]),
          StatefulShellBranch(routes: [
            _r('/learn', (_) => const LearnHub(), routes: [
              _r('endo', (_) => const EndoScreen(), routes: [
                _r('protocol/:pid', (s) => ProtocolScreen(protocolId: s.pathParameters['pid']!)),
                _r('session/:sid', (s) => GuidedProcedureScreen(sessionId: s.pathParameters['sid']!)),
              ]),
              _r('anatomy', (_) => const AnatomyScreen(), routes: [
                _r(':fdi', (s) => ToothDetailScreen(fdi: int.parse(s.pathParameters['fdi']!))),
              ]),
              _r('simulations', (_) => const SimulationsScreen(), routes: [
                _r(':id', (s) => SimulationRunScreen(
                      scenarioId: s.pathParameters['id']!,
                      levelName: s.uri.queryParameters['level'] ?? 'beginner',
                    )),
              ]),
              _r('study', (_) => const StudyScreen(), routes: [
                _r('flashcards', (s) => FlashcardsScreen(deck: s.uri.queryParameters['deck'])),
                _r('quiz', (s) => QuizScreen(
                      topic: s.uri.queryParameters['topic'],
                      exam: s.uri.queryParameters['exam'] == '1',
                    )),
              ]),
              _r('library', (_) => const LibraryScreen(), routes: [_r('drive', (_) => const DriveScreen())]),
              _r('boards', (_) => const VisualBoardScreen()),
              _r('atlas3d', (_) => const AtlasHubScreen(), routes: [
                _r('tooth/:fdi', (s) => ToothAtlasScreen(fdi: int.tryParse(s.pathParameters['fdi']!) ?? 36)),
                _r('topic/:id', (s) => TopicScreen(topicId: s.pathParameters['id']!)),
                _r('model/:id', (s) => ModelViewerScreen(id: s.pathParameters['id']!)),
              ]),
            ]),
          ]),
          StatefulShellBranch(routes: [
            _r('/clinic', (_) => const ClinicHub(), routes: [
              _r('odontogram', (_) => const OdontogramListScreen(), routes: [
                _r(':id', (s) => OdontogramScreen(id: s.pathParameters['id']!)),
              ]),
              _r('records', (_) => const RecordsScreen(), routes: [
                _r(':id', (s) => RecordDetailScreen(id: s.pathParameters['id']!)),
              ]),
              _r('checklists', (_) => const ChecklistsScreen(), routes: [
                _r(':id', (s) => ChecklistRunScreen(id: s.pathParameters['id']!)),
              ]),
              _r('biosafety', (_) => const BiosafetyScreen()),
              _r('radiology', (_) => const RadiologyScreen(), routes: [
                _r(':id', (s) => RadiographScreen(id: s.pathParameters['id']!)),
              ]),
              _r('instruments', (_) => const InstrumentsScreen()),
              _r('materials', (s) => MaterialsScreen(initialTab: int.tryParse(s.uri.queryParameters['tab'] ?? '') ?? 0)),
              _r('scanner', (_) => const ScannerScreen()),
              _r('portfolio', (_) => const PortfolioScreen()),
            ]),
          ]),
          StatefulShellBranch(routes: [_r('/mentor', (_) => const MentorScreen())]),
          StatefulShellBranch(routes: [
            _r('/profile', (_) => const ProfileScreen(), routes: [
              _r('settings', (_) => const SettingsScreen()),
              _r('account', (_) => const AccountScreen()),
              _r('achievements', (_) => const AchievementsScreen()),
              _r('reports', (_) => const ReportsScreen()),
              _r('guide', (_) => const GuideScreen()),
              _r('community', (_) => const CommunityScreen()),
            ]),
          ]),
        ],
      ),
    ],
  );
});
