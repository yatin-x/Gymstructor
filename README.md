# Exercise Rep Counter

Flutter app source for live squat, push-up, and deadlift rep counting with ML Kit pose detection and ONNX inference.

## First-time setup

Install Flutter first. On Windows, the simplest path is:

1. Install Android Studio.
2. Install the Flutter SDK.
3. Add Flutter's `bin` folder to your `PATH`.
4. Run `flutter doctor` and fix the Android toolchain items it reports.

Then open PowerShell in this folder:

```powershell
cd "D:\FlutterProjects\squat_rep_counter_app"
```

Run:

```powershell
flutter pub get
flutter run
```

## Live Pipeline

The app processes each camera frame through:

1. ML Kit pose detection.
2. Exercise classification or manual Auto/SQ/PU/DL override.
3. Exercise-specific phase model.
4. Rep counter using the primary angle for that exercise.
5. Form checker with exercise-specific feedback and red/green skeleton overlay.

## Gates

1. Confirm the live primary angle first:
   - Squat: standing knee roughly 165 degrees, bottom roughly 85-125 degrees.
   - Push-up: top elbow roughly 155-175 degrees, bottom roughly 60-100 degrees.
   - Deadlift: top hip roughly 150-175 degrees, hinge roughly 60-100 degrees.
2. Confirm all ONNX models load during screen init.
3. Test each exercise in manual mode first, then Auto mode.
4. If Auto misses an exercise, add more samples and rerun `assets/ml/exercise_classifier.py`.

## Model Files

The app uses:

- `assets/ml/model/exercise_classifier.onnx`
- `assets/ml/model/exercise_classifier_meta.json`
- `assets/ml/model/squat_phase_model.onnx`
- `assets/ml/model/model_meta.json`
- `assets/ml/model/pushup_phase_model.onnx`
- `assets/ml/model/pushup_phase_meta.json`
- `assets/ml/model/deadlift_phase_model.onnx`
- `assets/ml/model/deadlift_phase_meta.json`
