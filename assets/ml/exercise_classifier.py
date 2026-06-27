import json
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import classification_report
from sklearn.model_selection import StratifiedKFold, cross_val_score, train_test_split
from sklearn.preprocessing import LabelEncoder, StandardScaler
from skl2onnx import convert_sklearn
from skl2onnx.common.data_types import FloatTensorType

BASE_DIR = Path(__file__).resolve().parent
DATASET_DIR = BASE_DIR / "dataset"
MODEL_DIR = BASE_DIR / "model"
DEADLIFT_LANDMARKS_PATH = BASE_DIR / "deadlift_landmarks.csv"

MODEL_DIR.mkdir(parents=True, exist_ok=True)

LANDMARK_NAMES = [
    "nose",
    "left_eye_inner",
    "left_eye",
    "left_eye_outer",
    "right_eye_inner",
    "right_eye",
    "right_eye_outer",
    "left_ear",
    "right_ear",
    "mouth_left",
    "mouth_right",
    "left_shoulder",
    "right_shoulder",
    "left_elbow",
    "right_elbow",
    "left_wrist",
    "right_wrist",
    "left_pinky_1",
    "right_pinky_1",
    "left_index_1",
    "right_index_1",
    "left_thumb_2",
    "right_thumb_2",
    "left_hip",
    "right_hip",
    "left_knee",
    "right_knee",
    "left_ankle",
    "right_ankle",
    "left_heel",
    "right_heel",
    "left_foot_index",
    "right_foot_index",
]

EXERCISE_FEATURE_COLS = [
    "left_knee_angle",
    "right_knee_angle",
    "left_hip_angle",
    "right_hip_angle",
    "left_elbow_angle",
    "right_elbow_angle",
    "left_shoulder_angle",
    "right_shoulder_angle",
    "spine_angle",
    "avg_knee_angle",
    "knee_symmetry",
    "avg_hip_angle",
    "hip_symmetry",
    "avg_elbow_angle",
    "elbow_symmetry",
]


def compute_angle(ax, ay, bx, by, cx, cy):
    v1 = np.array([ax - bx, ay - by], dtype=float)
    v2 = np.array([cx - bx, cy - by], dtype=float)
    mag = np.linalg.norm(v1) * np.linalg.norm(v2)
    if mag < 1e-8:
        return 0.0
    return np.degrees(np.arccos(np.clip(np.dot(v1, v2) / mag, -1.0, 1.0)))


def compute_spine_angle(row):
    mid_sh_x = (row["x_left_shoulder"] + row["x_right_shoulder"]) / 2
    mid_sh_y = (row["y_left_shoulder"] + row["y_right_shoulder"]) / 2
    mid_hp_x = (row["x_left_hip"] + row["x_right_hip"]) / 2
    mid_hp_y = (row["y_left_hip"] + row["y_right_hip"]) / 2

    vx = mid_sh_x - mid_hp_x
    vy = mid_sh_y - mid_hp_y
    angle_from_x = np.degrees(np.arctan2(vy, vx))
    angle_from_up = abs(angle_from_x + 90)
    if angle_from_up > 90:
        angle_from_up = 180 - angle_from_up
    return abs(angle_from_up)


def compute_angle_features(df):
    features = pd.DataFrame(index=df.index)

    features["left_knee_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_left_hip"],
            r["y_left_hip"],
            r["x_left_knee"],
            r["y_left_knee"],
            r["x_left_ankle"],
            r["y_left_ankle"],
        ),
        axis=1,
    )
    features["right_knee_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_right_hip"],
            r["y_right_hip"],
            r["x_right_knee"],
            r["y_right_knee"],
            r["x_right_ankle"],
            r["y_right_ankle"],
        ),
        axis=1,
    )
    features["left_hip_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_left_shoulder"],
            r["y_left_shoulder"],
            r["x_left_hip"],
            r["y_left_hip"],
            r["x_left_knee"],
            r["y_left_knee"],
        ),
        axis=1,
    )
    features["right_hip_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_right_shoulder"],
            r["y_right_shoulder"],
            r["x_right_hip"],
            r["y_right_hip"],
            r["x_right_knee"],
            r["y_right_knee"],
        ),
        axis=1,
    )
    features["left_elbow_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_left_shoulder"],
            r["y_left_shoulder"],
            r["x_left_elbow"],
            r["y_left_elbow"],
            r["x_left_wrist"],
            r["y_left_wrist"],
        ),
        axis=1,
    )
    features["right_elbow_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_right_shoulder"],
            r["y_right_shoulder"],
            r["x_right_elbow"],
            r["y_right_elbow"],
            r["x_right_wrist"],
            r["y_right_wrist"],
        ),
        axis=1,
    )
    features["left_shoulder_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_left_hip"],
            r["y_left_hip"],
            r["x_left_shoulder"],
            r["y_left_shoulder"],
            r["x_left_elbow"],
            r["y_left_elbow"],
        ),
        axis=1,
    )
    features["right_shoulder_angle"] = df.apply(
        lambda r: compute_angle(
            r["x_right_hip"],
            r["y_right_hip"],
            r["x_right_shoulder"],
            r["y_right_shoulder"],
            r["x_right_elbow"],
            r["y_right_elbow"],
        ),
        axis=1,
    )
    features["spine_angle"] = df.apply(compute_spine_angle, axis=1)
    features["avg_knee_angle"] = (
        features["left_knee_angle"] + features["right_knee_angle"]
    ) / 2
    features["knee_symmetry"] = (
        features["left_knee_angle"] - features["right_knee_angle"]
    ).abs()
    features["avg_hip_angle"] = (
        features["left_hip_angle"] + features["right_hip_angle"]
    ) / 2
    features["hip_symmetry"] = (
        features["left_hip_angle"] - features["right_hip_angle"]
    ).abs()
    features["avg_elbow_angle"] = (
        features["left_elbow_angle"] + features["right_elbow_angle"]
    ) / 2
    features["elbow_symmetry"] = (
        features["left_elbow_angle"] - features["right_elbow_angle"]
    ).abs()

    return features


def to_exercise(label):
    label = label.lower()
    if "squat" in label:
        return "squat"
    if "pushup" in label or "push" in label:
        return "pushup"
    if "deadlift" in label:
        return "deadlift"
    return None


def load_training_rows():
    landmarks_path = DATASET_DIR / "landmarks.csv"
    labels_path = DATASET_DIR / "labels.csv"
    if not landmarks_path.exists():
        raise FileNotFoundError(f"Missing dataset file: {landmarks_path}")
    if not labels_path.exists():
        raise FileNotFoundError(f"Missing dataset file: {labels_path}")
    if not DEADLIFT_LANDMARKS_PATH.exists():
        raise FileNotFoundError(f"Missing dataset file: {DEADLIFT_LANDMARKS_PATH}")

    landmarks_df = pd.read_csv(landmarks_path)
    labels_df = pd.read_csv(labels_path)
    base_df = landmarks_df.copy()
    base_df["exercise"] = labels_df["pose"].map(to_exercise)
    base_df = base_df[base_df["exercise"].isin(["squat", "pushup"])].copy()

    deadlift_df = pd.read_csv(DEADLIFT_LANDMARKS_PATH)
    deadlift_df["exercise"] = deadlift_df["label"].map(to_exercise)
    deadlift_df = deadlift_df[deadlift_df["exercise"] == "deadlift"].copy()

    required_cols = [f"{axis}_{name}" for axis in ("x", "y", "z") for name in LANDMARK_NAMES]
    missing_cols = [
        col for col in required_cols if col not in base_df.columns or col not in deadlift_df.columns
    ]
    if missing_cols:
        raise ValueError(f"Missing landmark columns: {missing_cols[:5]}")

    return pd.concat(
        [
            base_df[required_cols + ["exercise"]],
            deadlift_df[required_cols + ["exercise"]],
        ],
        ignore_index=True,
    )


rows = load_training_rows()
angles = compute_angle_features(rows)
labels = rows["exercise"].values

valid = angles[EXERCISE_FEATURE_COLS].notna().all(axis=1)
angles = angles[valid].copy()
labels = labels[valid.values]

print("Exercise class distribution:")
for name, count in pd.Series(labels).value_counts().sort_index().items():
    print(f"  {name}: {count}")

scaler = StandardScaler()
X = scaler.fit_transform(angles[EXERCISE_FEATURE_COLS].values)
label_encoder = LabelEncoder()
y = label_encoder.fit_transform(labels)

cv = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
model = RandomForestClassifier(n_estimators=200, max_depth=10, random_state=42)
scores = cross_val_score(model, X, y, cv=cv, scoring="accuracy")
print(f"\nExercise classifier CV: {scores.mean():.3f} +/- {scores.std():.3f}")

X_train, X_test, y_train, y_test = train_test_split(
    X, y, test_size=0.2, stratify=y, random_state=42
)
model.fit(X_train, y_train)
report = classification_report(
    y_test, model.predict(X_test), target_names=label_encoder.classes_
)
print(report)

onnx_model = convert_sklearn(
    model,
    initial_types=[("float_input", FloatTensorType([None, len(EXERCISE_FEATURE_COLS)]))],
)

onnx_path = MODEL_DIR / "exercise_classifier.onnx"
meta_path = MODEL_DIR / "exercise_classifier_meta.json"
classification_report_path = MODEL_DIR / "classification_report.txt"
model_pkl_path = MODEL_DIR / "exercise_classifier.pkl"
scaler_pkl_path = MODEL_DIR / "exercise_scaler.pkl"

with open(onnx_path, "wb") as f:
    f.write(onnx_model.SerializeToString())

meta = {
    "feature_cols": EXERCISE_FEATURE_COLS,
    "classes": label_encoder.classes_.tolist(),
    "class_mapping": {
        str(i): label for i, label in enumerate(label_encoder.classes_)
    },
    "scaler": {
        "mean": scaler.mean_.tolist(),
        "scale": scaler.scale_.tolist(),
        "feature_cols": EXERCISE_FEATURE_COLS,
    },
    "cv_accuracy": float(scores.mean()),
    "n_train": int(len(X_train)),
    "n_test": int(len(X_test)),
}
with open(meta_path, "w") as f:
    json.dump(meta, f, indent=2)

with open(classification_report_path, "w") as f:
    f.write(report)

joblib.dump(model, model_pkl_path)
joblib.dump(scaler, scaler_pkl_path)

print("\nSaved:")
print(f"  {onnx_path}")
print(f"  {meta_path}")
print(f"  {classification_report_path}")
print(f"  {model_pkl_path}")
print(f"  {scaler_pkl_path}")
