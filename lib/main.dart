import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'data/in_memory_repository.dart';
import 'data/repository.dart';
import 'screens/home_screen.dart';
import 'services/gamification_service.dart';
import 'services/goals_service.dart';
import 'services/session_service.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  // Offline-first: run against the in-memory repository until Supabase is
  // wired in (P5). The app is fully functional without a backend.
  final DataRepository repo = InMemoryRepository();

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => SessionService(repo)),
        ChangeNotifierProvider(create: (_) => GamificationService(repo)),
        ChangeNotifierProvider(create: (_) => GoalsService(repo)),
      ],
      child: const ExerciseRepCounterApp(),
    ),
  );
}

class ExerciseRepCounterApp extends StatelessWidget {
  const ExerciseRepCounterApp({super.key});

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
      home: const _Bootstrapper(),
    );
  }
}

/// Loads the gamification/goals/session services once on startup, then shows
/// the home screen. (Supabase auth gating replaces this in P5.)
class _Bootstrapper extends StatefulWidget {
  const _Bootstrapper();

  @override
  State<_Bootstrapper> createState() => _BootstrapperState();
}

class _BootstrapperState extends State<_Bootstrapper> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<GamificationService>().load();
      context.read<GoalsService>().refresh();
      context.read<SessionService>().refresh();
    });
  }

  @override
  Widget build(BuildContext context) => const HomeScreen();
}
