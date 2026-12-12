import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/features/auth/domain/entities/auth_session.dart';
import 'package:tmjapp/features/auth/domain/entities/remembered_auth.dart';
import 'package:tmjapp/utils/strings.dart';

class AuthLocalDataSource {
  AuthLocalDataSource({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(),
              iOptions: IOSOptions(
                  accessibility: KeychainAccessibility.unlocked_this_device),
            );

  final FlutterSecureStorage _storage;
  static const _biometricEnabledKey = 'auth.biometric.enabled';
  static const _credentialIdentifierKey = 'auth.biometric.identifier';
  static const _credentialKey = 'auth.biometric.credential.v1';

  Future<void> removeLegacyPassword() async {
    final preferences = await SharedPreferences.getInstance();
    if (!preferences.containsKey(Strings.prefPassword)) return;
    // Do not migrate the insecure password into the new store. A fresh
    // password login is required once before biometrics can be used again.
    await preferences.remove(Strings.prefPassword);
    await _forgetCredential(preferences);
  }

  Future<void> _forgetCredential(SharedPreferences preferences) async {
    await preferences.setBool(_biometricEnabledKey, false);
    await preferences.remove(_credentialIdentifierKey);
    try {
      await _storage.delete(key: _credentialKey);
    } catch (_) {
      // Metadata is cleared first, so the left-behind entry is not usable.
      // Never fall back to preferences for credentials.
    }
  }

  Future<RememberedAuth?> getRememberedAuth() async {
    await removeLegacyPassword();
    final preferences = await SharedPreferences.getInstance();
    final identifier = preferences.getString(Strings.prefEmail)?.trim();
    if (identifier == null || identifier.isEmpty) return null;
    var hasSavedPassword = false;
    if (preferences.getString(_credentialIdentifierKey) == identifier) {
      try {
        hasSavedPassword = await _storage.containsKey(key: _credentialKey);
      } catch (_) {
        // Unavailable system storage must not prevent manual login.
      }
    }
    return RememberedAuth(
      identifier: identifier,
      rememberMe: true,
      hasSavedPassword: hasSavedPassword,
      biometricEnabled: hasSavedPassword &&
          (preferences.getBool(_biometricEnabledKey) ?? false),
    );
  }

  // Called only after system biometric authentication succeeds.
  Future<String?> readBiometricPassword(String identifier) async {
    final preferences = await SharedPreferences.getInstance();
    if (preferences.getBool(_biometricEnabledKey) != true ||
        preferences.getString(_credentialIdentifierKey) != identifier ||
        preferences.getString(Strings.prefEmail)?.trim() != identifier) {
      return null;
    }
    try {
      final raw = await _storage.read(key: _credentialKey);
      if (raw == null) return null;
      final value = jsonDecode(raw);
      if (value is Map && value['identifier'] == identifier) {
        final password = value['password'];
        if (password is String && password.isNotEmpty) return password;
      }
    } catch (_) {
      // No fallback to insecure storage.
    }
    return null;
  }

  Future<void> saveSession(
    AuthSession session, {
    required String identifier,
    required String password,
    required bool rememberMe,
    required bool biometricEnabled,
  }) async {
    await removeLegacyPassword();
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(Strings.prefToken, session.token);
    await preferences.setString(Strings.prefName, session.name);
    await preferences.setString(Strings.prefNumber, session.phone ?? '');
    await preferences.setString(Strings.prefUserId, session.userId);
    final accountEmail = session.email?.trim().isNotEmpty == true
        ? session.email!.trim()
        : (identifier.contains('@') ? identifier.trim() : '');
    await preferences.setString(Strings.prefAuthEmail, accountEmail);
    await preferences.setBool(Strings.prefEmailVerified, session.emailVerified);

    await _forgetCredential(preferences);
    if (!rememberMe) {
      await preferences.remove(Strings.prefEmail);
      return;
    }
    final savedIdentifier = identifier.trim();
    await preferences.setString(Strings.prefEmail, savedIdentifier);
    if (password.isEmpty || savedIdentifier.isEmpty) return;
    try {
      await _storage.write(
          key: _credentialKey,
          value: jsonEncode({
            'identifier': savedIdentifier,
            'password': password,
          }));
      await preferences.setString(_credentialIdentifierKey, savedIdentifier);
      await preferences.setBool(_biometricEnabledKey, biometricEnabled);
    } catch (_) {
      await _forgetCredential(preferences);
    }
  }

  Future<void> setBiometricEnabled(bool enabled) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(_biometricEnabledKey, enabled);
  }

  Future<void> markEmailVerified() async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setBool(Strings.prefEmailVerified, true);
  }

  Future<void> updateRememberedPassword(String newPassword) async {
    await removeLegacyPassword();
    final preferences = await SharedPreferences.getInstance();
    // Require the new password to be verified by a fresh login before saving.
    await _forgetCredential(preferences);
  }
}
