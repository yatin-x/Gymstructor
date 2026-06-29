import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:onnxruntime/onnxruntime.dart';
import 'package:permission_handler/permission_handler.dart';

import '../camera/input_image_converter.dart';
import '../camera/bar_cue_detector.dart';
import '../logic/exercise_type.dart';
import '../logic/form_checker.dart';
import '../logic/rep_counter.dart';
import '../ml/angle_calculator.dart';
import '../ml/model_metadata.dart';
import '../ml/pose_classifiers.dart';
import '../widgets/pose_overlay_painter.dart';

enum _ExerciseMode { auto, squat, pushup, deadlift }

class SquatCounterScreen extends StatefulWidget {
  const SquatCounterScreen({super.key});

  @override
  State<SquatCounterScreen> createState() => _SquatCounterScreenState();
}

class _SquatCounterScreenState extends State<SquatCounterScreen>
    with WidgetsBindingObserver {
  final _angleCalculator = const AngleCalculator();
  final _formChecker = const FormChecker();
  final _inputImageConverter = const InputImageConverter();
  final _barCueDetector = BarCueDetector();
  final _phasePredictionBuffers = <ExerciseType, List<String>>{};
  final _exercisePredictionBuffer = <ExerciseType>[];
  final _barCueBuffer = <bool>[];

  CameraDescription? _camera;
  CameraController? _cameraController;
  PoseDetector? _poseDetector;
  ExerciseClassifier? _exerciseClassifier;
  final _phaseClassifiers = <ExerciseType, PhaseClassifier>{};
  final _repCounters = <ExerciseType, RepCounter>{};

  Pose? _pose;
  Size? _imageSize;
  PoseFeatures? _features;
  FormFeedback _formFeedback = const FormFeedback(
    isGood: true,
    message: 'Ready',
  );

  String _status = 'Starting';
  String _phasePrediction = 'unknown';
  ExerciseType _activeExercise = ExerciseType.squat;
  ExerciseType? _manualExercise;
  bool _isBusy = false;
  bool _isReady = false;
  int _frameIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(_init());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final controller = _cameraController;
    if (controller != null && controller.value.isStreamingImages) {
      unawaited(controller.stopImageStream());
    }
    _cameraController?.dispose();
    _poseDetector?.close();
    _exerciseClassifier?.dispose();
    for (final classifier in _phaseClassifiers.values) {
      classifier.dispose();
    }
    OrtEnv.instance.release();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final controller = _cameraController;
    if (controller == null || !controller.value.isInitialized) {
      return;
    }

    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      if (controller.value.isStreamingImages) {
        unawaited(controller.stopImageStream());
      }
    } else if (state == AppLifecycleState.resumed) {
      if (!controller.value.isStreamingImages) {
        unawaited(controller.startImageStream(_handleCameraImage));
      }
    }
  }

  Future<void> _init() async {
    try {
      final permission = await Permission.camera.request();
      if (!permission.isGranted) {
        _setStatus('Camera permission needed');
        return;
      }

      final exerciseMetadata = await ExerciseClassifierMetadata.load();
      final exerciseClassifier = ExerciseClassifier(metadata: exerciseMetadata);
      await exerciseClassifier.init();
      await _barCueDetector.init();

      for (final exercise in ExerciseType.values) {
        final metadata = await PhaseModelMetadata.load(exercise);
        final classifier = PhaseClassifier(metadata: metadata);
        await classifier.init();
        _phaseClassifiers[exercise] = classifier;
        _repCounters[exercise] = RepCounter(
          exercise: exercise,
          bottomAngle: metadata.bottomAngle,
        );
      }

      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        _setStatus('No camera found');
        return;
      }

      final camera = cameras.firstWhere(
        (camera) => camera.lensDirection == CameraLensDirection.front,
        orElse: () => cameras.first,
      );

      final controller = CameraController(
        camera,
        ResolutionPreset.medium,
        enableAudio: false,
        imageFormatGroup: Platform.isAndroid
            ? ImageFormatGroup.nv21
            : ImageFormatGroup.bgra8888,
      );

      await controller.initialize();

      _camera = camera;
      _cameraController = controller;
      _poseDetector = PoseDetector(
        options: PoseDetectorOptions(mode: PoseDetectionMode.stream),
      );
      _exerciseClassifier = exerciseClassifier;

      if (!mounted) {
        return;
      }

      setState(() {
        _isReady = true;
        _status = 'Live';
      });

      await controller.startImageStream(_handleCameraImage);
    } catch (error) {
      _setStatus('Setup failed');
      debugPrint('Rep counter setup failed: $error');
    }
  }

  void _handleCameraImage(CameraImage image) {
    _frameIndex += 1;
    if (_isBusy || _frameIndex % 3 != 0) {
      return;
    }

    _isBusy = true;
    unawaited(
      _processCameraImage(image).whenComplete(() {
        _isBusy = false;
      }),
    );
  }

  Future<void> _processCameraImage(CameraImage image) async {
    final camera = _camera;
    final controller = _cameraController;
    final poseDetector = _poseDetector;

    if (camera == null || controller == null || poseDetector == null) {
      return;
    }

    final inputImage = _inputImageConverter.fromCameraImage(
      image: image,
      camera: camera,
      controller: controller,
    );
    if (inputImage == null) {
      _setStatus('Camera format unsupported');
      return;
    }

    final poses = await poseDetector.processImage(inputImage);
    if (!mounted) {
      return;
    }

    if (poses.isEmpty) {
      setState(() {
        _pose = null;
        _features = null;
        _status = 'No pose';
      });
      return;
    }

    final pose = poses.first;
    final features = _angleCalculator.fromPose(pose);
    if (features == null) {
      setState(() {
        _pose = pose;
        _features = null;
        _status = 'Full body needed';
      });
      return;
    }

    final hasBarbellCue = _smoothedBarCue(_barCueDetector.hasBarbell(image));
    final exercise = await _resolveExercise(features, hasBarbellCue);
    final classifier = _phaseClassifiers[exercise];
    final repCounter = _repCounters[exercise];
    if (classifier == null || repCounter == null) {
      return;
    }

    final rawPrediction = await classifier.classify(features);
    final prediction = _smoothedPhasePrediction(exercise, rawPrediction);
    final phase = repCounter.update(prediction, features);
    final formFeedback = _formChecker.check(exercise, features, phase);

    if (!mounted) {
      return;
    }

    setState(() {
      _pose = pose;
      _imageSize = Size(image.width.toDouble(), image.height.toDouble());
      _features = features;
      _activeExercise = exercise;
      _phasePrediction = prediction;
      _formFeedback = formFeedback;
      _status = 'Live';
    });
  }

  Future<ExerciseType> _resolveExercise(
    PoseFeatures features,
    bool hasBarbellCue,
  ) async {
    final manualExercise = _manualExercise;
    if (manualExercise != null) {
      return manualExercise;
    }

    final heuristic = _heuristicExercise(features, hasBarbellCue);
    final modelPrediction = await _exerciseClassifier?.classify(features);
    final ExerciseType candidate;
    if (heuristic == ExerciseType.deadlift ||
        (hasBarbellCue && modelPrediction == ExerciseType.deadlift)) {
      candidate = ExerciseType.deadlift;
    } else {
      candidate = modelPrediction == ExerciseType.deadlift && !hasBarbellCue
          ? heuristic ?? _activeExercise
          : modelPrediction ?? heuristic ?? _activeExercise;
    }

    return _smoothedExercisePrediction(candidate);
  }

  ExerciseType? _heuristicExercise(
    PoseFeatures features,
    bool hasBarbellCue,
  ) {
    if (features.spineAngle > 70.0 && features.avgElbowAngle < 175.0) {
      return ExerciseType.pushup;
    }

    if (hasBarbellCue &&
        features.spineAngle > 25.0 &&
        features.avgHipAngle < 135.0 &&
        features.avgKneeAngle > 105.0) {
      return ExerciseType.deadlift;
    }

    if (_activeExercise == ExerciseType.deadlift &&
        features.avgHipAngle > 125.0 &&
        features.avgKneeAngle > 135.0) {
      return ExerciseType.deadlift;
    }

    return null;
  }

  ExerciseType _smoothedExercisePrediction(ExerciseType prediction) {
    _exercisePredictionBuffer.add(prediction);
    if (_exercisePredictionBuffer.length > 5) {
      _exercisePredictionBuffer.removeAt(0);
    }

    var best = _exercisePredictionBuffer.first;
    var bestCount = 0;
    for (final candidate in _exercisePredictionBuffer.toSet()) {
      final count = _exercisePredictionBuffer
          .where((item) => item == candidate)
          .length;
      if (count > bestCount) {
        best = candidate;
        bestCount = count;
      }
    }
    return best;
  }

  bool _smoothedBarCue(bool detected) {
    _barCueBuffer.add(detected);
    if (_barCueBuffer.length > 5) {
      _barCueBuffer.removeAt(0);
    }

    final trueCount = _barCueBuffer.where((value) => value).length;
    return trueCount >= 3;
  }

  String _smoothedPhasePrediction(
    ExerciseType exercise,
    String rawPrediction,
  ) {
    final buffer = _phasePredictionBuffers.putIfAbsent(exercise, () => []);
    if (rawPrediction != 'unknown') {
      buffer.add(rawPrediction);
      if (buffer.length > 3) {
        buffer.removeAt(0);
      }
    }

    if (buffer.isEmpty) {
      return _phasePrediction;
    }

    var best = buffer.first;
    var bestCount = 0;
    for (final candidate in buffer.toSet()) {
      final count = buffer.where((item) => item == candidate).length;
      if (count > bestCount) {
        best = candidate;
        bestCount = count;
      }
    }
    return best;
  }

  void _resetCounter() {
    setState(() {
      _repCounters[_activeExercise]?.reset();
      _phasePredictionBuffers[_activeExercise]?.clear();
      _phasePrediction = 'unknown';
      _formFeedback = const FormFeedback(isGood: true, message: 'Ready');
    });
  }

  void _setExerciseMode(_ExerciseMode mode) {
    setState(() {
      switch (mode) {
        case _ExerciseMode.auto:
          _manualExercise = null;
        case _ExerciseMode.squat:
          _manualExercise = ExerciseType.squat;
          _activeExercise = ExerciseType.squat;
        case _ExerciseMode.pushup:
          _manualExercise = ExerciseType.pushup;
          _activeExercise = ExerciseType.pushup;
        case _ExerciseMode.deadlift:
          _manualExercise = ExerciseType.deadlift;
          _activeExercise = ExerciseType.deadlift;
      }
      _exercisePredictionBuffer.clear();
      _barCueBuffer.clear();
      _phasePredictionBuffers[_activeExercise]?.clear();
      _phasePrediction = 'unknown';
      _formFeedback = const FormFeedback(isGood: true, message: 'Ready');
    });
  }

  _ExerciseMode get _selectedMode {
    final manualExercise = _manualExercise;
    if (manualExercise == null) {
      return _ExerciseMode.auto;
    }
    switch (manualExercise) {
      case ExerciseType.squat:
        return _ExerciseMode.squat;
      case ExerciseType.pushup:
        return _ExerciseMode.pushup;
      case ExerciseType.deadlift:
        return _ExerciseMode.deadlift;
    }
  }

  void _setStatus(String status) {
    if (!mounted) {
      return;
    }
    setState(() {
      _status = status;
    });
  }

  @override
  Widget build(BuildContext context) {
    final controller = _cameraController;

    return Scaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: !_isReady || controller == null
            ? _LoadingView(status: _status)
            : Stack(
                fit: StackFit.expand,
                children: [
                  CameraPreview(controller),
                  CustomPaint(
                    painter: PoseOverlayPainter(
                      pose: _pose,
                      imageSize: _imageSize,
                      isFrontCamera:
                          _camera?.lensDirection == CameraLensDirection.front,
                      isGoodForm: _formFeedback.isGood,
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 12,
                    child: _TopBar(
                      reps: _repCounters[_activeExercise]?.reps ?? 0,
                      exercise: _activeExercise,
                      prediction: _phasePrediction,
                      bottomReached:
                          _repCounters[_activeExercise]?.bottomReached ??
                              false,
                      selectedMode: _selectedMode,
                      onModeChanged: _setExerciseMode,
                      onReset: _resetCounter,
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: _BottomBar(
                      status: _status,
                      exercise: _activeExercise,
                      feedback: _formFeedback,
                      features: _features,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

class _LoadingView extends StatelessWidget {
  const _LoadingView({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(strokeWidth: 3),
          ),
          const SizedBox(height: 16),
          Text(
            status,
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({
    required this.reps,
    required this.exercise,
    required this.prediction,
    required this.bottomReached,
    required this.selectedMode,
    required this.onModeChanged,
    required this.onReset,
  });

  final int reps;
  final ExerciseType exercise;
  final String prediction;
  final bool bottomReached;
  final _ExerciseMode selectedMode;
  final ValueChanged<_ExerciseMode> onModeChanged;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.all(12),
          color: Colors.black.withValues(alpha: 0.50),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      alignment: Alignment.centerLeft,
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '${exercise.displayName.toUpperCase()} $reps',
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  _PhasePill(
                    label: bottomReached ? 'BOTTOM' : prediction,
                    active: bottomReached || prediction != 'unknown',
                  ),
                  IconButton(
                    tooltip: 'Reset',
                    onPressed: onReset,
                    icon: const Icon(Icons.restart_alt),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<_ExerciseMode>(
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment(
                      value: _ExerciseMode.auto,
                      label: Text('Auto'),
                      icon: Icon(Icons.auto_awesome),
                    ),
                    ButtonSegment(
                      value: _ExerciseMode.squat,
                      label: Text('SQ'),
                    ),
                    ButtonSegment(
                      value: _ExerciseMode.pushup,
                      label: Text('PU'),
                    ),
                    ButtonSegment(
                      value: _ExerciseMode.deadlift,
                      label: Text('DL'),
                    ),
                  ],
                  selected: {selectedMode},
                  onSelectionChanged: (selection) {
                    onModeChanged(selection.first);
                  },
                  style: ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    backgroundColor: WidgetStateProperty.resolveWith((states) {
                      if (states.contains(WidgetState.selected)) {
                        return const Color(0xFF18A058);
                      }
                      return Colors.white10;
                    }),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PhasePill extends StatelessWidget {
  const _PhasePill({
    required this.label,
    required this.active,
  });

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 112,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? const Color(0xFF18A058) : Colors.white10,
        borderRadius: BorderRadius.circular(8),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Text(
            _cleanPhaseLabel(label),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    );
  }

  String _cleanPhaseLabel(String label) {
    return label
        .replaceAll('squats_', '')
        .replaceAll('pushups_', '')
        .replaceAll('deadlift_', '')
        .toUpperCase();
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.status,
    required this.exercise,
    required this.feedback,
    required this.features,
  });

  final String status;
  final ExerciseType exercise;
  final FormFeedback feedback;
  final PoseFeatures? features;

  @override
  Widget build(BuildContext context) {
    final featureText = _featureText();

    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.all(14),
          color: Colors.black.withValues(alpha: 0.52),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Icon(
                    feedback.isGood ? Icons.check_circle : Icons.error,
                    color: feedback.isGood
                        ? const Color(0xFF2EE66B)
                        : const Color(0xFFFF4D4D),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      feedback.message,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Text(
                    status,
                    style:
                        TextStyle(color: Colors.white.withValues(alpha: 0.72)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                featureText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.78),
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _featureText() {
    final currentFeatures = features;
    if (currentFeatures == null) {
      return 'ANGLES --';
    }

    switch (exercise) {
      case ExerciseType.squat:
        return 'KNEE ${currentFeatures.avgKneeAngle.toStringAsFixed(0)}  '
            'L ${currentFeatures.leftKneeAngle.toStringAsFixed(0)}  '
            'R ${currentFeatures.rightKneeAngle.toStringAsFixed(0)}  '
            'SPINE ${currentFeatures.spineAngle.toStringAsFixed(0)}';
      case ExerciseType.pushup:
        return 'ELBOW ${currentFeatures.avgElbowAngle.toStringAsFixed(0)}  '
            'L ${currentFeatures.leftElbowAngle.toStringAsFixed(0)}  '
            'R ${currentFeatures.rightElbowAngle.toStringAsFixed(0)}  '
            'HIP ${currentFeatures.leftHipAngle.toStringAsFixed(0)}';
      case ExerciseType.deadlift:
        return 'HIP ${currentFeatures.avgHipAngle.toStringAsFixed(0)}  '
            'KNEE ${currentFeatures.avgKneeAngle.toStringAsFixed(0)}  '
            'SPINE ${currentFeatures.spineAngle.toStringAsFixed(0)}';
    }
  }
}
