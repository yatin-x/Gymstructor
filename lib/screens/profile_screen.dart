import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../services/gamification_service.dart';
import '../services/points_engine.dart';

const _accent = Color(0xFF18A058);

/// Account, level progress, and sign-out.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({
    super.key,
    this.embedded = false,
  });

  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final children = <Widget>[
      const _AccountCard(),
      const _ProgressCard(),
      if (kSupabaseEnabled) const _SignOutButton(),
    ];

    if (embedded) {
      return ColoredBox(
        color: const Color(0xFF090B0F),
        child: SafeArea(
          child: ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 104),
            itemBuilder: (context, index) {
              if (index == 0) {
                return const Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profile',
                      style: TextStyle(
                        fontSize: 28,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Account and progress',
                      style: TextStyle(color: Colors.white70),
                    ),
                  ],
                );
              }
              return children[index - 1];
            },
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemCount: children.length + 1,
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        child: ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 104),
          itemBuilder: (context, index) {
            if (index == 0) {
              return Text(
                'Account and progress',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.68)),
              );
            }
            return children[index - 1];
          },
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemCount: children.length + 1,
        ),
      ),
    );
  }
}

class _AccountCard extends StatelessWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context) {
    String title;
    String subtitle;

    if (!kSupabaseEnabled) {
      title = 'Offline mode';
      subtitle = 'Progress stays on this device until you sign in.';
    } else {
      final user = Supabase.instance.client.auth.currentUser;
      final metaName = user?.userMetadata?['display_name'] as String?;
      final name = (metaName != null && metaName.trim().isNotEmpty)
          ? metaName.trim()
          : null;
      title = name ?? user?.email ?? 'Signed in';
      subtitle = name != null
          ? (user?.email ?? 'Synced with your account')
          : 'Synced with your account';
    }

    return _Panel(
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: _accent.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(8),
            ),
            child: const Icon(Icons.person, color: _accent),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _ProgressCard extends StatelessWidget {
  const _ProgressCard();

  @override
  Widget build(BuildContext context) {
    final profile = context.watch<GamificationService>().profile;
    final xp = profile?.xp ?? 0;
    final level = profile?.level ?? 1;
    final into = PointsEngine.xpIntoLevel(xp);
    final span = math.max(1, PointsEngine.xpSpanOfLevel(xp));
    final streak = profile?.currentStreak ?? 0;
    final longest = profile?.longestStreak ?? 0;

    return _Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: _accent.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'L$level',
                  style: const TextStyle(
                    color: _accent,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Level progress',
                      style: TextStyle(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: into / span,
                      minHeight: 8,
                      borderRadius: BorderRadius.circular(8),
                      color: _accent,
                      backgroundColor: Colors.white.withValues(alpha: 0.08),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$xp XP',
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w900),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.local_fire_department,
                  color: Color(0xFFFF6B35), size: 18),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '$streak day streak  |  best $longest',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white70),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SignOutButton extends StatelessWidget {
  const _SignOutButton();

  Future<void> _confirmSignOut(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF12161D),
        title: const Text('Sign out?'),
        content: const Text('Your progress is saved to your account.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: _accent),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      // The AuthGate stream in main.dart rebuilds into AuthShell.
      await Supabase.instance.client.auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: Colors.white70,
          side: BorderSide(color: Colors.white.withValues(alpha: 0.24)),
          padding: const EdgeInsets.symmetric(vertical: 14),
        ),
        onPressed: () => _confirmSignOut(context),
        icon: const Icon(Icons.logout, size: 18),
        label: const Text('Sign Out'),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF12161D),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: child,
    );
  }
}
