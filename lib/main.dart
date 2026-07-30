import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'data/in_memory_repository.dart';
import 'data/repository.dart';
import 'data/supabase_repository.dart';
import 'screens/auth/auth_shell.dart';
import 'screens/home_screen.dart';
import 'services/gamification_service.dart';
import 'services/goals_service.dart';
import 'services/session_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (kSupabaseEnabled) {
    await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  }

  runApp(const ExerciseRepCounterApp());
}

class ExerciseRepCounterApp extends StatelessWidget {
  const ExerciseRepCounterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return kSupabaseEnabled ? const _AuthGate() : const _OfflineApp();
  }
}

/// The one [MaterialApp] for the app. Kept *below* the service providers so
/// that every pushed route (counter, session detail, profile, ...) can reach
/// them — providers placed inside `home` are invisible to routes, which live
/// under the Navigator.
class _AppShell extends StatelessWidget {
  const _AppShell({required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Exercise Rep Counter',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF18A058),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF090B0F),
        cardTheme: const CardThemeData(
          color: Color(0xFF12161D),
          surfaceTintColor: Colors.transparent,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
        ),
        useMaterial3: true,
      ),
      home: home,
    );
  }
}

/// Offline mode: no backend, data lives in memory for the app's lifetime.
class _OfflineApp extends StatefulWidget {
  const _OfflineApp();

  @override
  State<_OfflineApp> createState() => _OfflineAppState();
}

class _OfflineAppState extends State<_OfflineApp> {
  final DataRepository _repo = InMemoryRepository();

  @override
  Widget build(BuildContext context) {
    return _ProvidedHome(repo: _repo, key: const ValueKey('offline'));
  }
}

/// Signed-out -> [AuthShell]; signed-in -> providers over
/// [SupabaseRepository] + [HomeScreen]. Rebuilds on every auth state change,
/// so services are recreated (and reloaded) per sign-in.
class _AuthGate extends StatelessWidget {
  const _AuthGate();

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;
    return StreamBuilder<AuthState>(
      stream: auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = auth.currentSession;
        if (session == null) {
          return const _AppShell(home: AuthShell());
        }
        return _ProvidedHome(
          repo: SupabaseRepository(Supabase.instance.client),
          // New key per user id -> fresh services when the account changes.
          key: ValueKey('user-${session.user.id}'),
        );
      },
    );
  }
}

/// Wires the three ChangeNotifier services over a repository, triggers their
/// initial load, and shows the app. The providers sit above [_AppShell]'s
/// MaterialApp so pushed routes can read the services too.
class _ProvidedHome extends StatefulWidget {
  const _ProvidedHome({required this.repo, super.key});

  final DataRepository repo;

  @override
  State<_ProvidedHome> createState() => _ProvidedHomeState();
}

class _ProvidedHomeState extends State<_ProvidedHome> {
  late final SessionService _sessions = SessionService(widget.repo);
  late final GamificationService _gamification =
      GamificationService(widget.repo);
  late final GoalsService _goals = GoalsService(widget.repo);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _gamification.load();
      _goals.refresh();
      _sessions.refresh();
    });
  }

  @override
  void dispose() {
    _sessions.dispose();
    _gamification.dispose();
    _goals.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: _sessions),
        ChangeNotifierProvider.value(value: _gamification),
        ChangeNotifierProvider.value(value: _goals),
      ],
      child: const _AppShell(home: HomeScreen()),
    );
  }
}
