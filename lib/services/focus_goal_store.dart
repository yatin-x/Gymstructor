import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists which goal the user is currently focusing on.
abstract class FocusGoalStore {
  Future<int?> getFocusGoalId();
  Future<void> setFocusGoalId(int? id);
}

/// In-memory store for tests.
class MemoryFocusGoalStore implements FocusGoalStore {
  int? _id;

  @override
  Future<int?> getFocusGoalId() async => _id;

  @override
  Future<void> setFocusGoalId(int? id) async {
    _id = id;
  }
}

/// SharedPreferences-backed focus id for device persistence.
///
/// Best-effort: a prefs failure (e.g. MissingPluginException after a hot
/// reload that added the plugin) must never fail the goal operation itself.
class SharedPreferencesFocusGoalStore implements FocusGoalStore {
  static const _key = 'focus_goal_id';

  @override
  Future<int?> getFocusGoalId() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(_key)) return null;
      return prefs.getInt(_key);
    } catch (e) {
      debugPrint('FocusGoalStore read failed: $e');
      return null;
    }
  }

  @override
  Future<void> setFocusGoalId(int? id) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (id == null) {
        await prefs.remove(_key);
      } else {
        await prefs.setInt(_key, id);
      }
    } catch (e) {
      debugPrint('FocusGoalStore write failed: $e');
    }
  }
}
