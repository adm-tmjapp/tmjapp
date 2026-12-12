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
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_finished_sheet.dart';

const _rideId = 'ride-123';
const _location =
    RouteLocation(title: 'Teste', subtitle: '', latitude: -8, longitude: -35);
const _quote = RideProduct(
  id: 'mock',
  name: 'Carro',
  subtitle: '',
  estimatedPrice: 20,
  etaLabel: '',
  badge: '',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('usa comprovante pago, não a estimativa nem a tarifa anterior',
      () async {
    final source = _source(
      fare: 23.70,
      receipt: {'rideId': _rideId, 'status': 'PAID', 'grossAmount': '27.50'},
    );
    final controller = _resume(source, quote: _quote);
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.state.stage, RideStage.completed);
    expect(controller.state.selectedProduct?.estimatedPrice, 20);
    expect(controller.state.confirmedFinalAmount, 27.50);
  });

  test('retoma corrida sem cotação e usa tarifa do servidor sem comprovante',
      () async {
    final controller = _resume(_source(fare: '42.34'));
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.state.stage, RideStage.completed);
    expect(controller.state.selectedProduct, isNull);
    expect(controller.state.confirmedFinalAmount, 42.34);
  });

  test('corrida em dinheiro usa a tarifa concluída, sem consultar recibo',
      () async {
    var receiptCount = 0;
    final source = _source(
      fare: 35,
      method: 'CASH',
      onReceipt: () => receiptCount++,
    );
    expect((await source.getRideDetail(_rideId)).confirmedTotalAmount, 35);
    expect(receiptCount, 0);
  });

  test('zero sem confirmação não é apresentado como preço final', () async {
    final source = _source(
      fare: 0,
      receipt: {'rideId': _rideId, 'status': 'AUTHORIZED', 'grossAmount': 0},
    );
    expect((await source.getRideDetail(_rideId)).confirmedTotalAmount, isNull);
  });

  test('zero explícito em comprovante pago é válido', () async {
    final source = _source(
      receipt: {'rideId': _rideId, 'status': 'PAID', 'grossAmount': 0},
    );
    expect((await source.getRideDetail(_rideId)).confirmedTotalAmount, 0);
  });

  test('não usa recibo inválido, alheio ou que não confirme pagamento',
      () async {
    for (final (id, status, amount) in [
      ('different-ride', 'PAID', 25),
      (_rideId, 'REFUNDED', 25),
      (_rideId, 'PAID', -1),
      (_rideId, 'PAID', 'NaN'),
      (_rideId, 'PAID', null),
    ]) {
      final source = _source(
        fare: -1,
        receipt: {'rideId': id, 'status': status, 'grossAmount': amount},
      );
      expect(
          (await source.getRideDetail(_rideId)).confirmedTotalAmount, isNull);
    }
  });

  test('cancelamento continua separado e não consulta comprovante', () async {
    var receipts = 0;
    final source = _source(
      status: 'cancelled',
      fare: 45,
      onReceipt: () => receipts++,
    );
    final controller = _resume(source, status: 'cancelled', quote: _quote);
    addTearDown(controller.dispose);

    await controller.initialize();

    expect(controller.state.stage, RideStage.cancelled);
    expect(controller.state.confirmedFinalAmount, isNull);
    expect(receipts, 0);
  });

  testWidgets('tela de conclusão diferencia valor pendente, zero e total',
      (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    for (final (amount, label) in <(double?, String)>[
      (null, 'Valor aguardando confirmação'),
      (0, 'R\$ 0,00'),
      (27.50, 'R\$ 27,50'),
    ]) {
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: RideFinishedSheet(
            originTitle: 'Origem',
            destinationTitle: 'Destino',
            driverName: 'Motorista TMJ',
            finalPrice: amount,
            paymentMethod: 'Pix',
            onFinish: () {},
          ),
        ),
      ));
      expect(find.text(label), findsOneWidget);
      if (amount == null) {
        expect(find.textContaining('R\$'), findsNothing);
      }
      expect(find.text('VALOR TOTAL PAGO'), findsNothing);
    }
  });
}

RideRequestRemoteDataSource _source({
  String status = 'completed',
  String method = 'PIX',
  Object? fare,
  Map<String, Object?>? receipt,
  VoidCallback? onReceipt,
}) {
  return RideRequestRemoteDataSource(
    baseApi: BaseApi(
      baseUrl: 'https://example.invalid/',
      client: MockClient((request) async {
        expect(request.method, 'GET');
        switch (request.url.path) {
          case '/v2/passenger/rides/$_rideId':
            return http.Response(
              jsonEncode({
                'id': _rideId,
                'status': status,
                'payment_method': method,
                if (fare != null) 'fare': {'total_amount': fare},
              }),
              200,
            );
          case '/v2/passenger/rides/$_rideId/status':
            return http.Response(
              jsonEncode({'rideId': _rideId, 'status': status}),
              200,
            );
          case '/v2/passenger/rides/$_rideId/payments/receipt':
            onReceipt?.call();
            return receipt == null
                ? http.Response('', 404)
                : http.Response(jsonEncode(receipt), 200);
          default:
            fail('Requisição inesperada: ${request.url}');
        }
      }),
    ),
  );
}

RideRequestController _resume(
  RideRequestRemoteDataSource source, {
  String status = 'completed',
  RideProduct? quote,
}) {
  final repo = RideRequestRepositoryImpl(remoteDataSource: source);
  return RideRequestController(
    args: RideRequestArgs(
      userId: 'user-123',
      origin: _location,
      destination: _location,
      routePoints: const [],
      existingRideId: _rideId,
      existingRideStatus: status,
      initialProduct: quote,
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
    paymentsRemoteDataSource: PaymentsRemoteDataSource(
      baseApi: BaseApi(
        baseUrl: 'https://example.invalid/',
        client: MockClient((request) async => fail('Não iniciar pagamento')),
      ),
    ),
  );
}
