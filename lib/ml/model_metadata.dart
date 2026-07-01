import 'dart:convert';

import 'package:flutter/services.dart';

import '../logic/exercise_type.dart';

class PhaseModelMetadata {
  const PhaseModelMetadata({
    required this.exercise,
    required this.featureCols,
    required this.classMapping,
    required this.thresholds,
  });

  final ExerciseType exercise;
  final List<String> featureCols;
  final Map<int, String> classMapping;
  final Map<String, double> thresholds;

  String get modelAssetPath {
    return 'assets/ml/model/${exercise.assetPrefix}_phase_model.onnx';
  }

  double get bottomAngle {
    switch (exercise) {
      case ExerciseType.squat:
        return thresholds['bottom_knee_angle'] ?? 126.0;
      case ExerciseType.pushup:
        return thresholds['bottom_elbow_angle'] ?? 94.0;
      case ExerciseType.deadlift:
        return thresholds['bottom_hip_angle'] ?? 75.8;
    }
  }

  double get topAngle {
    final standingAngle = switch (exercise) {
      ExerciseType.squat => thresholds['standing_knee_angle'] ?? 173.0,
      ExerciseType.pushup => thresholds['standing_elbow_angle'] ?? 162.0,
      ExerciseType.deadlift => thresholds['standing_hip_angle'] ?? 152.0,
    };

    return (standingAngle - 12.0).clamp(bottomAngle + 12.0, 180.0).toDouble();
  }

  static Future<PhaseModelMetadata> load(ExerciseType exercise) async {
    final raw = await rootBundle.loadString(_metadataAssetPath(exercise));
    final jsonMap = json.decode(raw) as Map<String, dynamic>;
    final classMappingRaw = jsonMap['class_mapping'] as Map<String, dynamic>;
    final thresholdsRaw = jsonMap['thresholds'] as Map<String, dynamic>;

    return PhaseModelMetadata(
      exercise: exercise,
      featureCols: List<String>.from(jsonMap['feature_cols'] as List<dynamic>),
      classMapping: classMappingRaw.map(
        (key, value) => MapEntry(int.parse(key), value as String),
      ),
      thresholds: thresholdsRaw.map(
        (key, value) => MapEntry(key, (value as num).toDouble()),
      ),
    );
  }

  static String _metadataAssetPath(ExerciseType exercise) {
    switch (exercise) {
      case ExerciseType.squat:
        return 'assets/ml/model/model_meta.json';
      case ExerciseType.pushup:
        return 'assets/ml/model/pushup_phase_meta.json';
      case ExerciseType.deadlift:
        return 'assets/ml/model/deadlift_phase_meta.json';
    }
  }
}

class ExerciseClassifierMetadata {
  const ExerciseClassifierMetadata({
    required this.featureCols,
    required this.classMapping,
    required this.mean,
    required this.scale,
  });

  final List<String> featureCols;
  final Map<int, String> classMapping;
  final List<double> mean;
  final List<double> scale;

  static Future<ExerciseClassifierMetadata> load() async {
    final raw = await rootBundle.loadString(
      'assets/ml/model/exercise_classifier_meta.json',
    );
    final jsonMap = json.decode(raw) as Map<String, dynamic>;
    final classMappingRaw = jsonMap['class_mapping'] as Map<String, dynamic>;
    final scaler = jsonMap['scaler'] as Map<String, dynamic>;

    return ExerciseClassifierMetadata(
      featureCols: List<String>.from(jsonMap['feature_cols'] as List<dynamic>),
      classMapping: classMappingRaw.map(
        (key, value) => MapEntry(int.parse(key), value as String),
      ),
      mean: (scaler['mean'] as List<dynamic>)
          .map((value) => (value as num).toDouble())
          .toList(growable: false),
      scale: (scaler['scale'] as List<dynamic>)
          .map((value) => (value as num).toDouble())
          .toList(growable: false),
    );
  }
}

typedef ModelMetadata = PhaseModelMetadata;
