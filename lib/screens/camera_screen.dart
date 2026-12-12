import 'dart:async';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:image/image.dart' as img;
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:vibration/vibration.dart';
import 'package:permission_handler/permission_handler.dart';
import '../services/face_detector_service.dart';
import '../logic/drowsiness_state_machine.dart';
import '../services/event_service.dart';

class CameraScreen extends StatefulWidget {
  const CameraScreen({super.key});

  @override
  State<CameraScreen> createState() => _CameraScreenState();
}

class _CameraScreenState extends State<CameraScreen> {
  CameraController? _controller;
  CameraDescription? _camera;
  bool _isReady = false;
  String _error = '';

  final FaceDetectorService _detectorService = FaceDetectorService();
  final DrowsinessStateMachine _stateMachine = DrowsinessStateMachine();
  final AudioPlayer _alarmPlayer = AudioPlayer();
  final EventService _eventService = EventService();

  String _stateLabel = 'Initializing...';
  String _stateDetail = '';
  String _serverStatus = '';
  Color _backgroundColor = Colors.green;
  DrowsinessState _lastState = DrowsinessState.alert;
  DateTime _lastUiUpdate = DateTime.now();
  DateTime? _eventStartTime;
  Timer? _serverAnalysisTimer;
  bool _isAnalyzing = false;
  CameraImage? _latestFrame;
  bool _isTripActive = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
    final status = await Permission.camera.request();
    if (!status.isGranted) {
      setState(() => _error = 'Camera permission denied. Please enable it in Settings.');
      return;
    }

    final cameras = await availableCameras();

    _camera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _controller = CameraController(
      _camera!,
      ResolutionPreset.medium,
      imageFormatGroup: ImageFormatGroup.nv21,
    );

    try {
      await _controller!.initialize();
      if (mounted) {
        setState(() => _isReady = true);
        _startDetection();
      }
    } catch (e) {
      setState(() => _error = 'Camera error: $e');
    }
  }

  void _startDetection() {
    _startServerAnalysis();
    _controller!.startImageStream((image) {
      _latestFrame = image;
      _detectorService.processImage(image, _camera!).then((faces) {
        if (!mounted) return;
        _processMLKitFaces(faces);
      });
    });
  }

  void _processMLKitFaces(List<Face> faces) {
    final stateNames = {
      DrowsinessState.alert: 'All Clear',
      DrowsinessState.warning: 'Warning - Stay Alert!',
      DrowsinessState.danger: 'DANGER - Wake Up!',
      DrowsinessState.noFace: 'No Face Detected',
    };

    if (faces.isEmpty) {
      _stateMachine.update(faceDetected: false);
      _handleState(_stateMachine.state);
      _throttledSetState(() {
        _stateLabel = stateNames[_stateMachine.state] ?? 'No Face Detected';
        _stateDetail = 'Position your face in the camera';
      });
      return;
    }

    final face = faces.first;
    final leftEye = face.leftEyeOpenProbability ?? -1;
    final rightEye = face.rightEyeOpenProbability ?? -1;
    final headX = face.headEulerAngleX ?? 0;
    final headY = face.headEulerAngleY ?? 0;
    final headZ = face.headEulerAngleZ ?? 0;

    bool isMouthOpen = false;
    final noseBase = face.landmarks[FaceLandmarkType.noseBase];
    final bottomMouth = face.landmarks[FaceLandmarkType.bottomMouth];
    final leftEar = face.landmarks[FaceLandmarkType.leftEar];
    final rightEar = face.landmarks[FaceLandmarkType.rightEar];
    if (noseBase != null && bottomMouth != null) {
      final mouthDist = (bottomMouth.position.y - noseBase.position.y).abs();
      double faceWidth = 200.0;
      if (leftEar != null && rightEar != null) {
        faceWidth = (rightEar.position.x - leftEar.position.x).abs().toDouble();
      }
      isMouthOpen = mouthDist > faceWidth * 0.38;
    }

    _stateMachine.update(
      faceDetected: true,
      leftEyeOpen: leftEye,
      rightEyeOpen: rightEye,
      headX: headX,
      headY: headY,
      headZ: headZ,
      isMouthOpen: isMouthOpen,
    );

    _handleState(_stateMachine.state);

    _throttledSetState(() {
      _stateLabel = stateNames[_stateMachine.state] ?? '';
      final parts = <String>[
        if (isMouthOpen) 'Yawning',
        if (_serverStatus.isNotEmpty) _serverStatus,
      ];
      _stateDetail = parts.join(' · ');
    });
  }

  Uint8List? _convertNV21toJPEG(CameraImage image) {
    try {
      final width = image.width;
      final height = image.height;
      final yPlane = image.planes[0].bytes;
      final uvPlane = image.planes[1].bytes;

      final imgLib = img.Image(width: width, height: height);
      for (int y = 0; y < height; y++) {
        for (int x = 0; x < width; x++) {
          final yIndex = y * width + x;
          final uvIndex = (y ~/ 2) * (width ~/ 2) * 2 + (x ~/ 2) * 2;

          final yVal = yPlane[yIndex];
          int uVal = 128;
          int vVal = 128;
          if (uvIndex + 1 < uvPlane.length) {
            vVal = uvPlane[uvIndex];
            uVal = uvPlane[uvIndex + 1];
          }

          int r = (yVal + 1.370705 * (vVal - 128)).round().clamp(0, 255);
          int g = (yVal - 0.337633 * (uVal - 128) - 0.698001 * (vVal - 128)).round().clamp(0, 255);
          int b = (yVal + 1.732446 * (uVal - 128)).round().clamp(0, 255);

          imgLib.setPixelRgb(x, y, r, g, b);
        }
      }
      return Uint8List.fromList(img.encodeJpg(imgLib, quality: 60));
    } catch (_) {
      return null;
    }
  }

  void _startServerAnalysis() {
    _serverAnalysisTimer = Timer.periodic(const Duration(seconds: 3), (_) async {
      if (_isAnalyzing || _latestFrame == null) return;
      _isAnalyzing = true;
      try {
        final jpeg = _convertNV21toJPEG(_latestFrame!);
        if (jpeg != null) {
          final result = await _eventService.analyzeFrame(jpeg);
          if (result != null && mounted) {
            final ear = result['avg_ear'];
            final mar = result['mar'];
            final eyesClosed = result['eyes_closed'] == true;
            final yawning = result['yawning'] == true;
            _stateMachine.updateServerResults(
              ear: ear != null ? (ear as num).toDouble() : null,
              mar: mar != null ? (mar as num).toDouble() : null,
              eyesClosed: eyesClosed,
              yawning: yawning,
            );
            _throttledSetState(() {
              _serverStatus = ear != null
                  ? 'Drowsiness: ${(_stateMachine.drowsinessScore * 100).toStringAsFixed(0)}%'
                  : '';
            });
          }
        }
      } catch (_) {}
      _isAnalyzing = false;
    });
  }

  void _throttledSetState(VoidCallback fn) {
    final now = DateTime.now();
    if (now.difference(_lastUiUpdate).inMilliseconds < 200) return;
    _lastUiUpdate = now;
    setState(fn);
  }

  void _handleState(DrowsinessState state) {
    if (state == _lastState) return;
    final previousState = _lastState;
    _lastState = state;

    // Send event when leaving warning/danger (only if duration > 0.5s to avoid spam)
    if (previousState == DrowsinessState.warning ||
        previousState == DrowsinessState.danger) {
      if (_eventStartTime != null) {
        final duration =
            DateTime.now().difference(_eventStartTime!).inMilliseconds / 1000;
        if (duration >= 0.5) {
          String type = 'eyes_closed';
          if (_stateMachine.isYawning || _stateMachine.serverYawning) {
            type = 'yawning';
          } else if (_stateMachine.isHeadTilted) {
            type = 'head_tilt';
          } else if (_stateMachine.isHeadTurned) {
            type = 'head_turn';
          } else if (_stateMachine.isHeadDown) {
            type = 'head_down';
          } else if (_stateMachine.isEyesClosed) {
            type = 'eyes_closed';
          }
          _eventService.sendEvent(type: type, durationSeconds: duration);
        }
      }
      _eventStartTime = null;
    }

    // Track when entering warning/danger
    if (state == DrowsinessState.warning || state == DrowsinessState.danger) {
      _eventStartTime ??= DateTime.now();
    }

    switch (state) {
      case DrowsinessState.alert:
        _backgroundColor = Colors.green;
        _alarmPlayer.stop();
        break;
      case DrowsinessState.warning:
        _backgroundColor = Colors.yellow;
        _alarmPlayer.stop();
        _alarmPlayer.setReleaseMode(ReleaseMode.release);
        _alarmPlayer.play(AssetSource('sounds/beep.wav'));
        break;
      case DrowsinessState.danger:
        _backgroundColor = Colors.red;
        _alarmPlayer.stop();
        _alarmPlayer.setReleaseMode(ReleaseMode.loop);
        _alarmPlayer.play(AssetSource('sounds/alarm.wav'));
        Vibration.vibrate(duration: 1000);
        break;
      case DrowsinessState.noFace:
        _backgroundColor = Colors.grey;
        _alarmPlayer.stop();
        break;
    }
  }

  Future<void> _toggleTrip() async {
    if (_isTripActive) {
      await _eventService.endTrip();
      setState(() => _isTripActive = false);
    } else {
      final tripId = await _eventService.startTrip();
      setState(() => _isTripActive = tripId != null);
    }
  }

  @override
  void dispose() {
    if (_isTripActive) {
      _eventService.endTrip();
    }
    _serverAnalysisTimer?.cancel();
    _controller?.dispose();
    _detectorService.dispose();
    _alarmPlayer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_error.isNotEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: Text(_error, style: const TextStyle(color: Colors.white))),
      );
    }

    if (!_isReady) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final score = _stateMachine.drowsinessScore;
    final scoreColor = score < 0.3
        ? Colors.green
        : score < 0.6
            ? Colors.orange
            : Colors.red;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // Camera preview
          Positioned.fill(child: CameraPreview(_controller!)),

          // Top gradient overlay
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Container(
              height: 120,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withValues(alpha: 0.7), Colors.transparent],
                ),
              ),
              padding: const EdgeInsets.only(top: 50, left: 20, right: 20),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Drowsy Guard',
                      style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                    ),
                  ),
                  GestureDetector(
                    onTap: _toggleTrip,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: _isTripActive
                            ? Colors.redAccent.withValues(alpha: 0.2)
                            : Colors.greenAccent.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: _isTripActive ? Colors.redAccent : Colors.greenAccent,
                          width: 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _isTripActive ? Icons.stop_circle : Icons.play_circle,
                            color: _isTripActive ? Colors.redAccent : Colors.greenAccent,
                            size: 16,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _isTripActive ? 'Stop' : 'Start',
                            style: TextStyle(
                              color: _isTripActive ? Colors.redAccent : Colors.greenAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 12,
                    height: 12,
                    decoration: BoxDecoration(
                      color: _backgroundColor,
                      shape: BoxShape.circle,
                      boxShadow: [BoxShadow(color: _backgroundColor, blurRadius: 8)],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Bottom status panel
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 30),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black.withValues(alpha: 0.9), Colors.transparent],
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // State label
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                    decoration: BoxDecoration(
                      color: _backgroundColor.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: _backgroundColor.withValues(alpha: 0.5)),
                    ),
                    child: Column(
                      children: [
                        Text(
                          _stateLabel,
                          style: TextStyle(
                            color: _backgroundColor == Colors.green ? Colors.white : _backgroundColor,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        if (_stateDetail.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(
                            _stateDetail,
                            style: const TextStyle(color: Colors.white70, fontSize: 13),
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  // Drowsiness score bar
                  Row(
                    children: [
                      const Text('Drowsiness', style: TextStyle(color: Colors.white54, fontSize: 12)),
                      const SizedBox(width: 10),
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(4),
                          child: LinearProgressIndicator(
                            value: score,
                            backgroundColor: Colors.white12,
                            color: scoreColor,
                            minHeight: 8,
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${(score * 100).toStringAsFixed(0)}%',
                        style: TextStyle(color: scoreColor, fontSize: 12, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
