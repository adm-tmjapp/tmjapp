import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/destination_search/domain/entities/route_location.dart';
import 'package:tmjapp/features/ride_request/data/datasources/ride_request_remote_datasource.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
      'shows a safe message for a 503 without resending the quote automatically',
      () async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    final api = BaseApi(
        baseUrl: "https://example.invalid/api/",
        client: MockClient((request) async {
          calls++;
          expect(request.method, 'POST');
          expect(request.url.path, endsWith('/v2/passenger/rides'));
          return http.Response('<html>Gateway unavailable</html>', 503);
        }));
    final source = RideRequestRemoteDataSource(baseApi: api);
    const location = RouteLocation(
        title: 'Teste', subtitle: '', latitude: -8, longitude: -35);
    await expectLater(
      source.createRideQuote(
          userId: 'test', origin: location, destination: location),
      throwsA(predicate((Object e) => e
          .toString()
          .contains(RideRequestRemoteDataSource.unavailableMessage))),
    );
    expect(calls, 1);
  });
}
