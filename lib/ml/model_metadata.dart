import 'dart:convert';

import 'package:flutter/services.dart';

class ModelMetadata {
  const ModelMetadata({
    required this.featureCols,
    required this.classMapping,
    required this.standingKneeAngle,
    required this.bottomKneeAngle,
  });

  final List<String> featureCols;
  final Map<int, String> classMapping;
  final double standingKneeAngle;
  final double bottomKneeAngle;

  static Future<ModelMetadata> load() async {
    final raw = await rootBundle.loadString('assets/ml/model_meta.json');
    final jsonMap = json.decode(raw) as Map<String, dynamic>;
    final thresholds = jsonMap['thresholds'] as Map<String, dynamic>;
    final classMappingRaw = jsonMap['class_mapping'] as Map<String, dynamic>;

    return ModelMetadata(
      featureCols: List<String>.from(jsonMap['feature_cols'] as List<dynamic>),
      classMapping: classMappingRaw.map(
        (key, value) => MapEntry(int.parse(key), value as String),
      ),
      standingKneeAngle: (thresholds['standing_knee_angle'] as num).toDouble(),
      bottomKneeAngle: (thresholds['bottom_knee_angle'] as num).toDouble(),
    );
  }
}
