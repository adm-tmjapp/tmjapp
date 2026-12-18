import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/ride_request/data/datasources/ride_request_remote_datasource.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('uses the active vehicle fields from the TMJ Driver contract', () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'id': 'ride-1',
            'status': 'accepted',
            'driver': {
              'id': 'driver-1',
              'name': 'Leopoldo Silva Santos',
              'profile': {
                'profilePhoto': '/uploads/drivers/leopoldo.jpg',
                'averageRating': 4.7,
              },
              'activeVehicle': {
                'manufacturer': 'Citroen',
                'modelName': 'C3 You',
                'year': '2026',
                'vehiclePlate': 'ABCD122',
                'color': 'BRANCO',
                'vehicleType': 'CAR',
              },
            },
          }),
          200,
        ));
    final dataSource = RideRequestRemoteDataSource(
      baseApi: BaseApi(baseUrl: 'https://api.tmj.test/api/v2', client: client),
    );

    final detail = await dataSource.getRideDetail('ride-1');

    expect(detail.vehicle?.model, 'Citroen C3 You 2026');
    expect(detail.vehicle?.licensePlate, 'ABCD122');
    expect(detail.vehicle?.color, 'BRANCO');
    expect(detail.driver?.rating, 4.7);
    expect(detail.driver?.photoUrl,
        'https://api.tmj.test/uploads/drivers/leopoldo.jpg');
  });

  test('prefers the vehicle currently active for the assigned driver',
      () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'id': 'ride-1',
            'status': 'accepted',
            'vehicle': {'model': 'Veículo antigo', 'plate': 'OLD0001'},
            'driver': {
              'activeVehicle': {'model': 'Veículo ativo', 'plate': 'NEW0001'},
            },
          }),
          200,
        ));
    final dataSource = RideRequestRemoteDataSource(
      baseApi: BaseApi(baseUrl: 'https://api.tmj.test/api/v2', client: client),
    );

    final detail = await dataSource.getRideDetail('ride-1');

    expect(detail.vehicle?.model, 'Veículo ativo');
    expect(detail.vehicle?.licensePlate, 'NEW0001');
  });

  test('ignores an empty active vehicle before falling back to the driver list',
      () async {
    final client = MockClient((_) async => http.Response(
          jsonEncode({
            'id': 'ride-1',
            'driver': {
              'activeVehicle': {'id': 'stale-reference'},
              'vehicles': [
                {'model': 'Veículo antigo', 'plate': 'OLD0001'},
                {
                  'active': true,
                  'model': 'Veículo cadastrado',
                  'plate': 'NEW0001',
                },
              ],
            },
          }),
          200,
        ));
    final dataSource = RideRequestRemoteDataSource(
      baseApi: BaseApi(baseUrl: 'https://api.tmj.test/api/v2', client: client),
    );

    final detail = await dataSource.getRideDetail('ride-1');

    expect(detail.vehicle?.model, 'Veículo cadastrado');
    expect(detail.vehicle?.licensePlate, 'NEW0001');
  });

  test('uses assigned vehicle after the driver switches cars', () async {
    final dataSource = RideRequestRemoteDataSource(
      baseApi: BaseApi(
        baseUrl: 'https://api.tmj.test/api/',
        client: MockClient((request) async {
          expect(request.url.path, '/api/v2/passenger/rides/test-ride');
          return http.Response(
              jsonEncode({
                'id': 'test-ride',
                'status': 'accepted',
                'driver': {
                  'activeVehicle': {
                    'model': 'Outro veículo',
                    'plate': 'QAT1B23'
                  }
                },
                'assigned_vehicle': {
                  'manufacturer': 'Marca',
                  'model': 'Modelo',
                  'color': 'Azul',
                  'plate': 'QAT2C34'
                },
              }),
              200);
        }),
      ),
    );
    final detail = await dataSource.getRideDetail('test-ride');
    expect(detail.vehicle?.model, 'Marca Modelo');
    expect(detail.vehicle?.licensePlate, 'QAT2C34');
    expect(detail.vehicle?.color, 'Azul');
  });
  test('does not substitute a current vehicle for an explicit null snapshot',
      () async {
    final dataSource = RideRequestRemoteDataSource(
      baseApi: BaseApi(
        baseUrl: 'https://api.tmj.test/api/',
        client: MockClient((_) async => http.Response(
            jsonEncode({
              'id': 'test-ride',
              'status': 'accepted',
              'assigned_vehicle': null,
              'driver': {
                'activeVehicle': {'model': 'Outro veículo', 'plate': 'QAT1B23'}
              },
            }),
            200)),
      ),
    );

    expect((await dataSource.getRideDetail('test-ride')).vehicle, isNull);
  });
}
