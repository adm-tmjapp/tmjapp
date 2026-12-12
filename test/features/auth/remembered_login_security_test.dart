import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/features/auth/data/datasources/auth_local_datasource.dart';
import 'package:tmjapp/features/auth/domain/entities/auth_session.dart';
import 'package:tmjapp/utils/strings.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const storage = FlutterSecureStorage();
  const account = 'qa@example.invalid';
  const session = AuthSession(
      token: 'fake-token',
      userId: 'qa-user',
      name: 'Test',
      email: account,
      phone: null);
  const secret = 'example-password-not-real';
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FlutterSecureStorage.setMockInitialValues({});
  });

  test('removes the legacy plaintext password but keeps the identifier',
      () async {
    SharedPreferences.setMockInitialValues({
      Strings.prefEmail: account,
      Strings.prefPassword: secret,
      'auth.biometric.enabled': true,
    });
    final source = AuthLocalDataSource(storage: storage);
    final remembered = await source.getRememberedAuth();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(Strings.prefPassword), false);
    expect(remembered?.identifier, account);
    expect(remembered?.hasSavedPassword, false);
    expect(remembered?.biometricEnabled, false);
    expect(await storage.readAll(), isEmpty);
  });

  test('keeps password only in the system store and binds it to the account',
      () async {
    final source = AuthLocalDataSource(storage: storage);
    await source.saveSession(session,
        identifier: account,
        password: secret,
        rememberMe: true,
        biometricEnabled: true);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getKeys().map(prefs.get), isNot(contains(secret)));
    expect((await source.getRememberedAuth())?.hasSavedPassword, true);
    expect(await source.readBiometricPassword('other@example.invalid'), isNull);
    expect(await source.readBiometricPassword(account), secret);
    await source.setBiometricEnabled(false);
    expect(await source.readBiometricPassword(account), isNull);
    await source.updateRememberedPassword('a-new-test-password');
    expect((await source.getRememberedAuth())?.hasSavedPassword, false);
    expect(await storage.readAll(), isEmpty);
  });

  test('forgets the saved system credential when remember me is off', () async {
    final source = AuthLocalDataSource(storage: storage);
    await source.saveSession(session,
        identifier: account,
        password: secret,
        rememberMe: true,
        biometricEnabled: true);
    await source.saveSession(session,
        identifier: account,
        password: secret,
        rememberMe: false,
        biometricEnabled: false);
    expect(await source.getRememberedAuth(), isNull);
    expect(await storage.readAll(), isEmpty);
  });
}
