import 'dart:convert';
import 'dart:developer' as developer;

import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/destination_search/domain/entities/route_location.dart';
import 'package:tmjapp/features/ride_request/data/models/ride_product_model.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_detail.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_driver_summary.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_eta_snapshot.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_method.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_option.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_options_result.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_product.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_quote.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_realtime_session.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_status_snapshot.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_vehicle_summary.dart';

class RideRequestRemoteDataSource {
  static const unavailableMessage =
      'As opções de corrida estão temporariamente indisponíveis. Tente novamente em instantes.';

  RideRequestRemoteDataSource({BaseApi? baseApi})
      : _baseApi = baseApi ?? BaseApi();

  final BaseApi _baseApi;

  Future<RideQuote> createRideQuote({
    required String userId,
    required RouteLocation origin,
    required RouteLocation destination,
    String? friendSelection,
  }) async {
    final requestUri = Uri.parse('v2/passenger/rides');
    final requestBody = {
      'userId': userId,
      'pickup_location': {
        'address': origin.title,
        'coordinates': {
          'latitude': origin.latitude,
          'longitude': origin.longitude,
        },
      },
      'destination_location': {
        'address': destination.title,
        'coordinates': {
          'latitude': destination.latitude,
          'longitude': destination.longitude,
        },
      },
      if ((friendSelection ?? '').trim().isNotEmpty) ...{
        'ride_mode': 'friend',
        'friend_selection': friendSelection!.trim(),
      },
    };

    final response = await _baseApi.post(
      requestUri,
      body: requestBody,
    );

    if (response.statusCode == 503) {
      throw Exception(unavailableMessage);
    }
    if (response.statusCode != 201 && response.statusCode != 200) {
      developer.log(
        'Response status: ${response.statusCode}\nResponse body: ${response.body}',
        name: 'RideRequest.createRideQuote',
        level: 1000,
      );
      throw Exception(_checkoutErrorMessage(response.body));
    }

    final responseData = jsonDecode(response.body) as Map<String, dynamic>;
    final ride = responseData['ride'] as Map<String, dynamic>? ?? const {};
    final rideId =
        (responseData['rideId'] ?? ride['id'] ?? ride['_id'] ?? '').toString();
    if (rideId.isEmpty) {
      throw Exception('Não foi possível identificar a corrida criada.');
    }

    final products = responseData['products'] ??
        ride['products'] ??
        (responseData['data'] is Map
            ? (responseData['data'] as Map<String, dynamic>)['products']
            : null);
    if (products is! List) {
      developer.log(
        'Response status: ${response.statusCode}\nResponse body: ${response.body}',
        name: 'RideRequest.createRideQuote',
        level: 1000,
      );
      throw Exception('Nenhuma opção de veiculo foi encontrada.');
    }
    return RideQuote(
      rideId: rideId,
      products: products
          .whereType<Map<String, dynamic>>()
          .map(RideProductModel.fromJson)
          .toList(),
    );
  }

  Future<RideStatusSnapshot> checkoutRide({
    required String rideId,
    required RideProduct product,
    required RidePaymentMethod paymentMethod,
    bool deferDispatch = false,
  }) async {
    final response = await _baseApi.put(
      Uri.parse('v2/passenger/rides/$rideId/checkout'),
      body: {
        'product': {
          'id': product.id,
          'name': product.name,
          'price': product.estimatedPrice,
          'description': product.subtitle,
        },
        'payment_method': _mapPaymentMethod(paymentMethod),
        'deferDispatch': deferDispatch,
      },
    );

    if (response.statusCode != 200) {
      throw Exception(_checkoutErrorMessage(response.body));
    }

    final responseData = jsonDecode(response.body) as Map<String, dynamic>;
    final ride = responseData['ride'] as Map<String, dynamic>? ?? const {};
    return RideStatusSnapshot(
      rideId: (ride['id'] ?? ride['_id'] ?? rideId).toString(),
      status: (ride['status'] ?? 'pending').toString(),
      updatedAt: _parseDate(
        ride['updatedAt']?.toString() ??
            ride['completed_at']?.toString() ??
            ride['accepted_at']?.toString() ??
            ride['requested_at']?.toString() ??
            ride['requestedAt']?.toString(),
      ),
    );
  }

  Future<RideStatusSnapshot> getRideStatus(String rideId) async {
    final response = await _baseApi.get(
      Uri.parse('v2/passenger/rides/$rideId/status'),
    );

    if (response.statusCode == 404) {
      final ride = await _findRideFromList(rideId);
      if (ride == null) {
        throw Exception('Não foi possível localizar a corrida atual.');
      }

      return RideStatusSnapshot(
        rideId: (ride['id'] ?? ride['_id'] ?? rideId).toString(),
        status: (ride['status'] ?? 'pending').toString(),
        updatedAt: _parseDate(
          ride['updatedAt']?.toString() ??
              ride['completed_at']?.toString() ??
              ride['accepted_at']?.toString() ??
              ride['requested_at']?.toString(),
        ),
      );
    }

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(
        response.body,
        fallback: 'Não foi possível atualizar o status da corrida.',
      ));
    }

    final responseData = jsonDecode(response.body) as Map<String, dynamic>;
    return RideStatusSnapshot(
      rideId: (responseData['rideId'] ?? rideId).toString(),
      status: (responseData['status'] ?? 'pending').toString(),
      updatedAt: _parseDate(responseData['updatedAt']?.toString()),
      verificationCode: responseData['verificationCode']?.toString(),
    );
  }

  Future<void> updateRideRoute({
    required String rideId,
    RouteLocation? origin,
    RouteLocation? destination,
    List<RouteLocation>? stops,
  }) async {
    if (origin == null && destination == null && stops == null) return;

    final response = await _baseApi.patch(
      Uri.parse('v2/passenger/rides/$rideId'),
      body: {
        if (origin != null)
          'pickup_location': {
            'address': origin.title,
            'coordinates': {
              'latitude': origin.latitude,
              'longitude': origin.longitude,
            },
          },
        if (destination != null)
          'destination_location': {
            'address': destination.title,
            'coordinates': {
              'latitude': destination.latitude,
              'longitude': destination.longitude,
            },
          },
        if (stops != null)
          'stops': stops
              .map(
                (stop) => {
                  'address': stop.title,
                  'coordinates': {
                    'latitude': stop.latitude,
                    'longitude': stop.longitude,
                  },
                },
              )
              .toList(),
      },
    );

    if (response.statusCode != 200 && response.statusCode != 204) {
      throw Exception(_extractErrorMessage(
        response.body,
        fallback: 'Não foi possível atualizar o endereço da corrida.',
      ));
    }
  }

  Future<RidePaymentOptionsResult> getRidePaymentOptions(String rideId) async {
    try {
      final optionsResponse = await _baseApi.get(
        Uri.parse('v2/passenger/payments/options?rideId=$rideId'),
      );
      if (optionsResponse.statusCode != 200) {
        return _fallbackPaymentOptions();
      }
      final optionsData =
          jsonDecode(optionsResponse.body) as Map<String, dynamic>;
      final enabledMethods =
          optionsData['enabledMethods'] as List<dynamic>? ?? const [];
      final enabledCash = enabledMethods
          .whereType<Map<String, dynamic>>()
          .any((item) => item['type'] == 'CASH' && item['enabled'] == true);
      if (enabledCash &&
          optionsData['defaultMethod'] == 'CASH' &&
          optionsData['allowSavedCard'] == false) {
        return const RidePaymentOptionsResult(
          options: [
            RidePaymentOption(
                method: RidePaymentMethod.cash,
                label: 'Dinheiro',
                subtitle: 'Pague em dinheiro na corrida',
                isDefault: true)
          ],
          selectedMethod: RidePaymentMethod.cash,
        );
      }

      final methodsResponse = await _baseApi.get(
        Uri.parse('v2/passenger/payments/methods?type=card&status=ACTIVE'),
      );
      if (methodsResponse.statusCode != 200) return _fallbackPaymentOptions();
      final methodsData =
          jsonDecode(methodsResponse.body) as Map<String, dynamic>;
      final savedMethods = methodsData['methods'] as List<dynamic>? ?? const [];

      final defaultSavedCard = savedMethods
          .whereType<Map<String, dynamic>>()
          .cast<Map<String, dynamic>?>()
          .firstWhere(
            (method) =>
                method != null &&
                (method['type']?.toString().toLowerCase() == 'card') &&
                (method['status']?.toString().toUpperCase() != 'INACTIVE') &&
                (method['isDefault'] == true),
            orElse: () => null,
          );

      final options = <RidePaymentOption>[];
      for (final item in enabledMethods.whereType<Map<String, dynamic>>()) {
        if (item['enabled'] != true) {
          continue;
        }

        final type = item['type']?.toString().toUpperCase() ?? '';
        if (type == 'PIX') {
          options.add(
            const RidePaymentOption(
              method: RidePaymentMethod.pix,
              label: 'Pix',
              subtitle: 'Pagamento instantaneo pelo app',
              isDefault: false,
            ),
          );
          continue;
        }

        if (type == 'CREDIT_CARD') {
          final brand = defaultSavedCard?['brand']?.toString().trim() ?? '';
          final last4 = defaultSavedCard?['last4']?.toString().trim() ?? '';
          final label = defaultSavedCard?['label']?.toString().trim();
          final cardLabel = (label != null && label.isNotEmpty)
              ? label
              : [
                  if (brand.isNotEmpty) brand,
                  if (last4.isNotEmpty) '•••• $last4',
                ].join(' ').trim();

          options.add(
            RidePaymentOption(
              method: RidePaymentMethod.card,
              label: cardLabel.isNotEmpty ? cardLabel : 'Cartão de Crédito',
              subtitle: defaultSavedCard != null
                  ? 'Cartão salvo na plataforma'
                  : 'Pagamento com cartão pelo app',
              isDefault: defaultSavedCard?['isDefault'] == true,
            ),
          );
        }
      }

      if (options.isEmpty) {
        return _fallbackPaymentOptions();
      }

      final defaultMethodValue =
          optionsData['defaultMethod']?.toString().toUpperCase();
      RidePaymentMethod selectedMethod = options.first.method;
      if (defaultMethodValue == 'PIX' &&
          options.any((item) => item.method == RidePaymentMethod.pix)) {
        selectedMethod = RidePaymentMethod.pix;
      } else if (defaultMethodValue == 'CREDIT_CARD' &&
          options.any((item) => item.method == RidePaymentMethod.card)) {
        selectedMethod = RidePaymentMethod.card;
      }

      return RidePaymentOptionsResult(
        options: options,
        selectedMethod: selectedMethod,
      );
    } catch (_) {
      return _fallbackPaymentOptions();
    }
  }

  Future<RideDetail> getRideDetail(String rideId) async {
    final response = await _baseApi.get(
      Uri.parse('v2/passenger/rides/$rideId'),
    );

    Map<String, dynamic>? responseData;
    if (response.statusCode == 404) {
      responseData = await _findRideFromList(rideId);
      if (responseData == null) {
        throw Exception('Não foi possível carregar os detalhes da corrida.');
      }
    } else if (response.statusCode == 200) {
      responseData = jsonDecode(response.body) as Map<String, dynamic>;
    } else {
      throw Exception(_extractErrorMessage(
        response.body,
        fallback: 'Não foi possível carregar os detalhes da corrida.',
      ));
    }

    final driver = responseData['driver'] as Map<String, dynamic>?;
    final vehicle = _vehicleFromRide(responseData, driver);
    final fare = responseData['fare'];
    final totalAmount = _parseDouble(fare is Map ? fare['total_amount'] : null);
    final status = (responseData['status'] ?? 'pending').toString();
    final paymentMethod = responseData['payment_method']?.toString();
    double? confirmedTotalAmount;
    if (status.trim().toLowerCase() == 'completed') {
      if (RidePaymentMethod.labelFromBackend(paymentMethod) !=
          RidePaymentMethod.cash.label) {
        confirmedTotalAmount = await _readPaidAmount(rideId);
      }
      // The API initializes a new quote's fare to zero. Without a confirmed
      // receipt, that placeholder does not identify a free ride.
      if (confirmedTotalAmount == null &&
          totalAmount != null &&
          totalAmount.isFinite &&
          totalAmount > 0) {
        confirmedTotalAmount = totalAmount;
      }
    }

    return RideDetail(
      rideId: (responseData['id'] ?? rideId).toString(),
      status: status,
      driver: driver == null
          ? null
          : RideDriverSummary(
              id: driver['id']?.toString(),
              name: driver['name']?.toString(),
              rating: _driverRating(driver),
              phoneNumber: driver['phone_number']?.toString(),
              photoUrl: _driverPhotoUrl(driver),
            ),
      vehicle: vehicle == null ? null : _mapVehicle(vehicle),
      paymentMethod: paymentMethod,
      totalAmount: totalAmount,
      confirmedTotalAmount: confirmedTotalAmount,
    );
  }

  Future<double?> _readPaidAmount(String rideId) async {
    try {
      final response = await _baseApi
          .get(Uri.parse('v2/passenger/rides/$rideId/payments/receipt'))
          .timeout(const Duration(seconds: 3));
      if (response.statusCode != 200) return null;

      final receipt = jsonDecode(response.body);
      if (receipt is! Map ||
          receipt['rideId']?.toString() != rideId ||
          receipt['status']?.toString().trim().toUpperCase() != 'PAID') {
        return null;
      }

      final amount = _parseDouble(receipt['grossAmount']);
      return amount != null && amount.isFinite && amount >= 0 ? amount : null;
    } catch (_) {
      return null;
    }
  }

  String? _driverPhotoUrl(Map<String, dynamic> driver) {
    final profile = driver['profile'] is Map
        ? Map<String, dynamic>.from(driver['profile'] as Map)
        : const <String, dynamic>{};
    final value = driver['profilePhotoUrl'] ??
        driver['profile_photo_url'] ??
        driver['profilePhoto'] ??
        driver['profile_photo'] ??
        driver['photoUrl'] ??
        driver['photo_url'] ??
        driver['avatarUrl'] ??
        driver['avatar'] ??
        profile['profilePhotoUrl'] ??
        profile['profile_photo_url'] ??
        profile['profilePhoto'] ??
        profile['profile_photo'] ??
        profile['photoUrl'] ??
        profile['photo_url'];
    final url = value?.toString().trim();
    if (url == null || url.isEmpty) return null;
    final parsed = Uri.tryParse(url);
    if (parsed == null) return null;
    if (parsed.hasScheme) return parsed.toString();
    final apiBase = Uri.parse(_baseApi.baseUrl);
    final origin = apiBase.replace(path: '/', query: null, fragment: null);
    return origin.resolve(url.startsWith('/') ? url : '/$url').toString();
  }

  double? _driverRating(Map<String, dynamic> driver) {
    final profile = driver['profile'] is Map
        ? Map<String, dynamic>.from(driver['profile'] as Map)
        : const <String, dynamic>{};
    return _parseDouble(
      driver['rating'] ??
          driver['averageRating'] ??
          driver['average_rating'] ??
          profile['rating'] ??
          profile['averageRating'] ??
          profile['average_rating'],
    );
  }

  Map<String, dynamic>? _vehicleFromRide(
    Map<String, dynamic> ride,
    Map<String, dynamic>? driver,
  ) {
    // O servidor novo informa null quando não há veículo confirmado. Não
    // substitua esse dado pelo cadastro atual ou pela categoria da corrida.
    if (ride.containsKey('assigned_vehicle')) {
      return _usableVehicle(ride['assigned_vehicle']);
    }
    final candidates = [
      driver?['activeVehicle'],
      driver?['active_vehicle'],
      driver?['currentVehicle'],
      driver?['current_vehicle'],
      driver?['vehicle'],
      driver?['vehicleInfo'],
      driver?['vehicle_info'],
      if (driver?['profile'] is Map)
        (driver?['profile'] as Map)['activeVehicle'],
      if (driver?['profile'] is Map) (driver?['profile'] as Map)['vehicle'],
      _activeVehicleFromCollection(driver?['vehicles']),
      ride['activeVehicle'],
      ride['active_vehicle'],
      ride['vehicle'],
      ride['driverVehicle'],
      ride['driver_vehicle'],
    ];
    for (final candidate in candidates) {
      final vehicle = _usableVehicle(candidate);
      if (vehicle != null) return vehicle;
    }
    return null;
  }

  Map<String, dynamic>? _activeVehicleFromCollection(Object? value) {
    if (value is! List) return null;
    final vehicles = value.whereType<Map>().map(Map<String, dynamic>.from);
    for (final vehicle in vehicles) {
      if (vehicle['isActive'] == true ||
          vehicle['active'] == true ||
          vehicle['status']?.toString().toUpperCase() == 'ACTIVE') {
        final activeVehicle = _usableVehicle(vehicle);
        if (activeVehicle != null) return activeVehicle;
      }
    }
    return null;
  }

  Map<String, dynamic>? _usableVehicle(Object? value) {
    if (value is! Map) return null;
    final vehicle = Map<String, dynamic>.from(value);
    final nested =
        vehicle['vehicle'] ?? vehicle['data'] ?? vehicle['attributes'];
    if (nested is Map) return _usableVehicle(nested);
    const meaningfulKeys = [
      'manufacturer',
      'brand',
      'make',
      'modelName',
      'model_name',
      'model',
      'vehicle_model',
      'car_model',
      'name',
      'license_plate',
      'licensePlate',
      'vehiclePlate',
      'plate',
      'color',
      'vehicle_color',
      'car_color',
    ];
    return meaningfulKeys.any((key) {
      final item = vehicle[key]?.toString().trim();
      return item != null && item.isNotEmpty;
    })
        ? vehicle
        : null;
  }

  Future<RideEtaSnapshot> getRideEta(String rideId) async {
    final response = await _baseApi.get(
      Uri.parse('v2/passenger/rides/$rideId/eta'),
    );

    if (response.statusCode == 404) {
      return RideEtaSnapshot(
        rideId: rideId,
        status: 'pending',
        latitude: null,
        longitude: null,
        capturedAt: null,
      );
    }

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(
        response.body,
        fallback: 'Não foi possível carregar a localização do motorista.',
      ));
    }

    final responseData = jsonDecode(response.body) as Map<String, dynamic>;
    final driverLocation =
        responseData['driverLocation'] as Map<String, dynamic>?;
    return RideEtaSnapshot(
      rideId: (responseData['rideId'] ?? rideId).toString(),
      status: (responseData['status'] ?? 'pending').toString(),
      latitude: _parseDouble(driverLocation?['lat']),
      longitude: _parseDouble(driverLocation?['lng']),
      capturedAt: _parseDate(driverLocation?['capturedAt']?.toString()),
    );
  }

  Future<RideRealtimeSession> issueRideRealtimeToken(String rideId) async {
    final response = await _baseApi.post(
      Uri.parse('v2/passenger/rides/$rideId/realtime-token'),
      body: const {},
    );

    if (response.statusCode == 404) {
      throw Exception(
        'O endpoint realtime da corrida ainda não está publicado no backend.',
      );
    }

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(
        response.body,
        fallback: 'Não foi possível preparar a sessão realtime da corrida.',
      ));
    }

    final responseData = jsonDecode(response.body) as Map<String, dynamic>;
    final firebase =
        responseData['firebase'] as Map<String, dynamic>? ?? const {};

    return RideRealtimeSession(
      dbUrl: firebase['dbUrl']?.toString() ?? '',
      customToken: firebase['customToken']?.toString() ?? '',
      expiresAt: _parseDate(firebase['expiresAt']?.toString()),
      rideId: firebase['rideId']?.toString() ?? rideId,
      role: firebase['role']?.toString() ?? 'passenger',
    );
  }

  Future<void> cancelRide({
    required String rideId,
    String? reason,
  }) async {
    final response = await _baseApi.patch(
      Uri.parse('v2/passenger/rides/$rideId/cancel'),
      body: {
        if (reason != null && reason.trim().isNotEmpty) 'reason': reason.trim(),
      },
    );

    if (response.statusCode == 404) {
      throw Exception(
        'O cancelamento da corrida ainda não está disponível neste ambiente da API.',
      );
    }

    if (response.statusCode != 200) {
      throw Exception(_extractErrorMessage(
        response.body,
        fallback: 'Não foi possível cancelar a corrida.',
      ));
    }
  }

  Future<Map<String, dynamic>?> _findRideFromList(String rideId) async {
    final response = await _baseApi.get(
      Uri.parse('v2/passenger/rides'),
    );

    if (response.statusCode != 200) {
      return null;
    }

    final responseData = jsonDecode(response.body);
    if (responseData is! List) {
      return null;
    }

    for (final item in responseData.whereType<Map<String, dynamic>>()) {
      final currentId = (item['id'] ?? item['_id'] ?? '').toString();
      if (currentId == rideId) {
        return item;
      }
    }

    return null;
  }

  DateTime? _parseDate(String? value) {
    if (value == null || value.isEmpty) {
      return null;
    }

    return DateTime.tryParse(value);
  }

  double? _parseDouble(Object? value) {
    if (value is num) {
      return value.toDouble();
    }

    return double.tryParse(value?.toString() ?? '');
  }

  String _extractErrorMessage(String body, {required String fallback}) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        return decoded['message']?.toString() ??
            decoded['error']?.toString() ??
            fallback;
      }
    } catch (_) {
      // Alguns ambientes ainda devolvem HTML puro para 404.
    }

    return fallback;
  }

  String _checkoutErrorMessage(String body) {
    try {
      final payload = jsonDecode(body);
      if (payload is Map && payload['error'] == 'FRIEND_DRIVER_UNAVAILABLE') {
        return 'Motorista amigo indisponível. Busque novamente ou escolha Corrida comum.';
      }
    } catch (_) {}
    final backendMessage = _extractErrorMessage(
      body,
      fallback: 'Não foi possível confirmar a solicitação da corrida.',
    );
    final normalized = backendMessage.toLowerCase();
    if (normalized.contains('motorista') &&
        (normalized.contains('dispon') ||
            normalized.contains('encontr') ||
            normalized.contains('próxim'))) {
      return 'Nenhum motorista está disponível próximo à sua localização no momento.';
    }
    return backendMessage;
  }

  RidePaymentOptionsResult _fallbackPaymentOptions() {
    return const RidePaymentOptionsResult(
      options: [
        RidePaymentOption(
          method: RidePaymentMethod.card,
          label: 'Cartão de Crédito',
          subtitle: 'Pagamento pelo app',
          isDefault: true,
        ),
        RidePaymentOption(
          method: RidePaymentMethod.pix,
          label: 'Pix',
          subtitle: 'Pagamento instantaneo',
          isDefault: false,
        ),
      ],
      selectedMethod: RidePaymentMethod.card,
    );
  }

  String _mapPaymentMethod(RidePaymentMethod paymentMethod) {
    switch (paymentMethod) {
      case RidePaymentMethod.cash:
        return 'CASH';
      case RidePaymentMethod.pix:
        return 'PIX';
      case RidePaymentMethod.card:
        return 'CARD';
    }
  }

  RideVehicleSummary _mapVehicle(Map<String, dynamic> vehicle) {
    String? firstOrNull(List<String> keys) {
      for (final key in keys) {
        final value = vehicle[key];
        if (value != null && value.toString().trim().isNotEmpty) {
          return value.toString();
        }
      }
      return null;
    }

    final manufacturer = firstOrNull(
      const ['manufacturer', 'brand', 'make', 'vehicle_manufacturer'],
    );
    final modelName = firstOrNull(
      const [
        'modelName',
        'model_name',
        'model',
        'vehicle_model',
        'car_model',
        'name'
      ],
    );
    final year = firstOrNull(const ['year', 'modelYear', 'model_year']);
    final model = [manufacturer, modelName, year]
        .whereType<String>()
        .map((item) => item.trim())
        .where((item) => item.isNotEmpty)
        .join(' ');

    return RideVehicleSummary(
      licensePlate: firstOrNull(
        const [
          'license_plate',
          'plate',
          'licensePlate',
          'vehiclePlate',
          'vehicle_plate',
          'car_plate',
          'carPlate'
        ],
      ),
      model: model.isEmpty ? null : model,
      color: firstOrNull(
        const ['color', 'vehicle_color', 'car_color'],
      ),
      type: firstOrNull(const ['type', 'category', 'vehicleType']),
    );
  }
}
