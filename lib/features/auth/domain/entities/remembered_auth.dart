class RememberedAuth {
  const RememberedAuth({
    required this.identifier,
    required this.hasSavedPassword,
    required this.rememberMe,
    required this.biometricEnabled,
  });

  final String identifier;
  final bool hasSavedPassword;
  final bool rememberMe;
  final bool biometricEnabled;
}
