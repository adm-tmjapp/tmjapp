import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/api/auth_api.dart';
import 'package:tmjapp/api/base_api.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('presents the server cooldown without retrying the login', () async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    final api = Authapi(
        baseApi: BaseApi(
      baseUrl: 'https://example.invalid/api/',
      client: MockClient((request) async {
        calls++;
        return http.Response('', 429, headers: {'retry-after': '60'});
      }),
    ));
    final res = await api.login('test-password', 'user@example.invalid');
    expect(res.hasException, isTrue);
    expect(res.exceptionMessage, contains('Aguarde 60s'));
    expect(calls, 1);
  });
}
