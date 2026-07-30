import 'dart:async';
import 'dart:math' as math;
import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:onnxruntime/onnxruntime.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';

import '../camera/input_image_converter.dart';
import '../camera/bar_cue_detector.dart';
import '../data/models.dart';
import '../logic/exercise_type.dart';
import '../logic/form_checker.dart';
import '../logic/pose_correction.dart';
import '../logic/rep_counter.dart';
import '../logic/skeleton_generation.dart';
import '../ml/angle_calculator.dart';
import '../ml/model_metadata.dart';
import '../ml/pose_classifiers.dart';
import '../services/form_score.dart';
import '../services/gamification_service.dart';
import '../services/goals_service.dart';
import '../services/session_service.dart';
import '../widgets/pose_overlay_painter.dart';
import '../widgets/skeleton_review_painter.dart';

enum _ExerciseMode { auto, squat, pushup, deadlift }

enum _TrackerState {
  detectingExercise,
  exerciseDetected,
  countingReps,
}

class _SmoothedExercisePrediction {
  const _SmoothedExercisePrediction({
    required this.exercise,
    required this.confidence,
    required this.count,
    required this.isStable,
  });

  final ExerciseType exercise;
  final double confidence;
  final int count;
  final bool isStable;
}

class _ExerciseReviewFrame {
  const _ExerciseReviewFrame({
    required this.exercise,
    required this.userLandmarks,
    required this.correctLandmarks,
    required this.userFrames,
    required this.correctFrames,
    required this.frameInterval,
    required this.imageSize,
    required this.imageRotation,
    required this.phase,
    required this.issues,
  });

  final ExerciseType exercise;
  final Map<PoseLandmarkType, Offset> userLandmarks;
  final Map<PoseLandmarkType, Offset> correctLandmarks;
  final List<Map<PoseLandmarkType, Offset>> userFrames;
  final List<Map<PoseLandmarkType, Offset>> correctFrames;
  final Duration frameInterval;
  final Size imageSize;
  final InputImageRotation imageRotation;
  final String phase;
  final List<String> issues;
}

class SquatCounterScreen extends StatefulWidget {
  const SquatCounterScreen({
    super.key,
    this.initialExercise,
  });

  final ExerciseType? initialExercise;

  @override
  State<SquatCounterScreen> createState() => _SquatCounterScreenState();
}

class _SquatCounterScreenState extends State<SquatCounterScreen>
    with WidgetsBindingObserver {
  static const _exerciseWindowSize = 9;
  static const _stableExerciseFrameCount = 6;
  static const _stableExerciseConfidence = 0.58;
  static const _bodyStableFrameCount = 8;
  static const _bodyMovementTolerance = 0.06;
  static const _autoLockExercise = false;

  final _angleCalculator = const AngleCalculator();
  final _formChecker = const FormChecker();
  final _skeletonGenerator = const LocalCorrectFormSkeletonGenerator();
  final _skeletonVideoGenerator =
      const LocalCorrectFormSkeletonVideoGenerator();
  final _inputImageConverter = const InputImageConverter();
  final _barCueDetector = BarCueDetector();
  final _phasePredictionBuffers = <ExerciseType, List<String>>{};
  final _exercisePredictionBuffer = <ExercisePrediction>[];
  final _barCueBuffer = <bool>[];

  CameraDescription? _camera;
  CameraController? _cameraController;
  PoseDetector? _poseDetector;
  ExerciseClassifier? _exerciseClassifier;
  final _phaseClassifiers = <ExerciseType, PhaseClassifier>{};
  final _repCounters = <ExerciseType, RepCounter>{};

  Pose? _pose;
  Size? _imageSize;
  InputImageRotation? _imageRotation;
  PoseFeatures? _features;
  PoseCorrection _poseCorrection = const PoseCorrection.none();
  Map<PoseLandmarkType, Offset> _smoothedCorrectedLandmarks = {};
  final _reviewCandidates = <_ExerciseReviewFrame>[];
  _ExerciseReviewFrame? _completedReviewFrame;
  FormFeedback _formFeedback = const FormFeedback(
    isGood: true,
    message: 'Ready',
  );

  String _status = 'Starting';
  String _phasePrediction = 'unknown';
  double _smoothedExerciseConfidence = 0.0;

  // Session capture (additive): per-rep snapshots for the current set. These
  // only ever READ values already computed in the hot path; they never touch
  // the rep counter, phase guards, or classifier state.
  final List<RepSnapshot> _repLog = [];
  DateTime? _setStartedAt;
  bool _savingSet = false;
  ExerciseType? _activeExercise;
  ExerciseType? _detectedExercise;
  ExerciseType? _lockedExercise;
  ExerciseType? _manualExercise;
  _TrackerState _trackerState = _TrackerState.detectingExercise;
  Offset? _lastBodyCenter;
  bool _bodyReady = false;
  bool _isBusy = false;
  bool _isReady = false;
  int _frameIndex = 0;
  int _bodyStableFrames = 0;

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
          topAngle: metadata.topAngle,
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
        _applyInitialExerciseSelection();
        _status = _statusText();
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

  void _applyInitialExerciseSelection() {
    final initialExercise = widget.initialExercise;
    if (initialExercise == null) {
      _manualExercise = null;
      _lockedExercise = null;
      _detectedExercise = null;
      _activeExercise = null;
      _trackerState = _TrackerState.detectingExercise;
      return;
    }

    _manualExercise = initialExercise;
    _lockedExercise = initialExercise;
    _detectedExercise = initialExercise;
    _activeExercise = initialExercise;
    _trackerState = _TrackerState.countingReps;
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
    final imageRotation = _inputImageConverter.rotationFor(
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
      _resetDetectionReadiness();
      setState(() {
        _pose = null;
        _imageSize = null;
        _imageRotation = imageRotation;
        _features = null;
        _poseCorrection = const PoseCorrection.none();
        _smoothedCorrectedLandmarks = {};
        _status = 'No pose';
      });
      return;
    }

    final pose = poses.first;
    final imageSize = _orientedImageSize(image);
    final features = _angleCalculator.fromPose(pose);
    if (features == null) {
      _resetDetectionReadiness();
      setState(() {
        _pose = pose;
        _imageSize = imageSize;
        _imageRotation = imageRotation;
        _features = null;
        _poseCorrection = const PoseCorrection.none();
        _smoothedCorrectedLandmarks = {};
        _status = 'Full body needed';
      });
      return;
    }

    final bodyReady = _updateBodyReadiness(pose, imageSize);
    if (!bodyReady && _manualExercise == null) {
      _clearExerciseDetection();
      _logPipeline(
        rawExercise: null,
        heuristicExercise: null,
        guardedExercise: null,
        smoothedExercise: null,
        hasBarbellCue: false,
        rawPhase: const PhasePrediction(label: 'unknown', confidence: 0.0),
        phase: 'unknown',
        reps: 0,
      );
      setState(() {
        _pose = pose;
        _imageSize = imageSize;
        _imageRotation = imageRotation;
        _features = features;
        _poseCorrection = const PoseCorrection.none();
        _smoothedCorrectedLandmarks = {};
        _activeExercise = null;
        _phasePrediction = 'unknown';
        _formFeedback = const FormFeedback(
          isGood: true,
          message: 'Stand still in frame',
        );
        _status = 'Stand still in frame';
      });
      return;
    }

    final hasBarbellCue = _smoothedBarCue(_barCueDetector.hasBarbell(image));
    final rawExercise = await _exerciseClassifier?.classifyWithConfidence(
      features,
    );
    final heuristicExercise = _heuristicExercise(features, hasBarbellCue);
    final guardedExercise = _guardExercisePrediction(
      rawExercise,
      heuristicExercise,
      features,
      hasBarbellCue,
    );
    final smoothedExercise = _smoothedExercisePrediction(guardedExercise);
    _applyTrackerState(smoothedExercise);

    final countingExercise = _countingExercise;
    var rawPhase = const PhasePrediction(label: 'unknown', confidence: 0.0);
    var prediction = 'unknown';
    var phase = 'unknown';
    var reps = 0;
    var repCompleted = false;
    FormFeedback formFeedback = const FormFeedback(
      isGood: true,
      message: 'Lock exercise to count reps',
    );
    var poseCorrection = const PoseCorrection.none();

    if (countingExercise != null) {
      final classifier = _phaseClassifiers[countingExercise];
      final repCounter = _repCounters[countingExercise];
      if (classifier != null && repCounter != null) {
        final previousReps = repCounter.reps;
        rawPhase = await classifier.classifyWithConfidence(features);
        final guardedPhase = _guardPhasePrediction(
          countingExercise,
          rawPhase.label,
          features,
        );
        prediction = _smoothedPhasePrediction(countingExercise, guardedPhase);
        phase = repCounter.update(prediction, features);
        reps = repCounter.reps;
        repCompleted = reps > previousReps;
        formFeedback = _formChecker.check(countingExercise, features, phase);

        // Additive session capture: snapshot this completed rep for set
        // aggregates. Reads only locals already computed above.
        if (repCompleted) {
          _setStartedAt ??= DateTime.now();
          _repLog.add(
            RepSnapshot.fromFeatures(countingExercise, features, formFeedback),
          );
        }
        
        // Use skeleton generation for non-squat exercises only
        // Squats use deviation-based overlay instead
        if (countingExercise != ExerciseType.squat) {
          poseCorrection = await _skeletonGenerator.generate(
            SkeletonGenerationRequest(
              exercise: countingExercise,
              pose: pose,
              features: features,
              phase: phase,
            ),
          );
        }
      }
    }

    poseCorrection = poseCorrection.withLandmarks(
      _smoothCorrectedLandmarks(poseCorrection.correctedLandmarks),
    );
    if (countingExercise != null) {
      await _captureReviewFrame(
        exercise: countingExercise,
        pose: pose,
        imageSize: imageSize,
        imageRotation: imageRotation ?? InputImageRotation.rotation0deg,
        phase: phase,
        correction: poseCorrection,
        repCompleted: repCompleted,
      );
    }

    final stableExercise =
        smoothedExercise?.isStable == true ? smoothedExercise!.exercise : null;
    final displayExercise = countingExercise ??
        _lockedExercise ??
        _detectedExercise ??
        stableExercise ??
        _activeExercise;

    _logPipeline(
      rawExercise: rawExercise,
      heuristicExercise: heuristicExercise,
      guardedExercise: guardedExercise,
      smoothedExercise: smoothedExercise,
      hasBarbellCue: hasBarbellCue,
      rawPhase: rawPhase,
      phase: phase,
      reps: reps,
    );

    if (!mounted) {
      return;
    }

    setState(() {
      _pose = pose;
      _imageSize = imageSize;
      _imageRotation = imageRotation;
      _features = features;
      _poseCorrection = poseCorrection;
      _activeExercise = displayExercise;
      _phasePrediction = prediction;
      _formFeedback = formFeedback;
      _status = _statusText();
    });
  }

  Size _orientedImageSize(CameraImage image) {
    return Size(image.width.toDouble(), image.height.toDouble());
  }

  bool _updateBodyReadiness(Pose pose, Size imageSize) {
    if (!_isBodyInsideFrame(pose, imageSize)) {
      _resetDetectionReadiness();
      return false;
    }

    final bodyCenter = _bodyCenter(pose);
    if (bodyCenter == null) {
      _resetDetectionReadiness();
      return false;
    }

    final previousCenter = _lastBodyCenter;
    _lastBodyCenter = bodyCenter;
    if (previousCenter == null) {
      _bodyStableFrames = 1;
      _bodyReady = false;
      return false;
    }

    final movement = (bodyCenter - previousCenter).distance;
    final tolerance = imageSize.shortestSide * _bodyMovementTolerance;
    if (movement <= tolerance) {
      _bodyStableFrames += 1;
    } else {
      _bodyStableFrames = 1;
      _clearExerciseDetection();
    }

    _bodyReady = _bodyStableFrames >= _bodyStableFrameCount;
    return _bodyReady;
  }

  bool _isBodyInsideFrame(Pose pose, Size imageSize) {
    final requiredTypes = [
      PoseLandmarkType.leftShoulder,
      PoseLandmarkType.rightShoulder,
      PoseLandmarkType.leftHip,
      PoseLandmarkType.rightHip,
      PoseLandmarkType.leftKnee,
      PoseLandmarkType.rightKnee,
      PoseLandmarkType.leftAnkle,
      PoseLandmarkType.rightAnkle,
    ];

    const margin = 0.12;
    for (final type in requiredTypes) {
      final landmark = pose.landmarks[type];
      if (landmark == null || landmark.likelihood < 0.25) {
        return false;
      }
      final x = landmark.x / imageSize.width;
      final y = landmark.y / imageSize.height;
      if (x < -margin || x > 1.0 + margin || y < -margin || y > 1.0 + margin) {
        return false;
      }
    }
    return true;
  }

  Offset? _bodyCenter(Pose pose) {
    final leftShoulder = pose.landmarks[PoseLandmarkType.leftShoulder];
    final rightShoulder = pose.landmarks[PoseLandmarkType.rightShoulder];
    final leftHip = pose.landmarks[PoseLandmarkType.leftHip];
    final rightHip = pose.landmarks[PoseLandmarkType.rightHip];
    if (leftShoulder == null ||
        rightShoulder == null ||
        leftHip == null ||
        rightHip == null) {
      return null;
    }

    return Offset(
      (leftShoulder.x + rightShoulder.x + leftHip.x + rightHip.x) / 4.0,
      (leftShoulder.y + rightShoulder.y + leftHip.y + rightHip.y) / 4.0,
    );
  }

  void _resetDetectionReadiness() {
    _bodyReady = false;
    _bodyStableFrames = 0;
    _lastBodyCenter = null;
    _clearExerciseDetection();
  }

  void _clearExerciseDetection() {
    if (_manualExercise != null) {
      return;
    }
    _exercisePredictionBuffer.clear();
    _barCueBuffer.clear();
    _detectedExercise = null;
    _lockedExercise = null;
    _activeExercise = null;
    _smoothedExerciseConfidence = 0.0;
    _poseCorrection = const PoseCorrection.none();
    _smoothedCorrectedLandmarks = {};
    _trackerState = _TrackerState.detectingExercise;
  }

  void _clearExerciseReview() {
    _reviewCandidates.clear();
    _completedReviewFrame = null;
  }

  Future<void> _captureReviewFrame({
    required ExerciseType exercise,
    required Pose pose,
    required Size imageSize,
    required InputImageRotation imageRotation,
    required String phase,
    required PoseCorrection correction,
    required bool repCompleted,
  }) async {
    final shouldCapture =
        correction.issues.isNotEmpty || phase == 'down' || repCompleted;
    if (!shouldCapture) {
      return;
    }

    final userLandmarks = _poseLandmarkOffsets(pose);
    if (userLandmarks.isEmpty) {
      return;
    }

    final correctLandmarks = correction.correctedLandmarks.isEmpty
        ? userLandmarks
        : correction.correctedLandmarks;
    final frame = _ExerciseReviewFrame(
      exercise: exercise,
      userLandmarks: Map.unmodifiable(userLandmarks),
      correctLandmarks: Map.unmodifiable(correctLandmarks),
      userFrames: [Map.unmodifiable(userLandmarks)],
      correctFrames: [Map.unmodifiable(correctLandmarks)],
      frameInterval: const Duration(milliseconds: 33),
      imageSize: imageSize,
      imageRotation: imageRotation,
      phase: phase,
      issues: correction.issues.map(_correctionIssueText).toList(),
    );

    _reviewCandidates.add(frame);
    if (_reviewCandidates.length > 18) {
      _reviewCandidates.removeAt(0);
    }

    if (repCompleted) {
      final bestFrame = _bestReviewFrame(frame);
      final generatedVideo = await _skeletonVideoGenerator.generate(
        CorrectFormSkeletonVideoRequest(
          exercise: exercise,
          userLandmarks: bestFrame.userLandmarks,
          phase: bestFrame.phase,
        ),
      );
      final userFrames = _reviewCandidates
          .map((candidate) => candidate.userLandmarks)
          .toList(growable: false);
      _completedReviewFrame = _ExerciseReviewFrame(
        exercise: bestFrame.exercise,
        userLandmarks: bestFrame.userLandmarks,
        correctLandmarks: generatedVideo.frames.isNotEmpty
            ? generatedVideo.frames.first
            : bestFrame.correctLandmarks,
        userFrames: userFrames.isEmpty
            ? [bestFrame.userLandmarks]
            : List.unmodifiable(userFrames),
        correctFrames: generatedVideo.frames.isEmpty
            ? [bestFrame.correctLandmarks]
            : generatedVideo.frames,
        frameInterval: generatedVideo.frameInterval,
        imageSize: bestFrame.imageSize,
        imageRotation: bestFrame.imageRotation,
        phase: bestFrame.phase,
        issues: bestFrame.issues,
      );
      _reviewCandidates.clear();
    }
  }

  _ExerciseReviewFrame _bestReviewFrame(_ExerciseReviewFrame fallback) {
    for (final frame in _reviewCandidates.reversed) {
      if (frame.issues.isNotEmpty) {
        return frame;
      }
    }
    for (final frame in _reviewCandidates.reversed) {
      if (frame.phase == 'down') {
        return frame;
      }
    }
    return fallback;
  }

  Map<PoseLandmarkType, Offset> _poseLandmarkOffsets(Pose pose) {
    final points = <PoseLandmarkType, Offset>{};
    for (final entry in pose.landmarks.entries) {
      if (entry.value.likelihood >= 0.25) {
        points[entry.key] = Offset(entry.value.x, entry.value.y);
      }
    }
    return points;
  }

  String _correctionIssueText(PoseCorrectionIssue issue) {
    final joints = issue.joints.map(_jointName).toSet().join('/');
    return joints.isEmpty ? issue.message : '$joints: ${issue.message}';
  }

  String _jointName(PoseLandmarkType joint) {
    switch (joint) {
      case PoseLandmarkType.leftShoulder:
      case PoseLandmarkType.rightShoulder:
        return 'Shoulders';
      case PoseLandmarkType.leftElbow:
      case PoseLandmarkType.rightElbow:
        return 'Elbows';
      case PoseLandmarkType.leftWrist:
      case PoseLandmarkType.rightWrist:
        return 'Wrists';
      case PoseLandmarkType.leftHip:
      case PoseLandmarkType.rightHip:
        return 'Hips';
      case PoseLandmarkType.leftKnee:
      case PoseLandmarkType.rightKnee:
        return 'Knees';
      case PoseLandmarkType.leftAnkle:
      case PoseLandmarkType.rightAnkle:
        return 'Ankles';
      default:
        return '';
    }
  }

  Map<PoseLandmarkType, Offset> _smoothCorrectedLandmarks(
    Map<PoseLandmarkType, Offset> target,
  ) {
    if (target.isEmpty) {
      _smoothedCorrectedLandmarks = {};
      return const {};
    }

    final smoothed = <PoseLandmarkType, Offset>{};
    for (final entry in target.entries) {
      final previous = _smoothedCorrectedLandmarks[entry.key];
      smoothed[entry.key] = previous == null
          ? entry.value
          : Offset.lerp(previous, entry.value, 0.35)!;
    }
    _smoothedCorrectedLandmarks = smoothed;
    return smoothed;
  }

  ExerciseType? get _countingExercise {
    if (_manualExercise != null) {
      return _manualExercise;
    }
    if (_trackerState == _TrackerState.countingReps) {
      return _lockedExercise;
    }
    return null;
  }

  ExercisePrediction? _guardExercisePrediction(
    ExercisePrediction? prediction,
    ExerciseType? heuristic,
    PoseFeatures features,
    bool hasBarbellCue,
  ) {
    final raw = prediction;
    if (raw == null) {
      return heuristic == null
          ? null
          : ExercisePrediction(exercise: heuristic, confidence: 0.62);
    }
    switch (raw.exercise) {
      case ExerciseType.deadlift:
        if (_isDeadliftSelectionGeometry(features, hasBarbellCue)) {
          return raw;
        }
        return null;
      case ExerciseType.pushup:
        if (_isPushupGeometry(features)) {
          return raw;
        }
        return null;
      case ExerciseType.squat:
        if (features.spineAngle > 65.0) {
          return null;
        }
        return raw;
    }
  }

  ExerciseType? _heuristicExercise(
    PoseFeatures features,
    bool hasBarbellCue,
  ) {
    if (_isPushupGeometry(features)) {
      return ExerciseType.pushup;
    }

    if (_isDeadliftSelectionGeometry(features, hasBarbellCue)) {
      return ExerciseType.deadlift;
    }

    if (features.avgKneeAngle < 145.0 && features.spineAngle < 50.0) {
      return ExerciseType.squat;
    }

    return null;
  }

  bool _isPushupGeometry(PoseFeatures features) {
    return features.spineAngle > 64.0 &&
        features.avgKneeAngle > 130.0 &&
        features.avgHipAngle > 130.0;
  }

  bool _isDeadliftSelectionGeometry(
    PoseFeatures features,
    bool hasBarbellCue,
  ) {
    return hasBarbellCue &&
        features.spineAngle >= 26.0 &&
        features.avgHipAngle <= 140.0 &&
        features.avgKneeAngle >= 112.0;
  }

  _SmoothedExercisePrediction? _smoothedExercisePrediction(
    ExercisePrediction? prediction,
  ) {
    if (prediction != null && prediction.confidence >= 0.35) {
      _exercisePredictionBuffer.add(prediction);
      if (_exercisePredictionBuffer.length > _exerciseWindowSize) {
        _exercisePredictionBuffer.removeAt(0);
      }
    }

    if (_exercisePredictionBuffer.isEmpty) {
      return null;
    }

    final scores = <ExerciseType, double>{};
    final counts = <ExerciseType, int>{};
    for (final item in _exercisePredictionBuffer) {
      scores[item.exercise] = (scores[item.exercise] ?? 0.0) + item.confidence;
      counts[item.exercise] = (counts[item.exercise] ?? 0) + 1;
    }

    var bestExercise = _exercisePredictionBuffer.last.exercise;
    var bestScore = -1.0;
    for (final entry in scores.entries) {
      if (entry.value > bestScore) {
        bestExercise = entry.key;
        bestScore = entry.value;
      }
    }

    final count = counts[bestExercise] ?? 0;
    final totalScore = scores.values.fold(0.0, (sum, value) => sum + value);
    final confidence = totalScore <= 0.0 ? 0.0 : bestScore / totalScore;
    final stable = count >= _stableExerciseFrameCount &&
        confidence >= _stableExerciseConfidence;
    _smoothedExerciseConfidence = confidence;

    return _SmoothedExercisePrediction(
      exercise: bestExercise,
      confidence: confidence,
      count: count,
      isStable: stable,
    );
  }

  void _applyTrackerState(_SmoothedExercisePrediction? smoothed) {
    if (_manualExercise != null) {
      _lockedExercise = _manualExercise;
      _detectedExercise = _manualExercise;
      _trackerState = _TrackerState.countingReps;
      return;
    }

    if (_trackerState == _TrackerState.countingReps) {
      return;
    }

    if (smoothed != null && smoothed.isStable) {
      _detectedExercise = smoothed.exercise;
      _activeExercise = smoothed.exercise;
      _trackerState = _TrackerState.exerciseDetected;
      if (_autoLockExercise) {
        _lockExercise(smoothed.exercise);
      }
    } else {
      _detectedExercise = null;
      _activeExercise = null;
      _trackerState = _TrackerState.detectingExercise;
    }
  }

  void _lockExercise(ExerciseType exercise) {
    _lockedExercise = exercise;
    _detectedExercise = exercise;
    _activeExercise = exercise;
    _trackerState = _TrackerState.countingReps;
    _phasePredictionBuffers[exercise]?.clear();
    _phasePrediction = 'unknown';
  }

  void _unlockExercise() {
    _lockedExercise = null;
    _detectedExercise = null;
    _activeExercise = null;
    _trackerState = _TrackerState.detectingExercise;
    _exercisePredictionBuffer.clear();
    _phasePrediction = 'unknown';
    _clearExerciseReview();
  }

  bool _smoothedBarCue(bool detected) {
    _barCueBuffer.add(detected);
    if (_barCueBuffer.length > 5) {
      _barCueBuffer.removeAt(0);
    }

    final trueCount = _barCueBuffer.where((value) => value).length;
    return trueCount >= 3;
  }

  String _guardPhasePrediction(
    ExerciseType exercise,
    String rawPrediction,
    PoseFeatures features,
  ) {
    switch (exercise) {
      case ExerciseType.squat:
        if (features.avgKneeAngle <= 118.0) {
          return exercise.downLabel;
        }
        if (features.avgKneeAngle >= 150.0) {
          return exercise.upLabel;
        }
        return rawPrediction.startsWith('squats_') ? rawPrediction : 'unknown';
      case ExerciseType.pushup:
        if (features.avgElbowAngle <= 110.0) {
          return exercise.downLabel;
        }
        if (features.avgElbowAngle >= 145.0) {
          return exercise.upLabel;
        }
        return rawPrediction.startsWith('pushups_') ? rawPrediction : 'unknown';
      case ExerciseType.deadlift:
        if (features.avgHipAngle <= 98.0 && features.spineAngle >= 20.0) {
          return exercise.downLabel;
        }
        if (features.avgHipAngle >= 142.0 &&
            features.avgKneeAngle >= 125.0 &&
            features.spineAngle <= 35.0) {
          return exercise.upLabel;
        }
        return rawPrediction.startsWith('deadlift_')
            ? rawPrediction
            : 'unknown';
    }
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
      final exercise = _countingExercise ?? _activeExercise;
      _repCounters[exercise]?.reset();
      _phasePredictionBuffers[exercise]?.clear();
      _phasePrediction = 'unknown';
      if (_manualExercise == null) {
        _lockedExercise = null;
        _detectedExercise = null;
        _trackerState = _TrackerState.detectingExercise;
        _exercisePredictionBuffer.clear();
      }
      _formFeedback = const FormFeedback(isGood: true, message: 'Ready');
      _poseCorrection = const PoseCorrection.none();
      _smoothedCorrectedLandmarks = {};
      _repLog.clear();
      _setStartedAt = null;
      _clearExerciseReview();
    });
  }

  /// End the current set: aggregate the captured reps, persist the session,
  /// run the gamification pipeline, advance goals, reset the counter, and show
  /// the result celebration. Purely additive — it reads the rep log and the
  /// current rep count, never mutates pipeline state.
  Future<void> _endSet() async {
    final exercise = _countingExercise ?? _activeExercise;
    final reps = _repCounters[exercise]?.reps ?? 0;
    if (exercise == null || reps == 0 || _savingSet) return;

    final startedAt = _setStartedAt ?? DateTime.now();
    final snaps = List<RepSnapshot>.of(_repLog);
    setState(() => _savingSet = true);

    final aggregates = FormScore.compute(snaps);
    final session = WorkoutSession(
      exercise: exercise,
      reps: reps,
      goodReps: aggregates.goodReps,
      formScore: aggregates.score,
      avgPrimaryAngle: aggregates.avgPrimaryAngle,
      depthVariance: aggregates.depthVariance,
      avgTempoSeconds: aggregates.avgTempoSeconds,
      avgSymmetry: aggregates.avgSymmetry,
      durationSeconds: DateTime.now().difference(startedAt).inSeconds,
      startedAt: startedAt,
      endedAt: DateTime.now(),
    );

    // A network call that hangs or a service that throws must never leave the
    // screen stuck on the saving state, so every step is bounded and caught.
    const saveTimeout = Duration(seconds: 12);
    AwardBundle? award;
    try {
      final sessions = context.read<SessionService>();
      final gamification = context.read<GamificationService>();
      final goals = context.read<GoalsService>();

      await sessions.saveSet(session).timeout(saveTimeout);
      final goalsCompleted =
          await goals.applySetProgress(session).timeout(saveTimeout);

      // Aggregate stats for badge/challenge evaluation.
      final totalReps = sessions.recent.fold<int>(0, (sum, s) => sum + s.reps);
      final totalSets = sessions.recent.length;
      final attempted = sessions.recent.map((s) => s.exercise).toSet();

      award = await gamification
          .onSetCompleted(
            session,
            totalReps: totalReps,
            totalSets: totalSets,
            exercisesAttempted: attempted,
            goalsCompleted: goalsCompleted,
          )
          .timeout(saveTimeout);
    } catch (e) {
      debugPrint('End set failed: $e');
    }

    if (!mounted) return;
    setState(() {
      _savingSet = false;
      _repLog.clear();
      _setStartedAt = null;
    });
    _resetCounter();
    if (award != null) {
      await _showSetResult(award, session);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Set of ${session.reps} ended, but progress could not be synced. '
            'Check your connection.',
          ),
        ),
      );
    }
  }

  Future<void> _showSetResult(AwardBundle award, WorkoutSession session) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF101010),
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.emoji_events,
                    color: Color(0xFFFFB020), size: 44),
                const SizedBox(height: 8),
                Text(
                  '${session.exercise.displayName} Set Complete',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '${session.reps} reps  |  Form score ${session.formScore.round()}',
                  style: const TextStyle(color: Colors.white70),
                ),
                const SizedBox(height: 16),
                Text(
                  '+${award.xpGained} XP',
                  style: const TextStyle(
                    fontSize: 34,
                    fontWeight: FontWeight.w900,
                    color: Color(0xFF18A058),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _ResultChip(
                      icon: Icons.local_fire_department,
                      label: '${award.streakNow} day streak',
                      color: const Color(0xFFFF6B35),
                    ),
                    _ResultChip(
                      icon: Icons.bolt,
                      label: 'Level ${award.level}',
                      color: const Color(0xFF4EA1FF),
                    ),
                    if (award.leveledUp)
                      const _ResultChip(
                        icon: Icons.arrow_upward,
                        label: 'Level up!',
                        color: Color(0xFF2EE66B),
                      ),
                    if (award.goalsCompleted > 0)
                      _ResultChip(
                        icon: Icons.flag,
                        label:
                            '${award.goalsCompleted} goal${award.goalsCompleted > 1 ? 's' : ''} done',
                        color: const Color(0xFF18A058),
                      ),
                    for (final badge in award.newBadges)
                      _ResultChip(
                        icon: Icons.military_tech,
                        label: badge.title,
                        color: const Color(0xFFFFB020),
                      ),
                    for (final c in award.completedChallenges)
                      _ResultChip(
                        icon: Icons.check_circle,
                        label: c.title,
                        color: const Color(0xFF9B6BFF),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF18A058),
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Done'),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _toggleExerciseLock() {
    setState(() {
      final lockedExercise = _countingExercise;
      if (lockedExercise != null) {
        _manualExercise = null;
        _unlockExercise();
        return;
      }

      final detectedExercise = _detectedExercise;
      if (detectedExercise != null) {
        _lockExercise(detectedExercise);
      }
    });
  }

  void _setExerciseMode(_ExerciseMode mode) {
    setState(() {
      switch (mode) {
        case _ExerciseMode.auto:
          _manualExercise = null;
          _lockedExercise = null;
          _detectedExercise = null;
          _activeExercise = null;
          _trackerState = _TrackerState.detectingExercise;
        case _ExerciseMode.squat:
          _manualExercise = ExerciseType.squat;
          _lockedExercise = ExerciseType.squat;
          _detectedExercise = ExerciseType.squat;
          _activeExercise = ExerciseType.squat;
          _trackerState = _TrackerState.countingReps;
        case _ExerciseMode.pushup:
          _manualExercise = ExerciseType.pushup;
          _lockedExercise = ExerciseType.pushup;
          _detectedExercise = ExerciseType.pushup;
          _activeExercise = ExerciseType.pushup;
          _trackerState = _TrackerState.countingReps;
        case _ExerciseMode.deadlift:
          _manualExercise = ExerciseType.deadlift;
          _lockedExercise = ExerciseType.deadlift;
          _detectedExercise = ExerciseType.deadlift;
          _activeExercise = ExerciseType.deadlift;
          _trackerState = _TrackerState.countingReps;
      }
      _exercisePredictionBuffer.clear();
      _barCueBuffer.clear();
      _phasePredictionBuffers.clear();
      for (final counter in _repCounters.values) {
        counter.reset();
      }
      _phasePrediction = 'unknown';
      _formFeedback = const FormFeedback(isGood: true, message: 'Ready');
      _poseCorrection = const PoseCorrection.none();
      _smoothedCorrectedLandmarks = {};
      _clearExerciseReview();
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

  void _showExerciseReview() {
    final frame = _completedReviewFrame;
    if (frame == null) {
      return;
    }

    final issueText = frame.issues.isEmpty
        ? 'Good form: the correct skeleton overlaps your skeleton.'
        : frame.issues.join('  |  ');

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF101010),
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${frame.exercise.displayName} Review',
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const _LegendDot(
                      color: Color(0xFFFF4D4D),
                      label: 'You',
                    ),
                    const SizedBox(width: 12),
                    const _LegendDot(
                      color: Color(0xFF2EE66B),
                      label: 'Correct',
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: _ExerciseReviewAnimation(
                    frame: frame,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  issueText,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFB8FFCC),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _statusText() {
    switch (_trackerState) {
      case _TrackerState.detectingExercise:
        return 'Detecting exercise';
      case _TrackerState.exerciseDetected:
        final exercise = _detectedExercise;
        return exercise == null
            ? 'Detecting exercise'
            : 'Exercise Detected: ${exercise.displayName}';
      case _TrackerState.countingReps:
        final exercise = _countingExercise;
        return exercise == null
            ? 'Lock exercise to count reps'
            : 'Locked: ${exercise.displayName}';
    }
  }

  void _logPipeline({
    required ExercisePrediction? rawExercise,
    required ExerciseType? heuristicExercise,
    required ExercisePrediction? guardedExercise,
    required _SmoothedExercisePrediction? smoothedExercise,
    required bool hasBarbellCue,
    required PhasePrediction rawPhase,
    required String phase,
    required int reps,
  }) {
    if (_frameIndex % 15 != 0) {
      return;
    }

    final locked = _countingExercise?.displayName ?? 'none';
    final rawExerciseText =
        rawExercise == null ? 'unknown' : rawExercise.exercise.displayName;
    final rawConfidence = rawExercise?.confidence ?? 0.0;
    final heuristicText = heuristicExercise?.displayName ?? 'none';
    final guardedText = guardedExercise == null
        ? 'ignored'
        : guardedExercise.exercise.displayName;
    final smoothedText = smoothedExercise == null
        ? 'unknown'
        : smoothedExercise.exercise.displayName;
    final smoothedCount = smoothedExercise?.count ?? 0;
    final smoothedConfidence =
        smoothedExercise?.confidence ?? _smoothedExerciseConfidence;
    final bufferText = _exercisePredictionBuffer
        .map((item) => item.exercise.shortName)
        .join(',');
    final stableText = smoothedExercise?.isStable == true
        ? smoothedExercise!.exercise.displayName
        : 'none';
    final activeText = _activeExercise?.displayName ?? 'none';
    final lockedText = _lockedExercise?.displayName ?? 'none';
    debugPrint(
      'PIPELINE state=${_trackerState.name} '
      'rawExercise=$rawExerciseText rawConf=${rawConfidence.toStringAsFixed(2)} '
      'heuristic=$heuristicText '
      'guardedExercise=$guardedText '
      'smoothedExercise=$smoothedText smoothConf=${smoothedConfidence.toStringAsFixed(2)} '
      'smoothCount=$smoothedCount '
      'buffer=[$bufferText] stable=$stableText active=$activeText '
      'locked=$lockedText counting=$locked rawPhase=${rawPhase.label} '
      'phaseConf=${rawPhase.confidence.toStringAsFixed(2)} '
      'stage=$phase reps=$reps bar=$hasBarbellCue',
    );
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
                      imageRotation:
                          _imageRotation ?? InputImageRotation.rotation0deg,
                      correctedLandmarks:
                          _poseCorrection.correctedLandmarks,
                      isGoodForm: _formFeedback.isGood,
                      mirrorHorizontally: false,
                    ),
                    child: const SizedBox.expand(),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    top: 12,
                    child: _TopBar(
                      reps: _repCounters[_countingExercise ?? _activeExercise]
                              ?.reps ??
                          0,
                      exercise: _activeExercise,
                      prediction: _phasePrediction,
                      bottomReached:
                          _repCounters[_countingExercise ?? _activeExercise]
                                  ?.bottomReached ??
                              false,
                      selectedMode: _selectedMode,
                      isLocked: _countingExercise != null,
                      canLock: _countingExercise != null ||
                          _detectedExercise != null,
                      canReview: _completedReviewFrame != null,
                      onLockToggle: _toggleExerciseLock,
                      onReview: _showExerciseReview,
                      onModeChanged: _setExerciseMode,
                      onReset: _resetCounter,
                      canEndSet: (_repCounters[_countingExercise ??
                                  _activeExercise]
                              ?.reps ??
                          0) >
                          0,
                      savingSet: _savingSet,
                      onEndSet: _endSet,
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
                      correction: _poseCorrection,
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

class _LegendDot extends StatelessWidget {
  const _LegendDot({
    required this.color,
    required this.label,
  });

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 5),
        Text(label),
      ],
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
    required this.isLocked,
    required this.canLock,
    required this.canReview,
    required this.onLockToggle,
    required this.onReview,
    required this.onModeChanged,
    required this.onReset,
    required this.canEndSet,
    required this.savingSet,
    required this.onEndSet,
  });

  final int reps;
  final ExerciseType? exercise;
  final String prediction;
  final bool bottomReached;
  final _ExerciseMode selectedMode;
  final bool isLocked;
  final bool canLock;
  final bool canReview;
  final VoidCallback onLockToggle;
  final VoidCallback onReview;
  final ValueChanged<_ExerciseMode> onModeChanged;
  final VoidCallback onReset;
  final bool canEndSet;
  final bool savingSet;
  final VoidCallback onEndSet;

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
                        '${exercise?.displayName.toUpperCase() ?? 'NO EXERCISE'} $reps',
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
                    tooltip: isLocked ? 'Unlock' : 'Lock detected exercise',
                    onPressed: canLock ? onLockToggle : null,
                    icon: Icon(isLocked ? Icons.lock : Icons.lock_open),
                  ),
                  IconButton(
                    tooltip: 'Review last rep',
                    onPressed: canReview ? onReview : null,
                    icon: const Icon(Icons.rate_review),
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
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: const Color(0xFF18A058),
                    disabledBackgroundColor: Colors.white12,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                  ),
                  onPressed: canEndSet && !savingSet ? onEndSet : null,
                  icon: savingSet
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.check_circle_outline, size: 18),
                  label: Text(savingSet ? 'Saving...' : 'End Set'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ResultChip extends StatelessWidget {
  const _ResultChip({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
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
    required this.correction,
    required this.features,
  });

  final String status;
  final ExerciseType? exercise;
  final FormFeedback feedback;
  final PoseCorrection correction;
  final PoseFeatures? features;

  @override
  Widget build(BuildContext context) {
    final featureText = _featureText();
    final correctionText = correction.issues.map(_issueText).toSet().join(
          '  |  ',
        );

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
              if (correctionText.isNotEmpty) ...[
                Text(
                  correctionText,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Color(0xFFB8FFCC),
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
              ],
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
      case null:
        return 'KNEE ${currentFeatures.avgKneeAngle.toStringAsFixed(0)}  '
            'ELBOW ${currentFeatures.avgElbowAngle.toStringAsFixed(0)}  '
            'HIP ${currentFeatures.avgHipAngle.toStringAsFixed(0)}';
    }
  }

  String _issueText(PoseCorrectionIssue issue) {
    final joints = issue.joints.map(_jointName).toSet().join('/');
    return joints.isEmpty ? issue.message : '$joints: ${issue.message}';
  }

  String _jointName(PoseLandmarkType joint) {
    switch (joint) {
      case PoseLandmarkType.leftShoulder:
      case PoseLandmarkType.rightShoulder:
        return 'Shoulders';
      case PoseLandmarkType.leftElbow:
      case PoseLandmarkType.rightElbow:
        return 'Elbows';
      case PoseLandmarkType.leftWrist:
      case PoseLandmarkType.rightWrist:
        return 'Wrists';
      case PoseLandmarkType.leftHip:
      case PoseLandmarkType.rightHip:
        return 'Hips';
      case PoseLandmarkType.leftKnee:
      case PoseLandmarkType.rightKnee:
        return 'Knees';
      case PoseLandmarkType.leftAnkle:
      case PoseLandmarkType.rightAnkle:
        return 'Ankles';
      default:
        return '';
    }
  }
}

class _ExerciseReviewAnimation extends StatefulWidget {
  const _ExerciseReviewAnimation({required this.frame});

  final _ExerciseReviewFrame frame;

  @override
  State<_ExerciseReviewAnimation> createState() =>
      _ExerciseReviewAnimationState();
}

class _ExerciseReviewAnimationState extends State<_ExerciseReviewAnimation>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    final frameCount = _totalFrameCount(widget.frame);
    final duration = widget.frame.frameInterval * frameCount;
    _controller = AnimationController(vsync: this, duration: duration)
      ..repeat();
  }

  @override
  void didUpdateWidget(covariant _ExerciseReviewAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.frame == widget.frame) {
      return;
    }
    final frameCount = _totalFrameCount(widget.frame);
    _controller
      ..duration = widget.frame.frameInterval * frameCount
      ..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: ColoredBox(
        color: Colors.black,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final userLandmarks = _sampleUserLandmarks(_controller.value);
            final correctLandmarks = _sampleCorrectLandmarks(_controller.value);
            return CustomPaint(
              painter: SkeletonReviewPainter(
                userLandmarks: userLandmarks,
                correctLandmarks: correctLandmarks,
                imageSize: widget.frame.imageSize,
                imageRotation: widget.frame.imageRotation,
              ),
              child: const SizedBox.expand(),
            );
          },
        ),
      ),
    );
  }

  int _totalFrameCount(_ExerciseReviewFrame frame) {
    final userCount = frame.userFrames.isEmpty ? 1 : frame.userFrames.length;
    final correctCount = frame.correctFrames.isEmpty ? 1 : frame.correctFrames.length;
    return math.max(userCount, correctCount);
  }

  Map<PoseLandmarkType, Offset> _sampleUserLandmarks(double progress) {
    return _sampleSequence(
      frames: widget.frame.userFrames,
      progress: progress,
      fallback: widget.frame.userLandmarks,
    );
  }

  Map<PoseLandmarkType, Offset> _sampleCorrectLandmarks(double progress) {
    return _sampleSequence(
      frames: widget.frame.correctFrames,
      progress: progress,
      fallback: widget.frame.correctLandmarks,
    );
  }

  Map<PoseLandmarkType, Offset> _sampleSequence({
    required List<Map<PoseLandmarkType, Offset>> frames,
    required double progress,
    required Map<PoseLandmarkType, Offset> fallback,
  }) {
    if (frames.isEmpty) {
      return fallback;
    }
    if (frames.length == 1) {
      return frames.first;
    }

    final clamped = progress.clamp(0.0, 0.999999);
    final scaled = clamped * (frames.length - 1);
    final baseIndex = scaled.floor();
    final nextIndex = math.min(baseIndex + 1, frames.length - 1);
    final t = scaled - baseIndex;
    return _interpolateFrames(frames[baseIndex], frames[nextIndex], t);
  }

  Map<PoseLandmarkType, Offset> _interpolateFrames(
    Map<PoseLandmarkType, Offset> a,
    Map<PoseLandmarkType, Offset> b,
    double t,
  ) {
    final keys = <PoseLandmarkType>{...a.keys, ...b.keys};
    final out = <PoseLandmarkType, Offset>{};
    for (final key in keys) {
      final start = a[key];
      final end = b[key];
      if (start != null && end != null) {
        out[key] = Offset.lerp(start, end, t)!;
      } else if (start != null) {
        out[key] = start;
      } else if (end != null) {
        out[key] = end;
      }
    }
    return out;
  }
}
