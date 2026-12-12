import 'ride_status_snapshot.dart';

bool isTerminalRideStatus(String? value) {
  final normalized = value?.trim().toLowerCase();
  return normalized == 'completed' ||
      normalized == 'cancelled' ||
      normalized == 'canceled';
}

/// A terminal state is absorbing for the same ride, even when old
/// responses have no version timestamp.
bool canApplyRideStatus({
  required String? rideId,
  required String? currentStatus,
  required DateTime? currentUpdatedAt,
  required RideStatusSnapshot incoming,
}) {
  if (rideId == null || rideId != incoming.rideId) return false;
  if (isTerminalRideStatus(currentStatus) &&
      currentStatus?.trim().toLowerCase() !=
          incoming.status.trim().toLowerCase()) {
    return false;
  }
  final incomingTime = incoming.updatedAt;
  if (currentUpdatedAt != null &&
      incomingTime != null &&
      incomingTime.isBefore(currentUpdatedAt)) {
    return false;
  }
  return true;
}
