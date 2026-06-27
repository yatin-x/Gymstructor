import onnx
import os

models = [
    "exercise_classifier.onnx",
    "squat_phase_model.onnx",
    "pushup_phase_model.onnx",
    "deadlift_phase_model.onnx",
]

for m in models:
    path = os.path.join("assets", "ml", "model", m)   # adjust if needed
    model = onnx.load(path)
    print(f"{m}")
    print(" IR version :", model.ir_version)
    print(" Opset      :", model.opset_import[0].version)
    print()