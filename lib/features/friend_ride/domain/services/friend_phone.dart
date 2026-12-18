/// Accepts a Brazilian phone with DDD, with or without country code.
String? brazilianFriendPhone(String value) {
  final input = value.trim();
  if (!RegExp(r'^\+?[\d ().-]+$').hasMatch(input)) return null;
  final digits = input.replaceAll(RegExp(r'\D'), '');
  final hasCountry =
      (digits.length == 12 || digits.length == 13) && digits.startsWith('55');
  if (input.startsWith('+') && !hasCountry) return null;
  final local = hasCountry ? digits.substring(2) : digits;
  return local.length == 10 || local.length == 11 ? local : null;
}
