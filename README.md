# Drowsy Guard

Real-time driver drowsiness detection app built with Flutter and FastAPI. Uses the phone's front camera to monitor the driver's face and alerts them when signs of drowsiness are detected.

## Features

- **Dual detection pipeline** — on-device ML Kit for real-time alerts + server-side MediaPipe Face Mesh for precise EAR/MAR analysis
- **Real-time face detection** using Google ML Kit
- **Server-side face analysis** using OpenCV + MediaPipe (468-landmark Face Mesh)
- **Eye Aspect Ratio (EAR)** calculation from MediaPipe landmarks for accurate eye closure detection
- **Mouth Aspect Ratio (MAR)** calculation for yawn detection
- **Eye closure detection** with hysteresis and smoothing to prevent false alarms
- **Head position monitoring** — detects head tilt, turn, and nodding off
- **Multi-level alerts** — warning (yellow + beep) and danger (red + alarm + vibration)
- **Drowsiness state machine** — transitions between alert, warning, danger, and no-face states
- **Trip history** — logs drowsiness events to the backend and displays them
- **Dockerized backend** with CI/CD pipeline

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Mobile App | Flutter (Dart) |
| Face Detection (on-device) | Google ML Kit |
| Face Analysis (server) | OpenCV + MediaPipe Face Mesh |
| Backend API | FastAPI (Python) |
| Containerization | Docker |
| CI/CD | GitHub Actions |
| Registry | GitHub Container Registry |

## Architecture

```
+-------------------+       HTTP        +-------------------+
|                   |  POST /events     |                   |
|   Flutter App     | ----------------> |   FastAPI Backend  |
|   (Android)       |  GET /events      |   (Docker)        |
|                   |  POST /analyze    |                   |
|                   | <---------------- |                   |
+-------------------+                   +-------------------+
        |                                       |
        v                                       v
  Google ML Kit                     OpenCV + MediaPipe Face Mesh
  - Face detection                  - 468 facial landmarks
  - Eye probability                 - EAR (Eye Aspect Ratio)
  - Head Euler angles               - MAR (Mouth Aspect Ratio)
  - Mouth landmarks                 - In-memory event storage
```

## Project Structure

```
drowsy-guard/
├── lib/
│   ├── main.dart                    # App entry with bottom navigation
│   ├── logic/
│   │   └── drowsiness_state_machine.dart  # Core detection logic
│   ├── screens/
│   │   ├── camera_screen.dart       # Camera feed + alerts
│   │   └── trip_screen.dart         # Trip history display
│   └── services/
│       ├── face_detector_service.dart  # ML Kit wrapper
│       └── event_service.dart       # HTTP client for backend
├── backend/
│   ├── app/
│   │   ├── main.py                  # FastAPI endpoints
│   │   └── analysis.py              # MediaPipe face analysis (EAR/MAR)
│   ├── tests/
│   │   └── test_main.py             # API tests (pytest)
│   ├── Dockerfile
│   ├── .dockerignore
│   └── requirements.txt
├── assets/sounds/
│   ├── beep.wav                     # Warning sound
│   └── alarm.wav                    # Danger alarm
├── test/
│   ├── drowsiness_state_machine_test.dart  # Unit tests
│   └── widget_test.dart
├── .github/workflows/
│   ├── ci.yml                       # Runs tests on push/PR
│   └── cd.yml                       # Builds Docker image on merge to main
└── docker-compose.yml
```

## Setup

### Prerequisites

- Flutter SDK (stable channel)
- Python 3.12
- Docker Desktop (optional, for containerized backend)
- Android device with front camera

### Flutter App

```bash
flutter pub get
flutter run --android-skip-build-dependency-validation
```

### Backend (local)

```bash
cd backend
pip install -r requirements.txt
uvicorn app.main:app --reload
```

API docs available at `http://localhost:8000/docs`

### Backend (Docker)

```bash
docker compose up --build
```

### Running Tests

```bash
# Flutter tests
flutter test

# Backend tests
cd backend
pytest -v
```

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Health check |
| POST | `/events` | Log a drowsiness event |
| GET | `/events` | List all events (newest first) |
| POST | `/analyze` | Analyze a camera frame (multipart JPEG) — returns EAR, MAR, eyes_closed, yawning |

### Event Types

- `eyes_closed` — Eyes closed for extended period
- `head_down` — Head tilted down or turned away
- `no_face` — No face detected by camera

## Detection Thresholds

| Parameter | Value | Description |
|-----------|-------|-------------|
| Warning | 0.8s | Eyes closed triggers warning |
| Danger | 2.0s | Warning persists triggers danger |
| Head down | 1.5s | Head angle below -20 degrees |
| No face | 2.0s | No face detected triggers warning |
| Recovery | 0.5s | Eyes open + head normal to recover |
| Eye close | < 0.4 | Eye probability to trigger close |
| Eye open | > 0.55 | Eye probability to trigger open (hysteresis) |
| Yawn | 2 in 30s | Yawn count in time window |

## Screenshots

<!-- Add your screenshots here -->
<!-- ![Monitor Screen](screenshots/monitor.png) -->
<!-- ![Trip History](screenshots/trip_history.png) -->
<!-- ![Warning State](screenshots/warning.png) -->
<!-- ![Danger State](screenshots/danger.png) -->

## Known Limitations

- ML Kit eye detection is less reliable with glasses (right eye often reads ~0.00)
- Eye probability may report false high values when head is tilted down
- Backend uses in-memory storage (data lost on restart)
- Real phone testing requires PC and phone on same WiFi network

## Future Improvements

- ~~OpenCV or YOLO integration for better eye/yawn detection with glasses~~ ✅ Done
- SQLite/PostgreSQL for persistent event storage
- Driver profile and trip summaries
- Cloud deployment (AWS/GCP)

## License

This project is part of an academic assignment.
