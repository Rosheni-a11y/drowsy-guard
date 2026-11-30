enum DrowsinessState { alert, warning, danger, noFace }

class DrowsinessStateMachine {
  DrowsinessState _state = DrowsinessState.alert;
  DrowsinessState get state => _state;

  DateTime? _eyesClosedSince;
  DateTime? _headDownSince;
  DateTime? _noFaceSince;
  DateTime? _eyesOpenSince;
  DateTime? _headTiltSince;
  DateTime? _headTurnSince;
  List<DateTime> _yawnTimestamps = [];
  bool _wasYawning = false;
  DateTime? _warningSince;

  // Thresholds (in seconds)
  static const double warningThreshold = 0.8;
  static const double dangerThreshold = 2.0;
  static const double headDownThreshold = 1.5;
  static const double noFaceThreshold = 2.0;
  static const double recoveryThreshold = 0.5;

  // Hysteresis: eyes "close" below 0.4, only "open" above 0.55
  // This prevents flickering around the threshold
  static const double eyeCloseThreshold = 0.4;
  static const double eyeOpenThreshold = 0.55;
  bool _eyesCurrentlyClosed = false;

  // Smoothing: average last N readings
  static const int smoothingWindow = 4;
  final List<double> _eyeHistory = [];

  double get smoothedEyeValue =>
      _eyeHistory.isEmpty ? 1.0 : _eyeHistory.reduce((a, b) => a + b) / _eyeHistory.length;

  // Head angles — these are absolute thresholds
  // Normal head X is around 5-15, so down is below -20, back is above 30
  static const double headDownAngle = -20.0;
  static const double headBackAngle = 30.0;
  static const double headTiltAngle = 15.0;
  static const double headTurnAngle = 20.0;
  static const double yawnThreshold = 2;
  static const double yawnWindowSeconds = 30;

  void update({
    required bool faceDetected,
    double? leftEyeOpen,
    double? rightEyeOpen,
    double? headX,
    double? headY,
    double? headZ,
    bool isMouthOpen = false,
    DateTime? now,
  }) {
    final time = now ?? DateTime.now();

    // No face detected — likely head dropped or turned away
    if (!faceDetected) {
      _eyesClosedSince = null;
      _headDownSince = null;
      _eyesOpenSince = null;

      _noFaceSince ??= time;
      final noFaceDuration = time.difference(_noFaceSince!).inMilliseconds / 1000;

      if (noFaceDuration >= noFaceThreshold) {
        // No face for 2 seconds is suspicious — treat as warning
        if (_state == DrowsinessState.warning) {
          final wd = _warningSince != null
              ? time.difference(_warningSince!).inMilliseconds / 1000
              : 0.0;
          if (wd >= dangerThreshold) {
            _state = DrowsinessState.danger;
          }
        } else if (_state != DrowsinessState.danger) {
          _warningSince ??= time;
          _state = DrowsinessState.warning;
        }
      }
      return;
    }

    // Face is detected — recover from noFace immediately
    _noFaceSince = null;

    final leftOpen = leftEyeOpen ?? 0.0;
    final rightOpen = rightEyeOpen ?? 0.0;
    final bestEye = leftOpen > rightOpen ? leftOpen : rightOpen;

    // Smooth eye readings
    _eyeHistory.add(bestEye);
    if (_eyeHistory.length > smoothingWindow) {
      _eyeHistory.removeAt(0);
    }
    final smoothedEye = _eyeHistory.reduce((a, b) => a + b) / _eyeHistory.length;

    // Hysteresis: once closed, stays closed until clearly open
    if (_eyesCurrentlyClosed) {
      if (smoothedEye > eyeOpenThreshold) {
        _eyesCurrentlyClosed = false;
      }
    } else {
      if (smoothedEye < eyeCloseThreshold) {
        _eyesCurrentlyClosed = true;
      }
    }
    final eyesClosed = _eyesCurrentlyClosed;

    // Head positions
    final xAngle = headX ?? 0.0;
    final headDown = xAngle < headDownAngle;
    final headBack = xAngle > headBackAngle;
    final headTilted = (headZ ?? 0).abs() > headTiltAngle;
    final headTurned = (headY ?? 0).abs() > headTurnAngle;
    final anyHeadProblem = headDown || headBack || headTilted || headTurned;

    // Track eyes
    if (eyesClosed) {
      _eyesClosedSince ??= time;
      _eyesOpenSince = null;
    } else {
      _eyesClosedSince = null;
      _eyesOpenSince ??= time;
    }

    // Track head down/back
    if (headDown || headBack) {
      _headDownSince ??= time;
    } else {
      _headDownSince = null;
    }

    // Track head tilt
    if (headTilted) {
      _headTiltSince ??= time;
    } else {
      _headTiltSince = null;
    }

    // Track head turn
    if (headTurned) {
      _headTurnSince ??= time;
    } else {
      _headTurnSince = null;
    }

    // Track yawns
    if (isMouthOpen && !_wasYawning) {
      _yawnTimestamps.add(time);
    }
    _wasYawning = isMouthOpen;
    _yawnTimestamps.removeWhere(
      (t) => time.difference(t).inSeconds > yawnWindowSeconds,
    );

    // Calculate durations
    final eyesClosedDuration = _eyesClosedSince != null
        ? time.difference(_eyesClosedSince!).inMilliseconds / 1000
        : 0.0;

    final headDownDuration = _headDownSince != null
        ? time.difference(_headDownSince!).inMilliseconds / 1000
        : 0.0;

    final eyesOpenDuration = _eyesOpenSince != null
        ? time.difference(_eyesOpenSince!).inMilliseconds / 1000
        : 0.0;

    final headTiltDuration = _headTiltSince != null
        ? time.difference(_headTiltSince!).inMilliseconds / 1000
        : 0.0;

    final headTurnDuration = _headTurnSince != null
        ? time.difference(_headTurnSince!).inMilliseconds / 1000
        : 0.0;

    final yawningFrequently = _yawnTimestamps.length >= yawnThreshold;

    final warningDuration = _warningSince != null
        ? time.difference(_warningSince!).inMilliseconds / 1000
        : 0.0;

    // Should we warn?
    final shouldWarn = eyesClosedDuration >= warningThreshold ||
        headDownDuration >= headDownThreshold ||
        headTiltDuration >= headDownThreshold ||
        headTurnDuration >= headDownThreshold ||
        yawningFrequently;

    // State transitions
    if (shouldWarn || _state == DrowsinessState.warning || _state == DrowsinessState.danger) {
      if (_state == DrowsinessState.alert) {
        _warningSince = time;
        _state = DrowsinessState.warning;
      } else if (_state == DrowsinessState.warning && warningDuration >= dangerThreshold) {
        _state = DrowsinessState.danger;
      }

      // Recovery: eyes must be open AND head must be normal
      if (!eyesClosed && !anyHeadProblem && eyesOpenDuration >= recoveryThreshold) {
        _state = DrowsinessState.alert;
        _warningSince = null;
      }
    }
  }

  void reset() {
    _state = DrowsinessState.alert;
    _eyesClosedSince = null;
    _headDownSince = null;
    _noFaceSince = null;
    _eyesOpenSince = null;
    _headTiltSince = null;
    _headTurnSince = null;
    _yawnTimestamps = [];
    _wasYawning = false;
    _warningSince = null;
    _eyesCurrentlyClosed = false;
    _eyeHistory.clear();
  }
}
