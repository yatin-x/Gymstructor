import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:onnxruntime/onnxruntime.dart';

import 'angle_calculator.dart';
import 'model_metadata.dart';

class SquatPhaseClassifier {
  SquatPhaseClassifier({required this.metadata});

  final ModelMetadata metadata;

  OrtSession? _session;
  String _inputName = 'float_input';

  Future<void> init() async {
    OrtEnv.instance.init();

    final modelBytes =
        await rootBundle.load('assets/ml/squat_phase_model.onnx');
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

  Future<String> classify(SquatFeatures features) async {
    final session = _session;
    if (session == null) {
      return 'unknown';
    }

    final input = Float32List.fromList(
      features.toModelInput(metadata.featureCols),
    );
    final tensor = OrtValueTensor.createTensorWithDataList(
      [input],
      [1, input.length],
    );
    final runOptions = OrtRunOptions();

    final outputs = await session.runAsync(
      runOptions,
      {_inputName: tensor},
    );

    tensor.release();
    runOptions.release();

    final predictedIndex = _readPredictedClass(outputs);
    if (outputs != null) {
      for (final output in outputs) {
        output?.release();
      }
    }

    return metadata.classMapping[predictedIndex] ?? 'unknown';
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

  void dispose() {
    _session?.release();
    _session = null;
    OrtEnv.instance.release();
  }
}
