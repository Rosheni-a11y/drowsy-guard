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

  bool get isHeadDown => _headDownSince != null;
  bool get isHeadTilted => _headTiltSince != null;
  bool get isHeadTurned => _headTurnSince != null;
  bool get isYawning => _wasYawning;
  bool get isEyesClosed => _eyesCurrentlyClosed;

  // Drowsiness score: 0.0 (fully alert) to 1.0 (very drowsy)
  double get drowsinessScore {
    double score = 0.0;
    final eyeVal = smoothedEyeValue;
    if (eyeVal < eyeCloseThreshold) {
      score += 0.4;
    } else if (eyeVal < eyeOpenThreshold) {
      score += 0.2;
    }
    if (_yawnTimestamps.length >= yawnWarningThreshold) score += 0.3;
    if (_headDownSince != null) score += 0.2;
    if (serverEyesClosed) score += 0.1;
    return score.clamp(0.0, 1.0);
  }

  // Head angles — these are absolute thresholds
  // Normal head X is around 5-15, so down is below -20, back is above 30
  static const double headDownAngle = -10.0;
  static const double headBackAngle = 18.0;
  static const double headTiltAngle = 25.0;
  static const double headTurnAngle = 30.0;
  static const int yawnWarningThreshold = 2;
  static const int yawnDangerThreshold = 3;
  static const double yawnWindowSeconds = 30;

  // Server-side analysis results (updated externally)
  double? serverEar;
  double? serverMar;
  bool serverEyesClosed = false;
  bool serverYawning = false;

  void updateServerResults({
    double? ear,
    double? mar,
    bool eyesClosed = false,
    bool yawning = false,
  }) {
    serverEar = ear;
    serverMar = mar;
    serverEyesClosed = eyesClosed;
    serverYawning = yawning;
  }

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

    // No face detected — grace period then escalate (driver may be nodding off)
    if (!faceDetected) {
      _noFaceSince ??= time;
      final noFaceDuration = time.difference(_noFaceSince!).inMilliseconds / 1000;
      if (noFaceDuration < 1.0) {
        return;
      }
      _eyesClosedSince = null;
      _headDownSince = null;
      _eyesOpenSince = null;
      _state = DrowsinessState.noFace;
      return;
    }

    // Face is detected — recover from noFace
    if (_noFaceSince != null) {
      final noFaceDuration = time.difference(_noFaceSince!).inMilliseconds / 1000;
      _noFaceSince = null;
      // Only reset if noFace lasted past the grace period (state actually changed due to noFace)
      if (noFaceDuration >= 1.0) {
        _eyeHistory.clear();
        _eyesCurrentlyClosed = false;
        _state = DrowsinessState.alert;
        _warningSince = null;
      }
    }

    final leftOpen = (leftEyeOpen != null && leftEyeOpen >= 0) ? leftEyeOpen : null;
    final rightOpen = (rightEyeOpen != null && rightEyeOpen >= 0) ? rightEyeOpen : null;
    double bestEye;
    if (leftOpen != null && rightOpen != null) {
      bestEye = leftOpen > rightOpen ? leftOpen : rightOpen;
    } else if (leftOpen != null) {
      bestEye = leftOpen;
    } else if (rightOpen != null) {
      bestEye = rightOpen;
    } else {
      bestEye = 1.0;
    }

    // If server EAR is available, blend it with ML Kit for better accuracy
    // Server EAR range ~0.15-0.35, ML Kit eye prob ~0.0-1.0
    // Convert server EAR to ML Kit scale: EAR 0.21 ≈ eyes closed (0.0), EAR 0.30+ ≈ open (1.0)
    if (serverEar != null) {
      final normalizedServerEye = ((serverEar! - 0.15) / 0.20).clamp(0.0, 1.0);
      bestEye = bestEye * 0.7 + normalizedServerEye * 0.3;
    }

    // Head positions — check before eye smoothing
    final xAngle = headX ?? 0.0;
    final headDown = xAngle < headDownAngle;
    final headBack = xAngle > headBackAngle;
    final headTilted = (headZ ?? 0).abs() > headTiltAngle;
    final headTurned = (headY ?? 0).abs() > headTurnAngle;
    final anyHeadProblem = headDown || headBack || headTilted || headTurned;

    // When head is down or back, eyes aren't visible — force closed
    if (headDown || headBack) {
      bestEye = 0.1;
    }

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

    // Combine yawn detection from both sources
    final isYawning = isMouthOpen || serverYawning;

    // Track yawns
    if (isYawning && !_wasYawning) {
      _yawnTimestamps.add(time);
    }
    _wasYawning = isYawning;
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

    final yawningFrequently = _yawnTimestamps.length >= yawnWarningThreshold;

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

      // Recovery: eyes open AND head normal for 0.5s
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
    serverEar = null;
    serverMar = null;
    serverEyesClosed = false;
    serverYawning = false;
  }
}
