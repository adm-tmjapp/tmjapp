class FriendDriver {
  const FriendDriver({
    required this.selection,
    required this.name,
    this.rating,
    this.vehicle,
    this.licensePlate,
  });

  final String selection;
  final String name;
  final double? rating;
  final String? vehicle;
  final String? licensePlate;
}
