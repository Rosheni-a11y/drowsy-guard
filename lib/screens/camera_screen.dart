import 'dart:async';
import 'package:flutter/material.dart';
import 'package:camera/camera.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:vibration/vibration.dart';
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

  String _debugText = 'Waiting for face...';
  String _serverDebugText = '';
  Color _backgroundColor = Colors.green;
  DrowsinessState _lastState = DrowsinessState.alert;
  DateTime _lastUiUpdate = DateTime.now();
  DateTime? _eventStartTime;
  Timer? _serverAnalysisTimer;
  bool _isAnalyzing = false;

  @override
  void initState() {
    super.initState();
    _initCamera();
  }

  Future<void> _initCamera() async {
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
      _detectorService.processImage(image, _camera!).then((faces) {
        if (!mounted) return;

        if (faces.isEmpty) {
          _stateMachine.update(faceDetected: false);
          _handleState(_stateMachine.state);
          _throttledSetState(() => _debugText = 'No face detected');
          return;
        }

        final face = faces.first;
        final leftEye = face.leftEyeOpenProbability ?? -1;
        final rightEye = face.rightEyeOpenProbability ?? -1;
        final headX = face.headEulerAngleX ?? 0;
        final headY = face.headEulerAngleY ?? 0;
        final headZ = face.headEulerAngleZ ?? 0;

        // Calculate mouth open (yawning)
        bool isMouthOpen = false;
        final noseBase = face.landmarks[FaceLandmarkType.noseBase];
        final bottomMouth = face.landmarks[FaceLandmarkType.bottomMouth];
        if (noseBase != null && bottomMouth != null) {
          final distance = (bottomMouth.position.y - noseBase.position.y).abs();
          isMouthOpen = distance > 35;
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
          _debugText = 'Left eye: ${leftEye.toStringAsFixed(2)}\n'
              'Right eye: ${rightEye.toStringAsFixed(2)}\n'
              'Best eye: ${_stateMachine.smoothedEyeValue.toStringAsFixed(2)} (< 0.40 = closed)\n'
              'Head X: ${headX.toStringAsFixed(1)} Y: ${headY.toStringAsFixed(1)} Z: ${headZ.toStringAsFixed(1)}\n'
              'Mouth open: $isMouthOpen\n'
              'State: ${_stateMachine.state.name.toUpperCase()}';
        });
      });
    });
  }

  void _startServerAnalysis() {
    _serverAnalysisTimer = Timer.periodic(const Duration(milliseconds: 500), (_) async {
      if (_isAnalyzing || _controller == null || !_controller!.value.isInitialized) return;
      _isAnalyzing = true;
      try {
        final xFile = await _controller!.takePicture();
        final bytes = await xFile.readAsBytes();
        final result = await _eventService.analyzeFrame(bytes);
        if (result != null && mounted) {
          final ear = result['avg_ear'];
          final mar = result['mar'];
          final eyesClosed = result['eyes_closed'] == true;
          final yawning = result['yawning'] == true;
          _throttledSetState(() {
            _serverDebugText = ear != null
                ? 'Server EAR: ${(ear as num).toStringAsFixed(3)} | MAR: ${(mar as num).toStringAsFixed(3)}\n'
                  'Eyes closed: $eyesClosed | Yawning: $yawning'
                : 'Server: No face';
          });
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

    // Send event when leaving warning/danger
    if (previousState == DrowsinessState.warning ||
        previousState == DrowsinessState.danger) {
      if (_eventStartTime != null) {
        final duration =
            DateTime.now().difference(_eventStartTime!).inMilliseconds / 1000;
        final type = previousState == DrowsinessState.danger
            ? 'eyes_closed'
            : 'head_down';
        _eventService.sendEvent(type: type, durationSeconds: duration);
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

  @override
  void dispose() {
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

    return Scaffold(
      backgroundColor: _backgroundColor,
      appBar: AppBar(
        title: const Text('Drowsy Guard'),
        backgroundColor: _backgroundColor,
      ),
      body: Stack(
        children: [
          Center(child: CameraPreview(_controller!)),
          Positioned(
            bottom: 60,
            left: 20,
            right: 20,
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$_debugText${_serverDebugText.isNotEmpty ? '\n---\n$_serverDebugText' : ''}',
                style: const TextStyle(
                  color: Colors.greenAccent,
                  fontSize: 14,
                  fontFamily: 'monospace',
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
