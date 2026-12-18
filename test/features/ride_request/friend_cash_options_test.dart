import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/ride_request/data/datasources/ride_request_remote_datasource.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_method.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('cash-only friend quote never depends on saved cards', () async {
    SharedPreferences.setMockInitialValues({});
    var calls = 0;
    final api = BaseApi(
        baseUrl: 'https://example.invalid/api/',
        client: MockClient((request) async {
          calls++;
          expect(request.url.path, '/api/v2/passenger/payments/options');
          expect(request.url.queryParameters['rideId'], 'synthetic');
          return http.Response(
              '{"enabledMethods":[{"type":"CASH","enabled":true}],"defaultMethod":"CASH","allowSavedCard":false}',
              200);
        }));
    final options = await RideRequestRemoteDataSource(baseApi: api)
        .getRidePaymentOptions('synthetic');
    expect(options.options.map((e) => e.method), [RidePaymentMethod.cash]);
    expect(options.selectedMethod, RidePaymentMethod.cash);
    expect(calls, 1);
  });
}
