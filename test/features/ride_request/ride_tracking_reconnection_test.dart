import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tmjapp/api/base_api.dart';
import 'package:tmjapp/features/destination_search/domain/entities/route_location.dart';
import 'package:tmjapp/features/payments/data/datasources/payments_remote_datasource.dart';
import 'package:tmjapp/features/ride_request/data/datasources/ride_request_remote_datasource.dart';
import 'package:tmjapp/features/ride_request/data/repositories/ride_request_repository_impl.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_product.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_request_args.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_stage.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/cancel_ride_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/checkout_ride_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/create_ride_quote_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/get_ride_detail_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/get_ride_eta_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/get_ride_payment_options_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/get_ride_status_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/issue_ride_realtime_token_usecase.dart';
import 'package:tmjapp/features/ride_request/domain/usecases/update_ride_route_usecase.dart';
import 'package:tmjapp/features/ride_request/presentation/controllers/ride_request_controller.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_driver_assigned_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_in_progress_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_tracking_panel.dart';

const _ride = 'test-ride';
const _point = RouteLocation(
    title: 'Embarque fictício', subtitle: '', latitude: -8, longitude: -35);
const _product = RideProduct(
  id: 'product',
  name: 'Carro',
  subtitle: '',
  estimatedPrice: 20,
  etaLabel: 'Estimativa: 8 min',
  badge: '',
);

class _RideFixture {
  DateTime now = DateTime(2026, 12, 12, 10);
  DateTime? capturedAt;
  DateTime? statusVersion;
  Completer<http.Response>? delayedStatus;
  String currentStatus = 'accepted';
  String? etaStatus;
  bool statusesFail = false;
  int statusRequests = 0;
  int tokenRequests = 0;
  final unexpectedRequests = <String>[];
  late final RideRequestController controller;

  _RideFixture() {
    final api = BaseApi(
      baseUrl: 'https://example.invalid/',
      client: MockClient(_respond),
    );
    final repo = RideRequestRepositoryImpl(
      remoteDataSource: RideRequestRemoteDataSource(baseApi: api),
    );
    controller = RideRequestController(
      args: const RideRequestArgs(
        userId: 'passenger-fixture',
        origin: _point,
        destination: _point,
        routePoints: [],
        existingRideId: _ride,
        existingRideStatus: 'accepted',
        initialProduct: _product,
      ),
      createRideQuoteUseCase: CreateRideQuoteUseCase(repo),
      getRidePaymentOptionsUseCase: GetRidePaymentOptionsUseCase(repo),
      checkoutRideUseCase: CheckoutRideUseCase(repo),
      getRideStatusUseCase: GetRideStatusUseCase(repo),
      getRideDetailUseCase: GetRideDetailUseCase(repo),
      getRideEtaUseCase: GetRideEtaUseCase(repo),
      issueRideRealtimeTokenUseCase: IssueRideRealtimeTokenUseCase(repo),
      cancelRideUseCase: CancelRideUseCase(repo),
      updateRideRouteUseCase: UpdateRideRouteUseCase(repo),
      now: () => now,
      paymentsRemoteDataSource: PaymentsRemoteDataSource(baseApi: api),
    );
  }

  http.Response _response(Map<String, Object?> json) =>
      http.Response(jsonEncode(json), 200);
  http.Response statusResponse([String? status]) => _response({
        'rideId': _ride,
        'status': status ?? currentStatus,
        'updatedAt': (statusVersion ?? now).toIso8601String(),
      });

  Future<http.Response> _respond(http.Request request) async {
    final path = request.url.path;
    if (path == '/v2/passenger/rides/$_ride/realtime-token') {
      if (request.method != 'POST') unexpectedRequests.add(request.method);
      tokenRequests++;
      return _response({
        'firebase': {'rideId': _ride},
      });
    }
    // Every recovery is a query, never a replay of checkout, cancel or route edits.
    if (request.method != 'GET') {
      unexpectedRequests.add('${request.method} $path');
      return http.Response('', 405);
    }
    switch (path) {
      case '/v2/passenger/rides/$_ride/status':
        statusRequests++;
        if (delayedStatus case final pending?) return pending.future;
        return statusesFail ? http.Response('', 503) : statusResponse();
      case '/v2/passenger/rides/$_ride':
        return _response({
          'id': _ride,
          'status': currentStatus,
          'payment_method': 'CASH',
        });
      case '/v2/passenger/rides/$_ride/eta':
        return _response({
          'rideId': _ride,
          'status': etaStatus ?? currentStatus,
          'driverLocation': {
            'lat': -8.01,
            'lng': -35.01,
            if (capturedAt case final time?)
              'capturedAt': time.toIso8601String(),
          },
        });
      default:
        unexpectedRequests.add('${request.method} $path');
        return http.Response('', 404);
    }
  }

  Future<void> tick(WidgetTester tester, {int seconds = 5}) async {
    now = now.add(Duration(seconds: seconds));
    await tester.pump(Duration(seconds: seconds));
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 1));
    }
  }
}

Widget _rideSheet(_RideFixture fixture) {
  return MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        child: AnimatedBuilder(
          animation: fixture.controller,
          builder: (_, __) {
            final state = fixture.controller.state;
            final eta = liveTrackingEtaLabel(state);
            return RideTrackingPanel(
              state: state,
              child: switch (state.stage) {
                RideStage.driverAssigned => RideDriverAssignedSheet(
                    etaLabel: eta,
                    driverName: 'Motorista de teste',
                    driverRating: null,
                    vehiclePlate: null,
                    vehicleSummary: null,
                    onCall: () {},
                    onChat: () {},
                    onShare: () {},
                    onCancel: () async {},
                    canCancel: true,
                  ),
                RideStage.rideInProgress => RideInProgressSheet(
                    etaLabel: eta,
                    driverName: 'Motorista de teste',
                    driverRating: null,
                    vehiclePlate: null,
                    vehicleSummary: null,
                    onCall: () {},
                    onChat: () {},
                    onShare: () {},
                  ),
                _ => Text(state.statusTitle),
              },
            );
          },
        ),
      ),
    ),
  );
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('GPS antigo/sem hora não é reconexão; amostra nova recupera ETA',
      (tester) async {
    final f = _RideFixture()
      ..capturedAt = DateTime(2026, 12, 12, 9, 58)
      ..etaStatus = 'pending'; // ETA não tem autoridade sobre a etapa.
    try {
      await f.controller.initialize();
      await tester.pumpWidget(_rideSheet(f));
      expect(
          find.text('Localização do motorista desatualizada'), findsOneWidget);
      expect(find.text('Sem previsão'), findsOneWidget);
      expect(find.text('Reconectando…'), findsNothing);
      expect(f.controller.state.stage, RideStage.driverAssigned);
      expect(f.controller.state.rideStatus, 'accepted');
      expect(f.controller.state.showsLiveDriverLocation, isFalse);

      f.capturedAt = f.now;
      await f.tick(tester);
      expect(f.controller.state.isReconnecting, isFalse,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      expect(f.controller.state.driverLocationUpdatedAt, f.capturedAt,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      expect(find.text('Estimativa: 8 min'), findsOneWidget);
      expect(f.controller.state.showsLiveDriverLocation, isTrue);

      final confirmedStamp = f.capturedAt;
      f.capturedAt = null;
      await f.tick(tester);
      expect(
          find.text('Localização do motorista desatualizada'), findsOneWidget);
      expect(f.controller.state.driverLocationUpdatedAt, confirmedStamp);
      expect(f.controller.state.showsLiveDriverLocation, isFalse);
      expect(find.text('Reconectando…'), findsNothing);
      expect(f.tokenRequests, 1);
      expect(f.unexpectedRequests, isEmpty);
    } finally {
      f.controller.dispose();
    }
  });

  testWidgets('perda e volta do status mantém a corrida, sem repetir ações',
      (tester) async {
    final f = _RideFixture()..capturedAt = DateTime(2026, 12, 12, 10);
    try {
      await f.controller.initialize();
      await tester.pumpWidget(_rideSheet(f));
      final lastConfirmation = f.controller.state.lastStatusConfirmedAt;

      f.statusesFail = true;
      await f.tick(tester);
      expect(find.text('Reconectando…'), findsNothing);
      await f.tick(tester);
      expect(find.text('Reconectando…'), findsOneWidget);
      expect(find.text('Último status confirmado às 10:00.'), findsOneWidget);
      expect(find.text('Sem previsão'), findsOneWidget);
      expect(f.controller.state.stage, RideStage.driverAssigned);
      expect(f.controller.state.rideId, _ride);
      expect(f.controller.state.lastStatusConfirmedAt, lastConfirmation);

      f
        ..statusesFail = false
        ..currentStatus = 'ongoing'
        ..capturedAt = f.now;
      await f.tick(tester);
      expect(find.text('Reconectando…'), findsNothing);
      expect(f.controller.state.isReconnecting, isFalse,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      expect(f.controller.state.driverLocationUpdatedAt, f.capturedAt,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      expect(find.text('Estimativa: 8 min'), findsOneWidget);
      expect(f.controller.state.stage, RideStage.rideInProgress,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      expect(f.controller.state.rideId, _ride);
      expect(f.tokenRequests, 1);
      expect(f.unexpectedRequests, isEmpty);

      f.currentStatus = 'completed';
      await f.tick(tester);
      expect(find.text('Viagem finalizada'), findsOneWidget);
      f.currentStatus = 'pending';
      final endedCount = f.statusRequests;
      await f.tick(tester, seconds: 15);
      await f.controller.resumeTracking();
      expect(f.controller.state.stage, RideStage.completed);
      expect(f.statusRequests, endedCount);
    } finally {
      f.controller.dispose();
    }
  });

  testWidgets('sem primeira posição mostra espera, não ETA inventado',
      (tester) async {
    final f = _RideFixture();
    try {
      await f.controller.initialize();
      await tester.pumpWidget(_rideSheet(f));
      expect(find.text('Aguardando localização do motorista'), findsOneWidget);
      expect(find.text('Sem previsão'), findsOneWidget);
      expect(find.text('Reconectando…'), findsNothing);
    } finally {
      f.controller.dispose();
    }
  });

  testWidgets('resposta limitada por timeout não substitui status recuperado',
      (tester) async {
    final f = _RideFixture()..capturedAt = DateTime(2026, 12, 12, 10);
    try {
      await f.controller.initialize();
      await tester.pumpWidget(_rideSheet(f));

      final delayed = Completer<http.Response>();
      f.delayedStatus = delayed;
      await f.tick(tester); // first late request at +5 s
      f.delayedStatus = null;
      await f.tick(tester, seconds: 8); // request times out
      f
        ..currentStatus = 'ongoing'
        ..capturedAt = f.now;
      await f.tick(tester, seconds: 2); // next poll at +15 s
      expect(f.controller.state.stage, RideStage.rideInProgress,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      delayed.complete(f.statusResponse('accepted'));
      await tester.pump();
      expect(f.controller.state.stage, RideStage.rideInProgress,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      expect(find.text('Reconectando…'), findsNothing);
    } finally {
      f.controller.dispose();
    }
  });

  testWidgets('versão antiga de status não volta para a busca', (tester) async {
    final f = _RideFixture()
      ..currentStatus = 'ongoing'
      ..statusVersion = DateTime(2026, 12, 12, 10);
    try {
      await f.controller.initialize();
      f
        ..currentStatus = 'pending'
        ..statusVersion = DateTime(2026, 12, 12, 9, 59);
      await f.tick(tester);
      expect(f.controller.state.stage, RideStage.rideInProgress,
          reason:
              'consultas=${f.statusRequests}; última=${f.controller.state.lastStatusConfirmedAt}; relógio=${f.now}');
      expect(f.controller.state.rideStatus, 'ongoing');
    } finally {
      f.controller.dispose();
    }
  });
}
