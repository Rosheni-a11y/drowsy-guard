import 'package:flutter_test/flutter_test.dart';
import 'package:drowsy_guard/logic/drowsiness_state_machine.dart';

void main() {
  test('DrowsinessStateMachine initializes to alert', () {
    final sm = DrowsinessStateMachine();
    expect(sm.state, DrowsinessState.alert);
  });
}
