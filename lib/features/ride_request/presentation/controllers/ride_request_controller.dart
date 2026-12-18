import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tmjapp/core/presentation/controllers/disposable_change_notifier.dart';
import 'package:tmjapp/features/destination_search/domain/entities/route_location.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_method.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_request_args.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_status_snapshot.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_status_order.dart';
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
import 'package:tmjapp/features/ride_request/presentation/controllers/ride_request_state.dart';
import 'package:tmjapp/features/payments/data/datasources/payments_remote_datasource.dart';

class RideRequestController extends ChangeNotifier
    with DisposableChangeNotifier {
  RideRequestController({
    required RideRequestArgs args,
    required CreateRideQuoteUseCase createRideQuoteUseCase,
    required GetRidePaymentOptionsUseCase getRidePaymentOptionsUseCase,
    required CheckoutRideUseCase checkoutRideUseCase,
    required GetRideStatusUseCase getRideStatusUseCase,
    required GetRideDetailUseCase getRideDetailUseCase,
    required GetRideEtaUseCase getRideEtaUseCase,
    required IssueRideRealtimeTokenUseCase issueRideRealtimeTokenUseCase,
    required CancelRideUseCase cancelRideUseCase,
    required UpdateRideRouteUseCase updateRideRouteUseCase,
    PaymentsRemoteDataSource? paymentsRemoteDataSource,
    DateTime Function()? now,
  })  : _args = args,
        _now = now ?? DateTime.now,
        _createRideQuoteUseCase = createRideQuoteUseCase,
        _getRidePaymentOptionsUseCase = getRidePaymentOptionsUseCase,
        _checkoutRideUseCase = checkoutRideUseCase,
        _getRideStatusUseCase = getRideStatusUseCase,
        _getRideDetailUseCase = getRideDetailUseCase,
        _getRideEtaUseCase = getRideEtaUseCase,
        _issueRideRealtimeTokenUseCase = issueRideRealtimeTokenUseCase,
        _cancelRideUseCase = cancelRideUseCase,
        _updateRideRouteUseCase = updateRideRouteUseCase,
        _paymentsRemoteDataSource =
            paymentsRemoteDataSource ?? PaymentsRemoteDataSource();

  final RideRequestArgs _args;
  final CreateRideQuoteUseCase _createRideQuoteUseCase;
  final GetRidePaymentOptionsUseCase _getRidePaymentOptionsUseCase;
  final CheckoutRideUseCase _checkoutRideUseCase;
  final GetRideStatusUseCase _getRideStatusUseCase;
  final GetRideDetailUseCase _getRideDetailUseCase;
  final GetRideEtaUseCase _getRideEtaUseCase;
  final IssueRideRealtimeTokenUseCase _issueRideRealtimeTokenUseCase;
  final CancelRideUseCase _cancelRideUseCase;
  final UpdateRideRouteUseCase _updateRideRouteUseCase;
  final PaymentsRemoteDataSource _paymentsRemoteDataSource;
  final DateTime Function() _now;
  static const _statusPollInterval = Duration(seconds: 5);
  static const _readTimeout = Duration(seconds: 8);
  static const _statusFreshnessLimit = Duration(seconds: 20);
  // Driver normally publishes every 10 s. Allow several missed samples
  // without presenting an old point as a live one indefinitely.
  static const _locationFreshnessLimit = Duration(seconds: 40);
  static const _allowedLocationClockSkew = Duration(seconds: 5);

  Timer? _statusPollingTimer;
  DateTime? _trackingStartedAt;
  int _consecutiveStatusFailures = 0;
  bool _realtimeRequestInFlight = false;
  bool _latestLocationWasUnverified = false;
  bool _statusRequestInFlight = false;
  bool _checkoutPreparedForPayment = false;

  RideRequestState _state = RideRequestState.initial();

  RideRequestState get state => _state;
  RideRequestArgs get args => _args;

  Future<void> initialize() async {
    _state = _state.copyWith(
      isLoading: true,
      clearErrorMessage: true,
      stage: _args.hasExistingRide
          ? _resolveStage(_args.existingRideStatus ?? '')
          : RideStage.confirming,
    );
    notifyListeners();

    if (_args.hasExistingRide) {
      await _resumeRide();
      return;
    }

    try {
      if (_args.isFriendRide && _args.friendSelection == null) {
        throw Exception(
            'Busque o motorista novamente ou escolha Corrida comum.');
      }
      final quote = await _createRideQuoteUseCase.execute(
        userId: _args.userId,
        origin: _args.origin,
        destination: _args.destination,
        friendSelection: _args.friendSelection,
      );
      if (isDisposed) return;
      print('====== DADOS RECEBIDOS DA API ======');
      print('Produtos encontrados: ${quote.products.length}');
      print('====================================');
      final paymentOptions =
          await _getRidePaymentOptionsUseCase.execute(quote.rideId);
      if (isDisposed) return;

      _state = _state.copyWith(
        rideId: quote.rideId,
        products: quote.products,
        paymentOptions: _args.isFriendRide
            ? paymentOptions.options
                .where((option) => option.method == RidePaymentMethod.cash)
                .toList()
            : paymentOptions.options,
        isLoading: false,
        selectedProductIndex: quote.products.isEmpty ? -1 : 0,
        selectedPaymentMethod: _args.isFriendRide
            ? RidePaymentMethod.cash
            : paymentOptions.selectedMethod,
        rideStatus: 'pending',
      );
    } catch (error) {
      _state = _state.copyWith(
        isLoading: false,
        errorMessage: error.toString().replaceFirst('Exception: ', ''),
      );
    }

    notifyListeners();
  }

  Future<void> _resumeRide() async {
    final rideId = _args.existingRideId;
    if (rideId == null || rideId.trim().isEmpty) {
      _state = _state.copyWith(
        isLoading: false,
        errorMessage: 'Não foi possível retomar a corrida atual.',
      );
      notifyListeners();
      return;
    }

    _state = _state.copyWith(
      rideId: rideId,
      products:
          _args.initialProduct == null ? const [] : [_args.initialProduct!],
      selectedProductIndex: _args.initialProduct == null ? -1 : 0,
      paymentMethodLabel: _args.initialPaymentMethodLabel,
      rideStatus: _args.existingRideStatus,
      isLoading: false,
    );
    notifyListeners();

    if (isTerminalRideStatus(_state.rideStatus)) {
      await _refreshRideDetail(rideId);
      if (!isDisposed) notifyListeners();
      return;
    }
    _startStatusPolling();
    await _refreshRideStatus();
  }

  void selectProduct(int index) {
    if (index < 0 || index >= _state.products.length) {
      return;
    }

    _state = _state.copyWith(
      selectedProductIndex: index,
      clearErrorMessage: true,
    );
    notifyListeners();
  }

  void selectPaymentMethod(RidePaymentMethod method) {
    _state = _state.copyWith(
      selectedPaymentMethod: method,
      clearErrorMessage: true,
    );
    notifyListeners();
  }

  Future<void> resumeTracking() async {
    if (_state.stage == RideStage.confirming ||
        _state.stage == RideStage.completed ||
        _state.stage == RideStage.cancelled) {
      return;
    }
    _startStatusPolling();
    _updateTrackingHealth();
    await _refreshRideStatus();
  }

  Future<void> cancelSearching() async {
    final rideId = _state.rideId;
    if (rideId == null || rideId.trim().isEmpty) {
      _state = _state.copyWith(
        errorMessage: 'Não foi possível localizar a corrida para cancelamento.',
      );
      print('Chegou no finally/fim do cancelamento');
      notifyListeners();
      return;
    }

    _state = _state.copyWith(
      isCancelling: true,
      clearErrorMessage: true,
    );
    notifyListeners();

    try {
      await _cancelRideUseCase.execute(
        rideId: rideId,
        reason: 'Cancelado pelo passageiro no app.',
      );
      if (isDisposed) return;
      _stopStatusPolling();
      _state = _state.copyWith(
        isCancelling: false,
        stage: RideStage.cancelled,
        rideStatus: 'cancelled',
        errorMessage: 'Corrida cancelada com sucesso.',
      );
    } catch (error) {
      _state = _state.copyWith(
        isCancelling: false,
        errorMessage: error.toString().replaceFirst('Exception: ', ''),
      );
    }

    notifyListeners();
  }

  Future<void> updateRoute({
    RouteLocation? origin,
    RouteLocation? destination,
    List<RouteLocation>? stops,
  }) async {
    final rideId = _state.rideId;
    if (rideId == null || rideId.trim().isEmpty) {
      throw Exception('Não foi possível localizar a corrida atual.');
    }
    await _updateRideRouteUseCase.execute(
      rideId: rideId,
      origin: origin,
      destination: destination,
      stops: stops,
    );
  }

  @override
  void dispose() {
    _stopStatusPolling();
    super.dispose();
  }

  void _startStatusPolling() {
    if (_statusPollingTimer != null || !_state.isTrackingRide) return;
    _trackingStartedAt ??= _now();
    _statusPollingTimer = Timer.periodic(_statusPollInterval, (_) {
      _updateTrackingHealth();
      unawaited(_refreshRideStatus());
    });
  }

  void _stopStatusPolling() {
    _statusPollingTimer?.cancel();
    _statusPollingTimer = null;
  }

  void _updateTrackingHealth() {
    if (isDisposed || !_state.isTrackingRide) return;
    final now = _now();
    final lastContact = _state.lastStatusConfirmedAt ?? _trackingStartedAt;
    final reconnecting = _consecutiveStatusFailures >= 2 ||
        (lastContact != null &&
            now.difference(lastContact) >= _statusFreshnessLimit);

    final capturedAt = _state.driverLocationUpdatedAt;
    final gpsAge = capturedAt == null ? null : now.difference(capturedAt);
    final locationFresh = !_latestLocationWasUnverified &&
        _state.hasDriverLocation &&
        gpsAge != null &&
        gpsAge >= -_allowedLocationClockSkew &&
        gpsAge < _locationFreshnessLimit;

    if (_state.isReconnecting == reconnecting &&
        _state.isDriverLocationFresh == locationFresh) {
      return;
    }
    _state = _state.copyWith(
      isReconnecting: reconnecting,
      isDriverLocationFresh: locationFresh,
    );
    notifyListeners();
  }

  Future<void> _refreshRideStatus() async {
    if (isDisposed || _statusRequestInFlight || !_state.isTrackingRide) return;
    final rideId = _state.rideId;
    if (rideId == null || rideId.trim().isEmpty) return;

    _statusRequestInFlight = true;
    try {
      RideStatusSnapshot snapshot;
      try {
        snapshot =
            await _getRideStatusUseCase.execute(rideId).timeout(_readTimeout);
        if (snapshot.rideId != rideId) throw StateError('Corrida divergente');
      } catch (_) {
        if (!isDisposed && _state.rideId == rideId && _state.isTrackingRide) {
          _consecutiveStatusFailures++;
          _updateTrackingHealth();
        }
        return;
      }

      if (isDisposed ||
          !canApplyRideStatus(
            rideId: _state.rideId,
            currentStatus: _state.rideStatus,
            currentUpdatedAt: _state.statusUpdatedAt,
            incoming: snapshot,
          ) ||
          !_state.isTrackingRide) {
        return;
      }
      final nextStage = _resolveStage(snapshot.status);
      final shouldLoadRideDetails = nextStage != RideStage.searchingDriver &&
          (nextStage != RideStage.completed ||
              _state.confirmedFinalAmount == null);

      _consecutiveStatusFailures = 0;
      _state = _state.copyWith(
        stage: nextStage,
        rideStatus: snapshot.status,
        statusUpdatedAt: snapshot.updatedAt,
        lastStatusConfirmedAt: _now(),
        isReconnecting: false,
        verificationCode: snapshot.verificationCode,
      );

      if (isTerminalRideStatus(snapshot.status)) {
        _stopStatusPolling();
      }

      if (nextStage != RideStage.completed) notifyListeners();

      // Detail and GPS are supplemental. The status feed remains the only
      // authority for the stage, and their failure does not imply a status loss.
      await Future.wait([
        if (shouldLoadRideDetails) _refreshRideDetail(rideId),
        if (nextStage == RideStage.driverAssigned ||
            nextStage == RideStage.rideInProgress)
          _refreshRideEta(rideId),
      ]);
      if (isDisposed || _state.rideId != rideId) return;

      _updateTrackingHealth();
      notifyListeners();
      if (_state.isTrackingDriver) unawaited(_ensureRealtimeSession(rideId));
    } finally {
      _statusRequestInFlight = false;
    }
  }

  RideStage _resolveStage(String status) {
    final normalizedStatus = status.trim().toLowerCase();
    switch (normalizedStatus) {
      case 'accepted':
        return RideStage.driverAssigned;
      case 'ongoing':
        return RideStage.rideInProgress;
      case 'completed':
        return RideStage.completed;
      case 'cancelled':
      case 'canceled':
        return RideStage.cancelled;
      default:
        return RideStage.searchingDriver;
    }
  }

  Future<void> _refreshRideDetail(String rideId) async {
    try {
      final detail =
          await _getRideDetailUseCase.execute(rideId).timeout(_readTimeout);
      if (isDisposed || _state.rideId != rideId) return;
      _state = _state.copyWith(
        driver: detail.driver,
        vehicle: detail.vehicle,
        paymentMethodLabel: _mapPaymentMethodLabel(detail.paymentMethod),
        confirmedFinalAmount: detail.confirmedTotalAmount,
      );
    } catch (_) {
      // Mantem o fluxo responsivo mesmo se os detalhes atrasarem.
    }
  }

  Future<void> _refreshRideEta(String rideId) async {
    try {
      final eta =
          await _getRideEtaUseCase.execute(rideId).timeout(_readTimeout);
      if (isDisposed ||
          _state.rideId != rideId ||
          eta.rideId != rideId ||
          !_state.isTrackingDriver) {
        return;
      }

      final capturedAt = eta.capturedAt;
      final previous = _state.driverLocationUpdatedAt;
      if (!eta.hasDriverLocation ||
          capturedAt == null ||
          capturedAt.difference(_now()) > _allowedLocationClockSkew) {
        // No verifiable sample: retain the prior point internally, but never
        // use its stamp to label unchecked coordinates as live.
        _latestLocationWasUnverified = true;
        return;
      }
      if (previous != null && capturedAt.isBefore(previous)) return;
      _latestLocationWasUnverified = false;
      _state = _state.copyWith(
        driverLatitude: eta.latitude,
        driverLongitude: eta.longitude,
        driverLocationUpdatedAt: capturedAt,
      );
    } catch (_) {
      // Keep the last known sample only until its own timestamp goes stale.
    }
  }

  Future<void> _ensureRealtimeSession(String rideId) async {
    if (_state.realtimeSession != null || _realtimeRequestInFlight) return;
    _realtimeRequestInFlight = true;
    try {
      final session = await _issueRideRealtimeTokenUseCase.execute(rideId);
      if (isDisposed || _state.rideId != rideId || !_state.isTrackingDriver)
        return;
      _state = _state.copyWith(realtimeSession: session);
      notifyListeners();
    } catch (_) {
      // Independent from status or GPS availability.
    } finally {
      _realtimeRequestInFlight = false;
    }
  }

  String? _mapPaymentMethodLabel(String? backendValue) {
    return RidePaymentMethod.labelFromBackend(backendValue);
  }

  // Adicionamos o parâmetro nomeado opcional {String? cardId}
  Future<void> requestRide({String? cardId}) async {
    final selectedProduct = _state.selectedProduct;
    if (selectedProduct == null) {
      _state = _state.copyWith(
        errorMessage: 'Escolha um veiculo para continuar.',
      );
      notifyListeners();
      return;
    }

    if ((_state.rideId ?? '').trim().isEmpty) {
      _state = _state.copyWith(
        errorMessage: 'Não foi possível identificar a corrida para finalizar.',
      );
      notifyListeners();
      return;
    }

    _state = _state.copyWith(
      isLoading: true,
      clearErrorMessage: true,
    );
    notifyListeners();

    try {
      final checkoutResult = _checkoutPreparedForPayment
          ? RideStatusSnapshot(
              rideId: _state.rideId!,
              status: _state.rideStatus ?? 'pending',
              updatedAt: _state.statusUpdatedAt,
            )
          : await _checkoutRideUseCase.execute(
              rideId: _state.rideId!,
              product: selectedProduct,
              paymentMethod: _state.selectedPaymentMethod,
            );
      _checkoutPreparedForPayment = false;
      if (_state.selectedPaymentMethod == RidePaymentMethod.card) {
        if (cardId == null || cardId.trim().isEmpty) {
          throw Exception('Selecione um cartão válido.');
        }
        await _paymentsRemoteDataSource.payWithSavedCard(
          rideId: _state.rideId!,
          paymentMethodId: cardId,
        );
      }
      if (isDisposed) return;
      final nextStage = _resolveStage(checkoutResult.status);

      _state = _state.copyWith(
        stage: nextStage,
        isLoading: false,
        rideStatus: checkoutResult.status,
        statusUpdatedAt: checkoutResult.updatedAt,
        lastStatusConfirmedAt: _now(),
        clearErrorMessage: true,
      );
      if (nextStage != RideStage.searchingDriver) {
        await _refreshRideDetail(_state.rideId!);
        if (isDisposed) return;
      }
      if (isDisposed) return;
      _startStatusPolling();
      unawaited(_refreshRideStatus());
    } catch (error) {
      _state = _state.copyWith(
        isLoading: false,
        errorMessage: error.toString().replaceFirst('Exception: ', ''),
      );
    }

    notifyListeners();
  }

  Future<bool> prepareCheckoutForPayment() async {
    final product = _state.selectedProduct;
    final rideId = _state.rideId;
    if (product == null || rideId == null || rideId.trim().isEmpty) {
      return false;
    }
    try {
      final result = await _checkoutRideUseCase.execute(
        rideId: rideId,
        product: product,
        paymentMethod: _state.selectedPaymentMethod,
        deferDispatch: true,
      );
      _checkoutPreparedForPayment = true;
      _state = _state.copyWith(
        rideStatus: result.status,
        statusUpdatedAt: result.updatedAt,
        clearErrorMessage: true,
      );
      notifyListeners();
      return true;
    } catch (error) {
      _state = _state.copyWith(
        errorMessage: error.toString().replaceFirst('Exception: ', ''),
      );
      notifyListeners();
      return false;
    }
  }
}
