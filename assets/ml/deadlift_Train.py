import cv2
import mediapipe as mp
import pandas as pd
import numpy as np
import math
import math
import os
import csv
import json
import joblib
from sklearn.ensemble import RandomForestClassifier
from sklearn.model_selection import StratifiedKFold, cross_val_score, train_test_split
from sklearn.preprocessing import LabelEncoder
from sklearn.metrics import classification_report
from skl2onnx import convert_sklearn
from skl2onnx.common.data_types import FloatTensorType


mp_pose = mp.solutions.pose
BASE_DIR = os.path.dirname(os.path.abspath(__file__))
VIDEOS_DIR = os.path.join(BASE_DIR, 'videos')
BAR_CUE_SCORE_THRESHOLD = 0.46
BAR_CUE_ROI = {
    'top': 0.24,
    'bottom': 0.68,
    'left': 0.08,
    'right': 0.92,
}

def compute_bar_cue_score(frame):
    """
    Heuristic barbell cue detector.

    Looks for long, mostly-horizontal line segments inside the torso band.
    Returns 0.0 when no plausible bar-like line is found.
    """
    height, width = frame.shape[:2]
    if height <= 0 or width <= 0:
        return 0.0

    top = int(height * BAR_CUE_ROI['top'])
    bottom = int(height * BAR_CUE_ROI['bottom'])
    left = int(width * BAR_CUE_ROI['left'])
    right = int(width * BAR_CUE_ROI['right'])
    roi = frame[top:bottom, left:right]
    if roi.size == 0:
        return 0.0

    gray = cv2.cvtColor(roi, cv2.COLOR_BGR2GRAY)
    blurred = cv2.GaussianBlur(gray, (5, 5), 0)
    edges = cv2.Canny(blurred, 40, 120)
    min_line_length = max(int(roi.shape[1] * 0.20), 40)
    lines = cv2.HoughLinesP(
        edges,
        1,
        np.pi / 180,
        threshold=45,
        minLineLength=min_line_length,
        maxLineGap=20,
    )
    if lines is None:
        return 0.0

    best_score = 0.0
    for line in lines[:, 0]:
        x1, y1, x2, y2 = line
        length = math.hypot(x2 - x1, y2 - y1)
        if length < min_line_length:
            continue

        angle = abs(math.degrees(math.atan2(y2 - y1, x2 - x1)))
        angle = min(angle, 180.0 - angle)
        if angle > 16.0:
            continue

        score = min(1.0, (length / roi.shape[1]) + 0.15)
        if score > best_score:
            best_score = score

    return best_score

def extract_landmarks_from_video(video_path, label, output_rows):
    cap = cv2.VideoCapture(video_path)
    frame_count = 0

    with mp_pose.Pose(
        min_detection_confidence=0.5,
        min_tracking_confidence=0.5
    ) as pose:
        while cap.isOpened():
            ret, frame = cap.read()
            if not ret:
                break
            frame_count += 1
            # Sample every 3rd frame — avoids redundant near-identical frames
            if frame_count % 3 != 0:
                continue

            rgb     = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
            results = pose.process(rgb)

            if results.pose_landmarks:
                bar_score = compute_bar_cue_score(frame)
                # Store as named columns matching the Kaggle dataset format
                row = {'label': label}
                landmark_names = [
                    'nose',
                    'left_eye_inner','left_eye','left_eye_outer',
                    'right_eye_inner','right_eye','right_eye_outer',
                    'left_ear','right_ear',
                    'mouth_left','mouth_right',
                    'left_shoulder','right_shoulder',
                    'left_elbow','right_elbow',
                    'left_wrist','right_wrist',
                    'left_pinky_1','right_pinky_1',
                    'left_index_1','right_index_1',
                    'left_thumb_2','right_thumb_2',
                    'left_hip','right_hip',
                    'left_knee','right_knee',
                    'left_ankle','right_ankle',
                    'left_heel','right_heel',
                    'left_foot_index','right_foot_index',
                ]
                for name, lm in zip(landmark_names,
                                    results.pose_landmarks.landmark):
                    row[f'x_{name}'] = lm.x
                    row[f'y_{name}'] = lm.y
                    row[f'z_{name}'] = lm.z
                row['bar_score'] = bar_score
                row['bar_visible'] = int(bar_score >= BAR_CUE_SCORE_THRESHOLD)
                output_rows.append(row)

    cap.release()
    print(f"  {os.path.basename(video_path)}: {frame_count} frames processed")

# Run extraction
all_rows = []
print(f"Working directory: {os.getcwd()}")
print(f"Script directory:  {BASE_DIR}")

for label, folder in [
    ('deadlift_up',   os.path.join(VIDEOS_DIR, 'deadlift_up')),
    ('deadlift_down', os.path.join(VIDEOS_DIR, 'deadlift_down')),
]:
    if not os.path.exists(folder):
        print(f"WARNING: folder not found: {folder}")
        continue
    for fname in os.listdir(folder):
        if fname.lower().endswith('.mp4'):
            print(f"Processing {label}: {fname}")
            extract_landmarks_from_video(
                os.path.join(folder, fname), label, all_rows
            )

if len(all_rows) == 0:
    raise RuntimeError(
        "No frames extracted. "
        "Create videos/deadlift_up/ and videos/deadlift_down/ "
        "with .mp4 files first."
    )

df = pd.DataFrame(all_rows)
landmarks_csv_path = os.path.join(BASE_DIR, 'deadlift_landmarks.csv')
df.to_csv(landmarks_csv_path, index=False)
print(f"\nSaved {landmarks_csv_path}: {len(df)} rows")
print(df['label'].value_counts())

# ─────────────────────────────────────────────────────────
# STEP 2: Angle computation — all functions self-contained
# ─────────────────────────────────────────────────────────
def compute_angle(ax, ay, bx, by, cx, cy):
    """Angle at joint B formed by A→B→C"""
    v1  = np.array([ax - bx, ay - by], dtype=float)
    v2  = np.array([cx - bx, cy - by], dtype=float)
    mag = np.linalg.norm(v1) * np.linalg.norm(v2)
    if mag < 1e-8:
        return 0.0
    return np.degrees(np.arccos(np.clip(np.dot(v1, v2) / mag, -1.0, 1.0)))

def compute_bar_cue_score(frame):
    """
    Heuristic barbell cue detector.

    Looks for long, mostly-horizontal line segments inside the torso band.
    Returns 0.0 when no plausible bar-like line is found.
    """
    height, width = frame.shape[:2]
    if height <= 0 or width <= 0:
        return 0.0

    top = int(height * BAR_CUE_ROI['top'])
    bottom = int(height * BAR_CUE_ROI['bottom'])
    left = int(width * BAR_CUE_ROI['left'])
    right = int(width * BAR_CUE_ROI['right'])
    roi = frame[top:bottom, left:right]
    if roi.size == 0:
        return 0.0

    gray = cv2.cvtColor(roi, cv2.COLOR_BGR2GRAY)
    blurred = cv2.GaussianBlur(gray, (5, 5), 0)
    edges = cv2.Canny(blurred, 40, 120)
    min_line_length = max(int(roi.shape[1] * 0.20), 40)
    lines = cv2.HoughLinesP(
        edges,
        1,
        np.pi / 180,
        threshold=45,
        minLineLength=min_line_length,
        maxLineGap=20,
    )
    if lines is None:
        return 0.0

    best_score = 0.0
    for line in lines[:, 0]:
        x1, y1, x2, y2 = line
        length = math.hypot(x2 - x1, y2 - y1)
        if length < min_line_length:
            continue

        angle = abs(math.degrees(math.atan2(y2 - y1, x2 - x1)))
        angle = min(angle, 180.0 - angle)
        if angle > 16.0:
            continue

        score = min(1.0, (length / roi.shape[1]) + 0.15)
        if score > best_score:
            best_score = score

    return best_score

def compute_spine_angle(row):
    """
    Corrected spine angle using absolute angle between
    spine vector and vertical — handles image coordinate
    wrapping by using atan2 instead of arccos.
    
    Returns 0° when upright, increases as torso leans forward.
    Valid range: 0–90°
    """
    mid_sh_x = (row['x_left_shoulder'] + row['x_right_shoulder']) / 2
    mid_sh_y = (row['y_left_shoulder'] + row['y_right_shoulder']) / 2
    mid_hp_x = (row['x_left_hip']      + row['x_right_hip'])      / 2
    mid_hp_y = (row['y_left_hip']      + row['y_right_hip'])      / 2

    # Vector from hip to shoulder
    vx = mid_sh_x - mid_hp_x
    vy = mid_sh_y - mid_hp_y  # negative when shoulder is above hip (normal)

    # atan2 gives angle from positive x-axis — convert to angle from vertical
    # vertical in image coords = (0, -1), so straight up = -90° from x-axis
    angle_from_x    = np.degrees(np.arctan2(vy, vx))      # -180 to 180
    angle_from_up   = abs(angle_from_x + 90)              # 0 = upright
    
    # Clamp to 0–90 range
    if angle_from_up > 90:
        angle_from_up = 180 - angle_from_up
    
    return abs(angle_from_up)
def compute_deadlift_angles(df):
    a = pd.DataFrame()

    # Hip angle: shoulder→hip→knee (PRIMARY signal for deadlift hinge)
    # deadlift_up   → hip angle ~160–175° (standing, hips extended)
    # deadlift_down → hip angle ~60–100°  (hinged forward)
    a['left_hip_angle'] = df.apply(lambda r: compute_angle(
        r['x_left_shoulder'],  r['y_left_shoulder'],
        r['x_left_hip'],       r['y_left_hip'],
        r['x_left_knee'],      r['y_left_knee']), axis=1)

    a['right_hip_angle'] = df.apply(lambda r: compute_angle(
        r['x_right_shoulder'], r['y_right_shoulder'],
        r['x_right_hip'],      r['y_right_hip'],
        r['x_right_knee'],     r['y_right_knee']), axis=1)

    # Knee angle: hip→knee→ankle (secondary — slight bend in deadlift)
    a['left_knee_angle'] = df.apply(lambda r: compute_angle(
        r['x_left_hip'],   r['y_left_hip'],
        r['x_left_knee'],  r['y_left_knee'],
        r['x_left_ankle'], r['y_left_ankle']), axis=1)

    a['right_knee_angle'] = df.apply(lambda r: compute_angle(
        r['x_right_hip'],   r['y_right_hip'],
        r['x_right_knee'],  r['y_right_knee'],
        r['x_right_ankle'], r['y_right_ankle']), axis=1)

    # Spine angle vs vertical
    # deadlift_up   → ~0–15°  (upright)
    # deadlift_down → ~30–60° (torso tilted forward)
    a['spine_angle'] = df.apply(compute_spine_angle, axis=1)

    # Derived features
    a['avg_hip_angle'] = (a['left_hip_angle'] + a['right_hip_angle']) / 2
    a['hip_symmetry']  = abs(a['left_hip_angle'] - a['right_hip_angle'])

    return a

# ─────────────────────────────────────────────────────────
# STEP 3: Compute + verify angles
# ─────────────────────────────────────────────────────────
print("\nComputing deadlift angles...")
angles = compute_deadlift_angles(df)
angles['label'] = df['label'].values
angles['bar_score'] = df['bar_score'].values
angles['bar_visible'] = df['bar_visible'].values

print("\nAngle stats per class:")
print(angles.groupby('label')[
    ['left_hip_angle','right_hip_angle','spine_angle','avg_hip_angle']
].agg(['mean','min','max']).round(1))

print("\nBar cue stats per class:")
print(angles.groupby('label')['bar_score'].agg(['mean', 'min', 'max']).round(3))

print("\nExpected:")
print("  deadlift_up   -> avg_hip ~160-175, spine ~0-15")
print("  deadlift_down -> avg_hip ~60-100,  spine ~30-60")

# Remove bad frames (MediaPipe tracking lost)
clean = angles[angles['avg_hip_angle'] > 20].copy()
removed = len(angles) - len(clean)
print(f"\nOutliers removed: {removed} rows ({100*removed/len(angles):.1f}%)")
print(f"Clean rows: {len(clean)}")
print(clean['label'].value_counts())

# ─────────────────────────────────────────────────────────
# STEP 4: Train
# ─────────────────────────────────────────────────────────
DEADLIFT_FEATURE_COLS = [
    'left_hip_angle',
    'right_hip_angle',
    'left_knee_angle',
    'right_knee_angle',
    'spine_angle',
    'avg_hip_angle',
    'hip_symmetry',
]

X = clean[DEADLIFT_FEATURE_COLS].values
le = LabelEncoder()
y  = le.fit_transform(clean['label'].values)

print(f"\nClass mapping: {dict(zip(le.classes_, le.transform(le.classes_)))}")

cv     = StratifiedKFold(n_splits=5, shuffle=True, random_state=42)
model  = RandomForestClassifier(n_estimators=100, max_depth=8, random_state=42)
scores = cross_val_score(model, X, y, cv=cv, scoring='accuracy')
print(f"CV Accuracy: {scores.mean():.3f} ± {scores.std():.3f}")

X_train, X_test, y_train, y_test = train_test_split(
    X, y, test_size=0.2, stratify=y, random_state=42
)
model.fit(X_train, y_train)
print(classification_report(y_test, model.predict(X_test),
                            target_names=le.classes_))

# ─────────────────────────────────────────────────────────
# STEP 5: Export
# ─────────────────────────────────────────────────────────
onnx_model = convert_sklearn(
    model,
    initial_types=[('float_input', FloatTensorType([None, len(DEADLIFT_FEATURE_COLS)]))]
)
onnx_output_path = os.path.join(BASE_DIR, 'deadlift_phase_model.onnx')
with open(onnx_output_path, 'wb') as f:
    f.write(onnx_model.SerializeToString())

# Derive thresholds from data
down_label = le.classes_[0]  # alphabetically first
up_label   = le.classes_[1]

# Verify which class is actually 'down' vs 'up'
down_mean = clean[clean['label'] == down_label]['avg_hip_angle'].mean()
up_mean   = clean[clean['label'] == up_label  ]['avg_hip_angle'].mean()
if down_mean > up_mean:
    down_label, up_label = up_label, down_label

meta = {
    'feature_cols'  : DEADLIFT_FEATURE_COLS,
    'classes'       : le.classes_.tolist(),
    'class_mapping' : {str(i): c for i, c in enumerate(le.classes_)},
    'bar_cue'       : {
        'score_threshold' : BAR_CUE_SCORE_THRESHOLD,
        'roi'             : BAR_CUE_ROI,
        'min_line_length_ratio': 0.20,
        'max_line_angle_degrees': 16.0,
    },
    'thresholds'    : {
        'bottom_hip_angle'  : float(
            clean[clean['label'] == down_label]['avg_hip_angle']
            .quantile(0.75).round(1)
        ),
        'standing_hip_angle': float(
            clean[clean['label'] == up_label]['avg_hip_angle']
            .quantile(0.25).round(1)
        ),
    },
    'cv_accuracy'   : float(scores.mean()),
    'n_train'       : int(len(X_train)),
    'n_test'        : int(len(X_test)),
}

meta_output_path = os.path.join(BASE_DIR, 'deadlift_phase_meta.json')
with open(meta_output_path, 'w') as f:
    json.dump(meta, f, indent=2)

pkl_output_path = os.path.join(BASE_DIR, 'deadlift_phase_model.pkl')
joblib.dump(model, pkl_output_path)

print("\nSaved:")
print(f"  {onnx_output_path}")
print(f"  {meta_output_path}")
print(f"  {pkl_output_path}")
print(f"\nmeta: {json.dumps(meta, indent=2)}")