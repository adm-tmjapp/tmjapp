import 'dart:async';
import 'package:flutter_test/flutter_test.dart';
import 'package:tmjapp/features/ride_request/presentation/controllers/ride_submit_gate.dart';

void main() {
  test('rapid taps open only one checkout and one payment screen', () async {
    final gate = RideSubmitGate();
    final checkout = Completer<void>();
    final payment = Completer<void>();
    var checkouts = 0;
    var navigations = 0;
    Future<void> submit() => gate.run(() async {
          checkouts++;
          await checkout.future;
          navigations++;
          await payment.future;
        });

    final pending = submit();
    await submit();
    expect(checkouts, 1);
    checkout.complete();
    await Future<void>.delayed(Duration.zero);
    await submit();
    expect(navigations, 1);
    expect(gate.isRunning, true);
    payment.complete();
    await pending;
    expect(gate.isRunning, false);
    await submit();
    expect(checkouts, 2);
  });

  test('failed checkout unlocks the next explicit attempt', () async {
    final gate = RideSubmitGate();
    await expectLater(
        gate.run(() async => throw StateError('test')), throwsStateError);
    expect(gate.isRunning, false);
  });
}
