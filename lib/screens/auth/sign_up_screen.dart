import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'auth_shared.dart';
import 'auth_shell.dart';

class SignUpScreen extends StatefulWidget {
  const SignUpScreen({super.key});

  @override
  State<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends State<SignUpScreen> {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _busy = false;
  String? _error;
  String? _info;

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final emailError = validateEmail(email);
    if (emailError != null) {
      setState(() {
        _error = emailError;
        _info = null;
      });
      return;
    }
    final passwordError = validatePassword(password);
    if (passwordError != null) {
      setState(() {
        _error = passwordError;
        _info = null;
      });
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
      _info = null;
    });
    try {
      // The handle_new_user trigger copies display_name into profiles.
      final name = _nameController.text.trim();
      final response = await Supabase.instance.client.auth.signUp(
        email: email,
        password: password,
        data: name.isEmpty ? null : {'display_name': name},
      );
      // With email confirmation enabled there is no session yet.
      if (response.session == null && mounted) {
        setState(() =>
            _info = 'Check your email to confirm your account, then sign in.');
      }
      // On success with a session the AuthGate stream rebuilds into HomeScreen.
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (_) {
      if (mounted) setState(() => _error = 'Something went wrong. Try again.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
      _info = null;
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
      showBack: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const AuthBrandHeader(
            subtitle: 'Create an account to sync your progress',
          ),
          const SizedBox(height: 28),
          TextField(
            controller: _nameController,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.name],
            decoration: const InputDecoration(
              labelText: 'Display name (optional)',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(
              labelText: 'Email',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _passwordController,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            onSubmitted: (_) => _busy ? null : _submit(),
            decoration: const InputDecoration(
              labelText: 'Password',
              border: OutlineInputBorder(),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            AuthMessageText.error(_error!),
          ],
          if (_info != null) ...[
            const SizedBox(height: 12),
            AuthMessageText.info(_info!),
          ],
          const SizedBox(height: 20),
          AuthPrimaryButton(
            label: 'Create Account',
            busy: _busy,
            onPressed: _submit,
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _busy
                ? null
                : () => Navigator.of(context)
                    .pushReplacementNamed(AuthShell.signInRoute),
            child: const Text(
              'Already have an account? Sign in',
              style: TextStyle(color: Colors.white70),
            ),
          ),
          const SizedBox(height: 16),
          const AuthDivider(),
          const SizedBox(height: 16),
          AuthGoogleButton(busy: _busy, onPressed: _google),
        ],
      ),
    );
  }
}
