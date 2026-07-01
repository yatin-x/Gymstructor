import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

import '../logic/exercise_type.dart';
import 'angle_calculator.dart';
import 'model_metadata.dart';

class PhaseClassifier {
  PhaseClassifier({required this.metadata});

  final PhaseModelMetadata metadata;
  final _runner = _OnnxLabelRunner();

  Future<void> init() async {
    await _runner.init(metadata.modelAssetPath);
  }

  Future<String> classify(PoseFeatures features) async {
    return (await classifyWithConfidence(features)).label;
  }

  Future<PhasePrediction> classifyWithConfidence(PoseFeatures features) async {
    final input = Float32List.fromList(
      features.toModelInput(metadata.featureCols),
    );
    final result = await _runner.classify(input);
    return PhasePrediction(
      label: metadata.classMapping[result.classIndex] ?? 'unknown',
      confidence: result.confidence,
    );
  }

  void dispose() {
    _runner.dispose();
  }
}

class ExerciseClassifier {
  ExerciseClassifier({required this.metadata});

  final ExerciseClassifierMetadata metadata;
  final _runner = _OnnxLabelRunner();

  Future<void> init() async {
    await _runner.init('assets/ml/model/exercise_classifier.onnx');
  }

  Future<ExerciseType?> classify(PoseFeatures features) async {
    return (await classifyWithConfidence(features))?.exercise;
  }

  Future<ExercisePrediction?> classifyWithConfidence(
    PoseFeatures features,
  ) async {
    if (metadata.featureCols.length != metadata.mean.length ||
        metadata.featureCols.length != metadata.scale.length) {
      return null;
    }

    final values = <double>[];
    for (var i = 0; i < metadata.featureCols.length; i += 1) {
      final rawValue = features.valueFor(metadata.featureCols[i]);
      final scale = metadata.scale[i].abs() < 1e-8 ? 1.0 : metadata.scale[i];
      values.add((rawValue - metadata.mean[i]) / scale);
    }

    final result = await _runner.classify(Float32List.fromList(values));
    final label = metadata.classMapping[result.classIndex];
    final exercise = label == null ? null : ExerciseType.fromModelLabel(label);
    return exercise == null
        ? null
        : ExercisePrediction(
            exercise: exercise,
            confidence: result.confidence,
          );
  }

  void dispose() {
    _runner.dispose();
  }
}

class ExercisePrediction {
  const ExercisePrediction({
    required this.exercise,
    required this.confidence,
  });

  final ExerciseType exercise;
  final double confidence;
}

class PhasePrediction {
  const PhasePrediction({
    required this.label,
    required this.confidence,
  });

  final String label;
  final double confidence;
}

class _OnnxClassification {
  const _OnnxClassification({
    required this.classIndex,
    required this.confidence,
  });

  final int classIndex;
  final double confidence;
}

class _OnnxLabelRunner {
  OrtSession? _session;
  String _inputName = 'float_input';

  Future<void> init(String assetPath) async {
    OrtEnv.instance.init();
    final modelBytes = await rootBundle.load(assetPath);
    final sessionOptions = OrtSessionOptions();
    _session = OrtSession.fromBuffer(
      modelBytes.buffer.asUint8List(),
      sessionOptions,
    );

    final inputs = _session!.inputNames;
    if (inputs.isNotEmpty) {
      _inputName = inputs.first;
    }
  }

  Future<_OnnxClassification> classify(Float32List input) async {
    final session = _session;
    if (session == null) {
      return const _OnnxClassification(classIndex: -1, confidence: 0.0);
    }

    final tensor = OrtValueTensor.createTensorWithDataList(
      [input],
      [1, input.length],
    );
    final runOptions = OrtRunOptions();
    final outputs = await session.runAsync(runOptions, {_inputName: tensor});

    tensor.release();
    runOptions.release();

    final predictedIndex = _readPredictedClass(outputs);
    final confidence = _readConfidence(outputs, predictedIndex);
    if (outputs != null) {
      for (final output in outputs) {
        output?.release();
      }
    }

    return _OnnxClassification(
      classIndex: predictedIndex,
      confidence: confidence,
    );
  }

  int _readPredictedClass(List<OrtValue?>? outputs) {
    if (outputs == null || outputs.isEmpty) {
      return -1;
    }

    final value = outputs.first?.value;
    if (value is List && value.isNotEmpty) {
      final first = value.first;
      if (first is num) {
        return first.toInt();
      }
      if (first is List && first.isNotEmpty && first.first is num) {
        return (first.first as num).toInt();
      }
    }

    if (value is num) {
      return value.toInt();
    }

    return -1;
  }

  double _readConfidence(List<OrtValue?>? outputs, int predictedIndex) {
    // Some ONNX Runtime Android builds expose sklearn probability maps as sparse
    // values and crash when Dart reads output[1]. The class label output is
    // enough for this app, so keep confidence neutral and avoid touching it.
    return predictedIndex < 0 ? 0.0 : 1.0;
  }

  void dispose() {
    _session?.release();
    _session = null;
  }
}
