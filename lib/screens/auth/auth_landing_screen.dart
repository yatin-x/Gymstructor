import 'package:flutter/material.dart';

import 'auth_shared.dart';
import 'auth_shell.dart';

/// Welcome screen: brand, Sign In, Create Account, and Google.
class AuthLandingScreen extends StatefulWidget {
  const AuthLandingScreen({super.key});

  @override
  State<AuthLandingScreen> createState() => _AuthLandingScreenState();
}

class _AuthLandingScreenState extends State<AuthLandingScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final error = await signInWithGoogle();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) {
    return AuthPageScaffold(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthBrandHeader(
            subtitle: 'Track reps, improve form, sync your progress',
          ),
          const SizedBox(height: 40),
          if (_error != null) ...[
            AuthMessageText.error(_error!),
            const SizedBox(height: 16),
          ],
          AuthPrimaryButton(
            label: 'Sign In',
            busy: _busy,
            onPressed: () =>
                Navigator.of(context).pushNamed(AuthShell.signInRoute),
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: Colors.white,
              side: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            onPressed: _busy
                ? null
                : () =>
                    Navigator.of(context).pushNamed(AuthShell.signUpRoute),
            child: const Text('Create Account'),
          ),
          const SizedBox(height: 24),
          const AuthDivider(),
          const SizedBox(height: 24),
          AuthGoogleButton(busy: _busy, onPressed: _google),
        ],
      ),
    );
  }
}
