import 'dart:async';
import 'dart:io';
import 'dart:ui';

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:permission_handler/permission_handler.dart';

import '../camera/input_image_converter.dart';
import '../logic/form_checker.dart';
import '../logic/rep_counter.dart';
import '../ml/angle_calculator.dart';
import '../ml/model_metadata.dart';
import '../ml/squat_phase_classifier.dart';
import '../widgets/pose_overlay_painter.dart';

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
  final _predictionBuffer = <String>[];

  CameraDescription? _camera;
  CameraController? _cameraController;
  PoseDetector? _poseDetector;
  SquatPhaseClassifier? _classifier;
  RepCounter? _repCounter;

  Pose? _pose;
  Size? _imageSize;
  SquatFeatures? _features;
  FormFeedback _formFeedback = const FormFeedback(
    isGood: true,
    message: 'Ready',
  );

  String _status = 'Starting';
  String _prediction = 'unknown';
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
    _classifier?.dispose();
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

      final metadata = await ModelMetadata.load();
      final classifier = SquatPhaseClassifier(metadata: metadata);
      await classifier.init();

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
      _classifier = classifier;
      _repCounter = RepCounter(bottomKneeAngle: metadata.bottomKneeAngle);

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
      debugPrint('Squat counter setup failed: $error');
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
    final classifier = _classifier;
    final repCounter = _repCounter;

    if (camera == null ||
        controller == null ||
        poseDetector == null ||
        classifier == null ||
        repCounter == null) {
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

    final rawPrediction = await classifier.classify(features);
    if (rawPrediction != 'unknown') {
      _predictionBuffer.add(rawPrediction);
      if (_predictionBuffer.length > 3) {
        _predictionBuffer.removeAt(0);
      }
    }

    final prediction = _majorityPrediction();
    final phase = repCounter.update(prediction, features.avgKneeAngle);
    final formFeedback = _formChecker.check(features, phase);

    if (!mounted) {
      return;
    }

    setState(() {
      _pose = pose;
      _imageSize = Size(image.width.toDouble(), image.height.toDouble());
      _features = features;
      _prediction = prediction;
      _formFeedback = formFeedback;
      _status = 'Live';
    });
  }

  String _majorityPrediction() {
    if (_predictionBuffer.isEmpty) {
      return _prediction;
    }

    var best = _predictionBuffer.first;
    var bestCount = 0;
    for (final candidate in _predictionBuffer.toSet()) {
      final count = _predictionBuffer.where((item) => item == candidate).length;
      if (count > bestCount) {
        best = candidate;
        bestCount = count;
      }
    }
    return best;
  }

  void _resetCounter() {
    setState(() {
      _repCounter?.reset();
      _predictionBuffer.clear();
      _prediction = 'unknown';
      _formFeedback = const FormFeedback(isGood: true, message: 'Ready');
    });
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
                      reps: _repCounter?.reps ?? 0,
                      prediction: _prediction,
                      bottomReached: _repCounter?.bottomReached ?? false,
                      onReset: _resetCounter,
                    ),
                  ),
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: _BottomBar(
                      status: _status,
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
    required this.prediction,
    required this.bottomReached,
    required this.onReset,
  });

  final int reps;
  final String prediction;
  final bool bottomReached;
  final VoidCallback onReset;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(8),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          height: 82,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          color: Colors.black.withValues(alpha: 0.48),
          child: Row(
            children: [
              Expanded(
                child: FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: Text(
                    'REPS $reps',
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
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
      width: 118,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: active ? const Color(0xFF18A058) : Colors.white10,
        borderRadius: BorderRadius.circular(8),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          label.replaceAll('squats_', '').toUpperCase(),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.status,
    required this.feedback,
    required this.features,
  });

  final String status;
  final FormFeedback feedback;
  final SquatFeatures? features;

  @override
  Widget build(BuildContext context) {
    final featureText = features == null
        ? 'KNEE --  SPINE --'
        : 'KNEE ${features!.avgKneeAngle.toStringAsFixed(0)}  '
            'L ${features!.leftKneeAngle.toStringAsFixed(0)}  '
            'R ${features!.rightKneeAngle.toStringAsFixed(0)}  '
            'SPINE ${features!.spineAngle.toStringAsFixed(0)}';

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
}
