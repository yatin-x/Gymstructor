import json
from pathlib import Path

import joblib
import numpy as np
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import classification_report
from sklearn.model_selection import StratifiedKFold, cross_val_score, train_test_split
from sklearn.preprocessing import LabelEncoder
from skl2onnx import convert_sklearn
from skl2onnx.common.data_types import FloatTensorType

BASE_DIR = Path(__file__).resolve().parent
DATASET_DIR = BASE_DIR / 'dataset'


def resolve_dataset_file(*candidate_names):
    for candidate_name in candidate_names:
        candidate_path = DATASET_DIR / candidate_name
        if candidate_path.exists():
            return candidate_path
    raise FileNotFoundError(
        f"Missing dataset file in {DATASET_DIR}: {', '.join(candidate_names)}"
    )


landmarks_path = resolve_dataset_file('landmarks.csv', 'landmark.csv')
labels_path = resolve_dataset_file('labels.csv', 'lables.csv')

landmarks_df = pd.read_csv(landmarks_path)
labels_df = pd.read_csv(labels_path)

# ── Angle formula ─────────────────────────────────────────────────
def compute_angle(ax, ay, bx, by, cx, cy):
    v1  = np.array([ax-bx, ay-by], dtype=float)
    v2  = np.array([cx-bx, cy-by], dtype=float)
    mag = np.linalg.norm(v1) * np.linalg.norm(v2)
    if mag < 1e-8: return 0.0
    return np.degrees(np.arccos(np.clip(np.dot(v1,v2)/mag, -1.0, 1.0)))

def compute_pushup_angles(df):
    a = pd.DataFrame()
    # Elbow: shoulder→elbow→wrist (PRIMARY signal)
    a['left_elbow_angle'] = df.apply(lambda r: compute_angle(
        r['x_left_shoulder'],r['y_left_shoulder'],
        r['x_left_elbow'],   r['y_left_elbow'],
        r['x_left_wrist'],   r['y_left_wrist']), axis=1)
    a['right_elbow_angle'] = df.apply(lambda r: compute_angle(
        r['x_right_shoulder'],r['y_right_shoulder'],
        r['x_right_elbow'],   r['y_right_elbow'],
        r['x_right_wrist'],   r['y_right_wrist']), axis=1)
    # Shoulder: hip→shoulder→elbow
    a['left_shoulder_angle'] = df.apply(lambda r: compute_angle(
        r['x_left_hip'],     r['y_left_hip'],
        r['x_left_shoulder'],r['y_left_shoulder'],
        r['x_left_elbow'],   r['y_left_elbow']), axis=1)
    a['right_shoulder_angle'] = df.apply(lambda r: compute_angle(
        r['x_right_hip'],     r['y_right_hip'],
        r['x_right_shoulder'],r['y_right_shoulder'],
        r['x_right_elbow'],   r['y_right_elbow']), axis=1)
    # Hip angle (body plank check)
    a['left_hip_angle'] = df.apply(lambda r: compute_angle(
        r['x_left_shoulder'],r['y_left_shoulder'],
        r['x_left_hip'],     r['y_left_hip'],
        r['x_left_knee'],    r['y_left_knee']), axis=1)
    # Derived
    a['avg_elbow_angle']    = (a['left_elbow_angle'] + a['right_elbow_angle']) / 2
    a['elbow_symmetry']     = abs(a['left_elbow_angle'] - a['right_elbow_angle'])
    return a

PUSHUP_FEATURE_COLS = [
    'left_elbow_angle', 'right_elbow_angle',
    'left_shoulder_angle', 'right_shoulder_angle',
    'left_hip_angle',
    'avg_elbow_angle', 'elbow_symmetry',
]

# Filter push-up rows only
pushup_mask = labels_df['pose'].str.lower().str.contains('push')
df_push     = landmarks_df[pushup_mask.values].copy()
labels_push = labels_df[pushup_mask.values]['pose'].values
print(f"Push-up rows: {len(df_push)}")
print(pd.Series(labels_push).value_counts())

angles_push = compute_pushup_angles(df_push)
angles_push['label'] = labels_push

# Sanity check
print("\nElbow angle per class:")
print(angles_push.groupby('label')['avg_elbow_angle']
      .agg(['mean','min','max']).round(1))
print("Expected: pushups_down ~60-90°, pushups_up ~155-175°")

# Remove outliers
clean = angles_push[angles_push['avg_elbow_angle'] > 15].copy()

X_p = clean[PUSHUP_FEATURE_COLS].values
y_p = LabelEncoder().fit_transform(clean['label'].values)
le_p = LabelEncoder()
le_p.fit(clean['label'].values)
y_p = le_p.transform(clean['label'].values)

model_p = RandomForestClassifier(n_estimators=100, max_depth=8, random_state=42)
scores_p = cross_val_score(model_p, X_p, y_p,
                           cv=StratifiedKFold(5, shuffle=True, random_state=42))
print(f"\nPush-up phase CV accuracy: {scores_p.mean():.3f} ± {scores_p.std():.3f}")

X_tr, X_te, y_tr, y_te = train_test_split(X_p, y_p, test_size=0.2,
                                           stratify=y_p, random_state=42)
model_p.fit(X_tr, y_tr)
print(classification_report(y_te, model_p.predict(X_te),
                            target_names=le_p.classes_))

# Export
onnx_p = convert_sklearn(model_p,
    initial_types=[('float_input', FloatTensorType([None, len(PUSHUP_FEATURE_COLS)]))])
with open('pushup_phase_model.onnx', 'wb') as f:
    f.write(onnx_p.SerializeToString())

meta_p = {
    'feature_cols' : PUSHUP_FEATURE_COLS,
    'classes'      : le_p.classes_.tolist(),
    'class_mapping': {str(i): c for i, c in enumerate(le_p.classes_)},
    'thresholds'   : {
        'bottom_elbow_angle'  : float(clean[clean['label']==le_p.classes_[0]]
                                    ['avg_elbow_angle'].quantile(0.75).round(1)),
        'standing_elbow_angle': float(clean[clean['label']==le_p.classes_[1]]
                                    ['avg_elbow_angle'].quantile(0.25).round(1)),
    },
    'cv_accuracy': float(scores_p.mean()),
}
with open('pushup_phase_meta.json', 'w') as f:
    json.dump(meta_p, f, indent=2)
joblib.dump(model_p, 'pushup_phase_model.pkl')
print("Saved: pushup_phase_model.onnx + pushup_phase_meta.json")