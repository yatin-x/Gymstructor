import pandas as pd
import numpy as np
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import StratifiedKFold, cross_val_score, train_test_split
from sklearn.preprocessing import LabelEncoder, StandardScaler
from sklearn.metrics import classification_report
import joblib
import json
from pathlib import Path
from skl2onnx import convert_sklearn
from skl2onnx.common.data_types import FloatTensorType

BASE_DIR = Path(__file__).resolve().parent
DATASET_DIR = BASE_DIR / 'dataset'
MODEL_DIR = BASE_DIR / 'model'

MODEL_DIR.mkdir(parents=True, exist_ok=True)

landmarks_path = DATASET_DIR / 'landmarks.csv'
labels_path = DATASET_DIR / 'labels.csv'

if not landmarks_path.exists():
    raise FileNotFoundError(f'Missing dataset file: {landmarks_path}')
if not labels_path.exists():
    raise FileNotFoundError(f'Missing dataset file: {labels_path}')

landmarks_df = pd.read_csv(landmarks_path)
labels_df = pd.read_csv(labels_path)

# ── Features: normalized x,y,z for all 33 landmarks ──────────────
x_cols = [c for c in landmarks_df.columns if c.startswith('x_')]
y_cols = [c for c in landmarks_df.columns if c.startswith('y_')]
z_cols = [c for c in landmarks_df.columns if c.startswith('z_')]
feature_cols = x_cols + y_cols + z_cols   # 99 features

X_raw = landmarks_df[feature_cols].values
y_raw = labels_df['pose'].values

# Normalize per-column (landmark coords are pixel values)
scaler = StandardScaler()
X = scaler.fit_transform(X_raw)

# Map 10 classes → 3 exercise labels
def to_exercise(label):
    label = label.lower()
    if 'squat'   in label: return 'squat'
    if 'deadlift'in label: return 'deadlift'
    if 'pushup'  in label or 'push' in label: return 'pushup'
    if 'pullup'  in label or 'pull' in label: return 'pullup'
    if 'situp'   in label or 'sit'  in label: return 'situp'
    if 'jumping' in label: return 'jumping_jack'
    return label

y_exercise = np.array([to_exercise(l) for l in y_raw])
print("Exercise class distribution:")
unique, counts = np.unique(y_exercise, return_counts=True)
for u, c in zip(unique, counts):
    print(f"  {u}: {c}")

le_exercise = LabelEncoder()
y_enc = le_exercise.fit_transform(y_exercise)

# ── Train ─────────────────────────────────────────────────────────
cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
model = RandomForestClassifier(n_estimators=150, max_depth=12, random_state=42)
scores = cross_val_score(model, X, y_enc, cv=cv, scoring='accuracy')
print(f"\nExercise classifier CV: {scores.mean():.3f} ± {scores.std():.3f}")

X_train, X_test, y_train, y_test = train_test_split(
    X, y_enc, test_size=0.2, stratify=y_enc, random_state=42)
model.fit(X_train, y_train)
print(classification_report(y_test, model.predict(X_test),
                            target_names=le_exercise.classes_))

# ── Save scaler params (Flutter reconstructs normalization in Dart) ─
scaler_meta = {
    'mean' : scaler.mean_.tolist(),
    'scale': scaler.scale_.tolist(),
    'feature_cols': feature_cols,
}

# ── Export ONNX ───────────────────────────────────────────────────
onnx_path = MODEL_DIR / 'exercise_classifier.onnx'
meta_path = MODEL_DIR / 'exercise_classifier_meta.json'
classification_report_path = MODEL_DIR / 'classification_report.txt'
model_pkl_path = MODEL_DIR / 'exercise_classifier.pkl'
scaler_pkl_path = MODEL_DIR / 'exercise_scaler.pkl'

initial_type = [('float_input', FloatTensorType([None, len(feature_cols)]))]
onnx_model   = convert_sklearn(model, initial_types=initial_type)
with open(onnx_path, 'wb') as f:
    f.write(onnx_model.SerializeToString())

meta = {
    'feature_cols'  : feature_cols,
    'classes'       : le_exercise.classes_.tolist(),
    'class_mapping' : {str(i): c for i, c in enumerate(le_exercise.classes_)},
    'scaler'        : scaler_meta,
    'cv_accuracy'   : float(scores.mean()),
}
with open(meta_path, 'w') as f:
    json.dump(meta, f, indent=2)

with open(classification_report_path, 'w') as f:
    f.write(classification_report(y_test, model.predict(X_test), target_names=le_exercise.classes_))

joblib.dump(model, model_pkl_path)
joblib.dump(scaler, scaler_pkl_path)
print(f"Saved: {onnx_path}")
print(f"Saved: {meta_path}")
print(f"Saved: {classification_report_path}")
print(f"Saved: {model_pkl_path}")
print(f"Saved: {scaler_pkl_path}")