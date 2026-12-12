import 'package:flutter_test/flutter_test.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_status_order.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_status_snapshot.dart';

void main() {
  test('does not reopen a completed ride from an older or unversioned response',
      () {
    final completedAt = DateTime.utc(2026, 12, 12, 12);
    for (final time in [
      null,
      completedAt.subtract(const Duration(seconds: 3))
    ]) {
      expect(
          canApplyRideStatus(
            rideId: 'A',
            currentStatus: 'completed',
            currentUpdatedAt: completedAt,
            incoming: RideStatusSnapshot(
                rideId: 'A', status: 'pending', updatedAt: time),
          ),
          false);
    }
  });
  test(
      'accepts a newer completion on the same ride, not a snapshot from another',
      () {
    final earlier = DateTime.utc(2026, 12, 12, 11);
    for (final id in ['A', 'B']) {
      expect(
          canApplyRideStatus(
            rideId: 'A',
            currentStatus: 'ongoing',
            currentUpdatedAt: earlier,
            incoming: RideStatusSnapshot(
                rideId: id,
                status: 'completed',
                updatedAt: earlier.add(const Duration(minutes: 10))),
          ),
          id == 'A');
    }
  });
}
