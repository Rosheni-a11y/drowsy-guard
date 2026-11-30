import 'package:flutter_test/flutter_test.dart';
import 'package:drowsy_guard/logic/drowsiness_state_machine.dart';

void main() {
  late DrowsinessStateMachine sm;
  late DateTime now;

  setUp(() {
    sm = DrowsinessStateMachine();
    now = DateTime(2026, 1, 1, 12, 0, 0);
  });

  test('starts in alert state', () {
    expect(sm.state, DrowsinessState.alert);
  });

  test('stays alert when eyes are open', () {
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, now: now);
    expect(sm.state, DrowsinessState.alert);
  });

  test('goes to warning after eyes closed for 0.8 seconds', () {
    // Fill smoothing window with closed values
    for (var i = 0; i < 4; i++) {
      sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(Duration(milliseconds: i * 100)));
    }
    // 0.8 seconds later
    sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(const Duration(milliseconds: 900)));
    expect(sm.state, DrowsinessState.warning);
  });

  test('goes to danger after warning persists for 2 seconds', () {
    // Fill smoothing window and trigger warning
    for (var i = 0; i < 4; i++) {
      sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(Duration(milliseconds: i * 100)));
    }
    sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(const Duration(seconds: 1)));
    expect(sm.state, DrowsinessState.warning);

    // 2 more seconds in warning → danger
    sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(const Duration(seconds: 3)));
    expect(sm.state, DrowsinessState.danger);
  });

  test('recovers to alert when eyes open for 0.5 seconds', () {
    // Go to warning
    for (var i = 0; i < 4; i++) {
      sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(Duration(milliseconds: i * 100)));
    }
    sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(const Duration(seconds: 1)));
    expect(sm.state, DrowsinessState.warning);

    // Open eyes — flush smoothing window fully with open values
    final openTime = now.add(const Duration(seconds: 2));
    for (var i = 0; i < 8; i++) {
      sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, now: openTime.add(Duration(milliseconds: i * 50)));
    }
    // 0.5+ seconds after eyes opened
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, now: openTime.add(const Duration(seconds: 1)));
    expect(sm.state, DrowsinessState.alert);
  });

  test('goes to warning when head is down for 1.5 seconds', () {
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: -25, now: now);
    expect(sm.state, DrowsinessState.alert);

    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: -25, now: now.add(const Duration(milliseconds: 1600)));
    expect(sm.state, DrowsinessState.warning);
  });

  test('goes to noFace warning when no face for 2 seconds', () {
    sm.update(faceDetected: false, now: now);
    expect(sm.state, DrowsinessState.alert);

    sm.update(faceDetected: false, now: now.add(const Duration(seconds: 2)));
    expect(sm.state, DrowsinessState.warning);
  });

  test('reset returns to alert', () {
    // Go to warning
    for (var i = 0; i < 4; i++) {
      sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(Duration(milliseconds: i * 100)));
    }
    sm.update(faceDetected: true, leftEyeOpen: 0.1, rightEyeOpen: 0.1, headX: 0, now: now.add(const Duration(seconds: 1)));
    expect(sm.state, DrowsinessState.warning);

    sm.reset();
    expect(sm.state, DrowsinessState.alert);
  });

  test('goes to warning when head tilts sideways for 1.5 seconds', () {
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, headZ: 20, now: now);
    expect(sm.state, DrowsinessState.alert);

    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, headZ: 20, now: now.add(const Duration(milliseconds: 1600)));
    expect(sm.state, DrowsinessState.warning);
  });

  test('goes to warning when head turns far left for 1.5 seconds', () {
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, headY: 25, now: now);
    expect(sm.state, DrowsinessState.alert);

    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, headY: 25, now: now.add(const Duration(milliseconds: 1600)));
    expect(sm.state, DrowsinessState.warning);
  });

  test('goes to warning after 2 yawns in 30 seconds', () {
    // First update to initialize eyesOpenSince
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, now: now);

    // Yawn 1
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, isMouthOpen: true, now: now.add(const Duration(milliseconds: 100)));
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, isMouthOpen: false, now: now.add(const Duration(milliseconds: 200)));
    expect(sm.state, DrowsinessState.alert);

    // Yawn 2 — triggers warning (keep mouth open so yawningFrequently stays true)
    sm.update(faceDetected: true, leftEyeOpen: 0.9, rightEyeOpen: 0.9, headX: 0, isMouthOpen: true, now: now.add(const Duration(milliseconds: 300)));
    expect(sm.state, DrowsinessState.warning);
  });
}
