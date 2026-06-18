# Squat Rep Counter

Flutter app source for live squat rep counting with ML Kit pose detection and an ONNX phase model.

## First-time setup

Install Flutter first. On Windows, the simplest path is:

1. Install Android Studio.
2. Install the Flutter SDK.
3. Add Flutter's `bin` folder to your `PATH`.
4. Run `flutter doctor` and fix the Android toolchain items it reports.

Then open PowerShell in this folder:

```powershell
cd "D:\GYM POST CORRECTION\squat_rep_counter_app"
```

Because this workspace did not have Flutter installed, generated Gradle/Xcode project files could not be created here. Generate them once:

```powershell
flutter create --platforms=android,ios .
```

Then run:

```powershell
flutter pub get
flutter run
```

If `flutter create` asks about overwriting files, keep the existing `lib/`, `assets/`, and `pubspec.yaml` content. If it overwrites platform permission files, compare these files and keep the camera permission entries:

- Android: `android/app/src/main/AndroidManifest.xml`
- iOS: `ios/Runner/Info.plist`

## Gates

1. Confirm the live average knee angle first.
   Standing should be roughly 165 degrees and a squat should be roughly 85-100 degrees.
2. Confirm ONNX loads once during screen init.
3. Do five slow squats and verify the counter lands on exactly five reps.

## Model files

The app uses:

- `assets/ml/squat_phase_model.onnx`
- `assets/ml/model_meta.json`

The tensor input order is read from `model_meta.json` and must stay exactly:

```text
left_knee_angle
right_knee_angle
left_hip_angle
right_hip_angle
spine_angle
avg_knee_angle
knee_symmetry
```
