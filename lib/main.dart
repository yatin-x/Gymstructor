import 'package:flutter/material.dart';

import 'screens/squat_counter_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SquatRepCounterApp());
}

class SquatRepCounterApp extends StatelessWidget {
  const SquatRepCounterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Squat Rep Counter',
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF18A058),
          brightness: Brightness.dark,
        ),
        useMaterial3: true,
      ),
      home: const SquatCounterScreen(),
    );
  }
}
