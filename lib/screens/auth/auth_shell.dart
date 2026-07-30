import 'package:flutter/material.dart';

import 'auth_landing_screen.dart';
import 'sign_in_screen.dart';
import 'sign_up_screen.dart';

/// Nested navigator for the signed-out flow so Landing / Sign In / Sign Up
/// can push and pop without fighting [MaterialApp.home].
class AuthShell extends StatelessWidget {
  const AuthShell({super.key});

  static const String landingRoute = '/';
  static const String signInRoute = '/sign-in';
  static const String signUpRoute = '/sign-up';

  @override
  Widget build(BuildContext context) {
    return Navigator(
      initialRoute: landingRoute,
      onGenerateRoute: (settings) {
        switch (settings.name) {
          case signInRoute:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const SignInScreen(),
            );
          case signUpRoute:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const SignUpScreen(),
            );
          case landingRoute:
          default:
            return MaterialPageRoute<void>(
              settings: settings,
              builder: (_) => const AuthLandingScreen(),
            );
        }
      },
    );
  }
}
