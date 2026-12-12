# Drowsy Guard

Real-time driver drowsiness detection app built with Flutter and FastAPI. Uses the phone's front camera to monitor the driver's face and alerts them when signs of drowsiness are detected.

## Features

- **Real-time face detection** using Google ML Kit (on-device)
- **Eye closure detection** with hysteresis and smoothing to prevent false alarms
- **Head position monitoring** — detects head tilt, turn, and nodding off
- **Yawn detection** via mouth landmark distance
- **Multi-level alerts** — warning (yellow + beep) and danger (red + alarm + vibration)
- **Drowsiness state machine** — transitions between alert, warning, danger, and no-face states
- **Trip sessions** — start/stop trips to group drowsiness events together
- **Trip history** — expandable cards showing events per trip with drowsiness habit summaries
- **Server-side analysis** — optional frame analysis via FastAPI backend for enhanced detection
- **Configurable server URL** — connect to cloud (Render) or local backend
- **Animated splash screen** with glowing shield icon
- **Custom app icon** — shield with drowsy driver silhouette

## Tech Stack

| Layer | Technology |
|-------|-----------|
| Mobile App | Flutter (Dart) |
| Face Detection | Google ML Kit (on-device) |
| Backend API | FastAPI (Python) |
| Database | SQLite (aiosqlite + SQLAlchemy async) |
| Hosting | Render (free tier) |
| CI/CD | GitHub Actions |

## Architecture

```
+-------------------+       HTTP        +-------------------+
|                   |  POST /events     |                   |
|   Flutter App     | ----------------> |   FastAPI Backend  |
|   (Android)       |  GET /trips       |   (Render / Local) |
|                   | <---------------- |                   |
+-------------------+                   +-------------------+
        |                                       |
        v                                       v
  Google ML Kit                          SQLite database
  - Face detection                       - Event persistence
  - Eye probability                      - Trip sessions
  - Head Euler angles
  - Mouth landmarks
```

## Project Structure

```
drowsy-guard/
├── lib/
│   ├── main.dart                    # App entry with splash screen
│   ├── logic/
│   │   └── drowsiness_state_machine.dart  # Core detection logic
│   ├── screens/
│   │   ├── camera_screen.dart       # Camera feed + alerts + trip control
│   │   ├── trip_screen.dart         # Trip history (expandable cards)
│   │   ├── settings_screen.dart     # Server URL configuration
│   │   └── splash_screen.dart       # Animated splash screen
│   └── services/
│       ├── face_detector_service.dart  # ML Kit wrapper
│       └── event_service.dart       # HTTP client for backend
├── backend/
│   ├── app/
│   │   └── main.py                  # FastAPI endpoints + SQLAlchemy models
│   ├── tests/
│   │   └── test_main.py             # API tests (pytest)
│   ├── render.yaml                  # Render deployment config
│   └── requirements.txt
├── assets/
│   ├── sounds/
│   │   ├── beep.wav                 # Warning sound
│   │   └── alarm.wav                # Danger alarm
│   └── icon/
│       ├── app_icon.png             # App icon
│       └── app_icon_foreground.png  # Adaptive icon foreground
├── android/app/
│   ├── proguard-rules.pro           # ML Kit keep rules
│   └── build.gradle.kts
├── test/
│   ├── drowsiness_state_machine_test.dart
│   └── widget_test.dart
└── .github/workflows/
    ├── ci.yml                       # Tests on push/PR
    └── cd.yml                       # Docker build on merge to main
```

## Setup

### Prerequisites

- Flutter SDK (stable channel)
- Python 3.12+
- Android device with front camera

### Flutter App

```bash
flutter pub get
flutter run
```

### Backend (local)

```bash
cd backend
pip install -r requirements.txt
uvicorn app.main:app --reload --host 0.0.0.0
```

API docs available at `http://localhost:8000/docs`

### Backend (cloud)

The backend is deployed on Render at:
```
https://drowsy-guard-mmxw.onrender.com
```

This is the default server URL in the app. The free tier sleeps after 15 minutes of inactivity — the first request after sleep takes ~30 seconds to wake up.

### Connecting the App

- **Cloud (default)**: The app connects to the Render URL automatically
- **Local server**: Go to Settings, enter your local server URL (e.g. `http://192.168.1.100:8000`), or use Auto-Find to discover it on your network

### Running Tests

```bash
# Flutter tests
flutter test

# Backend tests
cd backend
pytest -v
```

### Building Release APK

```bash
flutter build apk --release
```

The APK is generated at `build/app/outputs/flutter-apk/app-release.apk`.

Release APKs are also available on the [GitHub Releases](https://github.com/Rosheni-Bolonne/drowsy-guard/releases) page.

## API Endpoints

| Method | Endpoint | Description |
|--------|----------|-------------|
| GET | `/health` | Health check |
| POST | `/events` | Log a drowsiness event |
| GET | `/events` | List all events (newest first) |
| POST | `/trips` | Start a new trip |
| PUT | `/trips/{id}/end` | End an active trip |
| GET | `/trips` | List all trips with their events |
| POST | `/analyze` | Analyze a camera frame (server-side) |

### Event Types

- `eyes_closed` — Eyes closed for extended period
- `head_down` — Head tilted down (nodding off)
- `head_tilt` — Head tilted sideways
- `head_turn` — Head turned away from road
- `yawning` — Yawn detected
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

## Known Limitations

- ML Kit eye detection is less reliable with glasses (right eye often reads ~0.00)
- Eye probability may report false high values when head is tilted down
- Render free tier: server sleeps after 15 min inactivity, first request takes ~30s
- Real phone testing with local server requires PC and phone on same WiFi network

## License

This project is part of an academic assignment.
