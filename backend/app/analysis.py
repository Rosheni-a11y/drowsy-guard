import cv2
import numpy as np
import mediapipe as mp
from scipy.spatial import distance as dist

mp_face_mesh = mp.solutions.face_mesh
face_mesh = mp_face_mesh.FaceMesh(
    static_image_mode=True,
    max_num_faces=1,
    refine_landmarks=True,
    min_detection_confidence=0.5,
)

# MediaPipe landmark indices for EAR calculation
LEFT_EYE = [362, 385, 387, 263, 373, 380]
RIGHT_EYE = [33, 160, 158, 133, 153, 144]

# Mouth landmarks for MAR (mouth aspect ratio)
UPPER_LIP = [13]
LOWER_LIP = [14]
LEFT_MOUTH = [78]
RIGHT_MOUTH = [308]
UPPER_INNER = [82, 312]
LOWER_INNER = [87, 317]


def eye_aspect_ratio(landmarks, indices, w, h):
    pts = [(landmarks[i].x * w, landmarks[i].y * h) for i in indices]
    v1 = dist.euclidean(pts[1], pts[5])
    v2 = dist.euclidean(pts[2], pts[4])
    h_dist = dist.euclidean(pts[0], pts[3])
    if h_dist == 0:
        return 0.0
    return (v1 + v2) / (2.0 * h_dist)


def mouth_aspect_ratio(landmarks, w, h):
    upper = (landmarks[13].x * w, landmarks[13].y * h)
    lower = (landmarks[14].x * w, landmarks[14].y * h)
    left = (landmarks[78].x * w, landmarks[78].y * h)
    right = (landmarks[308].x * w, landmarks[308].y * h)
    upper_inner_l = (landmarks[82].x * w, landmarks[82].y * h)
    upper_inner_r = (landmarks[312].x * w, landmarks[312].y * h)
    lower_inner_l = (landmarks[87].x * w, landmarks[87].y * h)
    lower_inner_r = (landmarks[317].x * w, landmarks[317].y * h)

    v1 = dist.euclidean(upper_inner_l, lower_inner_l)
    v2 = dist.euclidean(upper_inner_r, lower_inner_r)
    v3 = dist.euclidean(upper, lower)
    h_dist = dist.euclidean(left, right)
    if h_dist == 0:
        return 0.0
    return (v1 + v2 + v3) / (3.0 * h_dist)


def analyze_frame(image_bytes: bytes) -> dict:
    nparr = np.frombuffer(image_bytes, np.uint8)
    frame = cv2.imdecode(nparr, cv2.IMREAD_COLOR)

    if frame is None:
        return {"error": "Could not decode image"}

    h, w = frame.shape[:2]
    rgb = cv2.cvtColor(frame, cv2.COLOR_BGR2RGB)
    results = face_mesh.process(rgb)

    if not results.multi_face_landmarks:
        return {
            "face_detected": False,
            "left_ear": None,
            "right_ear": None,
            "avg_ear": None,
            "mar": None,
            "eyes_closed": False,
            "yawning": False,
        }

    landmarks = results.multi_face_landmarks[0].landmark

    left_ear = eye_aspect_ratio(landmarks, LEFT_EYE, w, h)
    right_ear = eye_aspect_ratio(landmarks, RIGHT_EYE, w, h)
    avg_ear = (left_ear + right_ear) / 2.0
    mar = mouth_aspect_ratio(landmarks, w, h)

    return {
        "face_detected": True,
        "left_ear": round(left_ear, 3),
        "right_ear": round(right_ear, 3),
        "avg_ear": round(avg_ear, 3),
        "mar": round(mar, 3),
        "eyes_closed": avg_ear < 0.21,
        "yawning": mar > 0.6,
    }
