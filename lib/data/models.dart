import '../logic/exercise_type.dart';
import '../logic/form_checker.dart';
import '../ml/angle_calculator.dart';

/// A single completed rep captured at the rep boundary in the live counter.
///
/// Built from values already computed in the camera hot path (`features` and
/// `formFeedback`), so constructing one is O(1) field copies with no angle
/// recomputation. Not persisted row-per-rep; aggregated by `FormScore` into a
/// per-set summary.
class RepSnapshot {
  const RepSnapshot({
    required this.primaryAngle,
    required this.symmetry,
    required this.isGood,
    required this.timestamp,
  });

  /// The exercise's primary joint angle at the rep boundary, in degrees.
  final double primaryAngle;

  /// The relevant left/right symmetry value for the exercise, in degrees.
  final double symmetry;

  /// Whether `FormChecker` judged this rep as good form.
  final bool isGood;

  final DateTime timestamp;

  factory RepSnapshot.fromFeatures(
    ExerciseType exercise,
    PoseFeatures features,
    FormFeedback feedback,
  ) {
    final double primaryAngle;
    final double symmetry;
    switch (exercise) {
      case ExerciseType.squat:
        primaryAngle = features.avgKneeAngle;
        symmetry = features.kneeSymmetry;
      case ExerciseType.pushup:
        primaryAngle = features.avgElbowAngle;
        symmetry = features.elbowSymmetry;
      case ExerciseType.deadlift:
        primaryAngle = features.avgHipAngle;
        symmetry = features.hipSymmetry;
    }
    return RepSnapshot(
      primaryAngle: primaryAngle,
      symmetry: symmetry,
      isGood: feedback.isGood,
      timestamp: DateTime.now(),
    );
  }
}

class Profile {
  const Profile({
    required this.id,
    this.displayName,
    this.xp = 0,
    this.level = 1,
    this.currentStreak = 0,
    this.longestStreak = 0,
    this.lastActiveDate,
  });

  final String id;
  final String? displayName;
  final int xp;
  final int level;
  final int currentStreak;
  final int longestStreak;
  final DateTime? lastActiveDate;

  Profile copyWith({
    String? displayName,
    int? xp,
    int? level,
    int? currentStreak,
    int? longestStreak,
    DateTime? lastActiveDate,
  }) {
    return Profile(
      id: id,
      displayName: displayName ?? this.displayName,
      xp: xp ?? this.xp,
      level: level ?? this.level,
      currentStreak: currentStreak ?? this.currentStreak,
      longestStreak: longestStreak ?? this.longestStreak,
      lastActiveDate: lastActiveDate ?? this.lastActiveDate,
    );
  }

  factory Profile.fromMap(Map<String, dynamic> map) {
    return Profile(
      id: map['id'] as String,
      displayName: map['display_name'] as String?,
      xp: (map['xp'] as num?)?.toInt() ?? 0,
      level: (map['level'] as num?)?.toInt() ?? 1,
      currentStreak: (map['current_streak'] as num?)?.toInt() ?? 0,
      longestStreak: (map['longest_streak'] as num?)?.toInt() ?? 0,
      lastActiveDate: map['last_active_date'] == null
          ? null
          : DateTime.parse(map['last_active_date'] as String),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'display_name': displayName,
      'xp': xp,
      'level': level,
      'current_streak': currentStreak,
      'longest_streak': longestStreak,
      'last_active_date': lastActiveDate == null
          ? null
          : _dateOnly(lastActiveDate!).toIso8601String().substring(0, 10),
    };
  }
}

class WorkoutSession {
  const WorkoutSession({
    this.id,
    required this.exercise,
    required this.reps,
    required this.goodReps,
    required this.formScore,
    this.avgPrimaryAngle,
    this.depthVariance,
    this.avgTempoSeconds,
    this.avgSymmetry,
    this.durationSeconds = 0,
    this.pointsEarned = 0,
    required this.startedAt,
    required this.endedAt,
  });

  final int? id;
  final ExerciseType exercise;
  final int reps;
  final int goodReps;
  final double formScore;
  final double? avgPrimaryAngle;
  final double? depthVariance;
  final double? avgTempoSeconds;
  final double? avgSymmetry;
  final int durationSeconds;
  final int pointsEarned;
  final DateTime startedAt;
  final DateTime endedAt;

  WorkoutSession copyWith({int? id, int? pointsEarned}) {
    return WorkoutSession(
      id: id ?? this.id,
      exercise: exercise,
      reps: reps,
      goodReps: goodReps,
      formScore: formScore,
      avgPrimaryAngle: avgPrimaryAngle,
      depthVariance: depthVariance,
      avgTempoSeconds: avgTempoSeconds,
      avgSymmetry: avgSymmetry,
      durationSeconds: durationSeconds,
      pointsEarned: pointsEarned ?? this.pointsEarned,
      startedAt: startedAt,
      endedAt: endedAt,
    );
  }

  factory WorkoutSession.fromMap(Map<String, dynamic> map) {
    return WorkoutSession(
      id: (map['id'] as num?)?.toInt(),
      exercise: _exerciseFromName(map['exercise'] as String),
      reps: (map['reps'] as num).toInt(),
      goodReps: (map['good_reps'] as num?)?.toInt() ?? 0,
      formScore: (map['form_score'] as num?)?.toDouble() ?? 0,
      avgPrimaryAngle: (map['avg_primary_angle'] as num?)?.toDouble(),
      depthVariance: (map['depth_variance'] as num?)?.toDouble(),
      avgTempoSeconds: (map['avg_tempo_seconds'] as num?)?.toDouble(),
      avgSymmetry: (map['avg_symmetry'] as num?)?.toDouble(),
      durationSeconds: (map['duration_seconds'] as num?)?.toInt() ?? 0,
      pointsEarned: (map['points_earned'] as num?)?.toInt() ?? 0,
      startedAt: DateTime.parse(map['started_at'] as String),
      endedAt: DateTime.parse(map['ended_at'] as String),
    );
  }

  Map<String, dynamic> toMap(String userId) {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'exercise': exercise.name,
      'reps': reps,
      'good_reps': goodReps,
      'form_score': formScore,
      'avg_primary_angle': avgPrimaryAngle,
      'depth_variance': depthVariance,
      'avg_tempo_seconds': avgTempoSeconds,
      'avg_symmetry': avgSymmetry,
      'duration_seconds': durationSeconds,
      'points_earned': pointsEarned,
      'started_at': startedAt.toIso8601String(),
      'ended_at': endedAt.toIso8601String(),
    };
  }
}

class Goal {
  const Goal({
    this.id,
    required this.exercise,
    required this.title,
    required this.targetReps,
    this.currentReps = 0,
    this.completed = false,
    this.completedAt,
  });

  final int? id;
  final ExerciseType exercise;
  final String title;
  final int targetReps;
  final int currentReps;
  final bool completed;
  final DateTime? completedAt;

  double get progress =>
      targetReps <= 0 ? 0 : (currentReps / targetReps).clamp(0.0, 1.0);

  Goal copyWith({
    int? id,
    int? currentReps,
    bool? completed,
    DateTime? completedAt,
  }) {
    return Goal(
      id: id ?? this.id,
      exercise: exercise,
      title: title,
      targetReps: targetReps,
      currentReps: currentReps ?? this.currentReps,
      completed: completed ?? this.completed,
      completedAt: completedAt ?? this.completedAt,
    );
  }

  factory Goal.fromMap(Map<String, dynamic> map) {
    return Goal(
      id: (map['id'] as num?)?.toInt(),
      exercise: _exerciseFromName(map['exercise'] as String),
      title: map['title'] as String,
      targetReps: (map['target_reps'] as num).toInt(),
      currentReps: (map['current_reps'] as num?)?.toInt() ?? 0,
      completed: map['completed'] as bool? ?? false,
      completedAt: map['completed_at'] == null
          ? null
          : DateTime.parse(map['completed_at'] as String),
    );
  }

  Map<String, dynamic> toMap(String userId) {
    return {
      if (id != null) 'id': id,
      'user_id': userId,
      'exercise': exercise.name,
      'title': title,
      'target_reps': targetReps,
      'current_reps': currentReps,
      'completed': completed,
      'completed_at': completedAt?.toIso8601String(),
    };
  }
}

class Badge {
  const Badge({
    required this.key,
    required this.title,
    required this.description,
    required this.icon,
    this.xpReward = 0,
  });

  final String key;
  final String title;
  final String description;
  final String icon;
  final int xpReward;

  factory Badge.fromMap(Map<String, dynamic> map) {
    return Badge(
      key: map['key'] as String,
      title: map['title'] as String,
      description: map['description'] as String? ?? '',
      icon: map['icon'] as String? ?? 'emoji_events',
      xpReward: (map['xp_reward'] as num?)?.toInt() ?? 0,
    );
  }
}

class Challenge {
  const Challenge({
    required this.key,
    required this.title,
    required this.description,
    required this.cadence,
    required this.metric,
    required this.target,
    this.xpReward = 0,
  });

  final String key;
  final String title;
  final String description;

  /// 'daily' or 'weekly'.
  final String cadence;

  /// 'reps', 'sets', 'good_reps', or 'exercises'.
  final String metric;
  final int target;
  final int xpReward;

  bool get isDaily => cadence == 'daily';

  factory Challenge.fromMap(Map<String, dynamic> map) {
    return Challenge(
      key: map['key'] as String,
      title: map['title'] as String,
      description: map['description'] as String? ?? '',
      cadence: map['cadence'] as String,
      metric: map['metric'] as String,
      target: (map['target'] as num).toInt(),
      xpReward: (map['xp_reward'] as num?)?.toInt() ?? 0,
    );
  }
}

class ChallengeProgress {
  const ChallengeProgress({
    required this.challenge,
    this.progress = 0,
    this.completed = false,
  });

  final Challenge challenge;
  final int progress;
  final bool completed;

  double get fraction =>
      challenge.target <= 0 ? 0 : (progress / challenge.target).clamp(0.0, 1.0);

  ChallengeProgress copyWith({int? progress, bool? completed}) {
    return ChallengeProgress(
      challenge: challenge,
      progress: progress ?? this.progress,
      completed: completed ?? this.completed,
    );
  }
}

ExerciseType _exerciseFromName(String name) {
  switch (name) {
    case 'squat':
      return ExerciseType.squat;
    case 'pushup':
      return ExerciseType.pushup;
    case 'deadlift':
      return ExerciseType.deadlift;
    default:
      throw ArgumentError('Unknown exercise: $name');
  }
}

DateTime _dateOnly(DateTime dt) => DateTime(dt.year, dt.month, dt.day);
