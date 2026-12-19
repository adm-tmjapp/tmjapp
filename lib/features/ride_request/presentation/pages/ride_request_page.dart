import 'package:tmjapp/features/ride_request/presentation/controllers/ride_submit_gate.dart';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tmjapp/features/friend_ride/presentation/pages/friend_driver_search_page.dart';
import 'package:tmjapp/features/friend_ride/domain/entities/friend_driver.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tmjapp/app/router/app_router.dart';
import 'package:tmjapp/features/destination_search/domain/entities/route_location.dart';
import 'package:tmjapp/features/destination_search/presentation/pages/location_picker_page.dart';
import 'package:tmjapp/features/home/data/datasources/home_local_datasource.dart';
import 'package:tmjapp/features/home/data/datasources/home_remote_datasource.dart';
import 'package:tmjapp/features/home/data/repositories/home_repository_impl.dart';
import 'package:tmjapp/features/home/domain/entities/home_location.dart';
import 'package:tmjapp/features/home/domain/usecases/build_trip_preview_usecase.dart';
import 'package:tmjapp/features/ride_request/data/datasources/ride_request_remote_datasource.dart';
import 'package:tmjapp/features/ride_request/data/datasources/ride_confirmation_draft_local_datasource.dart';
import 'package:tmjapp/features/ride_request/data/repositories/ride_request_repository_impl.dart';

import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_method.dart';
import 'package:tmjapp/features/ride_request/domain/services/driver_call_privacy.dart';
import 'package:tmjapp/features/payments/presentation/pages/cadas_card_page.dart';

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
import 'package:tmjapp/features/ride_request/data/datasources/ride_rating_remote_datasource.dart';
import 'package:tmjapp/features/ride_request/presentation/controllers/ride_request_controller.dart';
import 'package:tmjapp/features/ride_request/presentation/controllers/ride_request_state.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_tracking_panel.dart';
import 'package:tmjapp/features/ride_request/presentation/services/ride_background_notification.dart';
import 'package:tmjapp/features/ride_request/presentation/utils/ride_vehicle_visuals.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_confirm_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_driver_assigned_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_searching_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_in_progress_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_finished_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_cancellation_policy_sheet.dart';
import 'package:tmjapp/features/ride_request/presentation/pages/ride_driver_secure_call_page.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/ride_cancelled_successfully_sheet.dart';
import 'package:tmjapp/features/chat/button_chat.dart';

class RideRequestPage extends StatefulWidget {
  const RideRequestPage({
    super.key,
    required this.args,
    this.onClearActiveRide,
  });

  final RideRequestArgs args;
  final VoidCallback? onClearActiveRide;

  @override
  State<RideRequestPage> createState() => _RideRequestPageState();
}

class _RideRequestPageState extends State<RideRequestPage>
    with WidgetsBindingObserver {
  static const double _vehicleMarkerLogicalSize = 44;
  static const double _searchRadarRadiusMeters = 360;

  late final RideRequestController _controller;
  final _submitGate = RideSubmitGate();
  GoogleMapController? _mapController;
  String? _lastErrorMessage;
  List<HomeLocation> _approachRoutePoints = const [];
  String? _lastApproachRouteKey;
  final RideConfirmationDraftLocalDataSource _draftLocalDataSource =
      RideConfirmationDraftLocalDataSource();
  final RideBackgroundNotification _backgroundNotification =
      RideBackgroundNotification();
  bool _draftCleared = false;
  bool _isPopping = false;
  Future<void>? _draftSaveFuture;
  BitmapDescriptor? _carMarkerIcon;
  BitmapDescriptor? _motorcycleMarkerIcon;
  late RouteLocation _origin;
  late RouteLocation _destination;
  late List<HomeLocation> _routePoints;
  List<RouteLocation> _stops = const [];
  bool _isUpdatingRoute = false;

  @override
  void initState() {
    super.initState();
    _origin = widget.args.origin;
    _destination = widget.args.destination;
    _routePoints = widget.args.routePoints;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_loadVehicleMarkerIcons());
    _backgroundNotification.requestPermission();
    final repository = RideRequestRepositoryImpl(
      remoteDataSource: RideRequestRemoteDataSource(),
    );

    _controller = RideRequestController(
      args: widget.args,
      createRideQuoteUseCase: CreateRideQuoteUseCase(repository),
      getRidePaymentOptionsUseCase: GetRidePaymentOptionsUseCase(repository),
      checkoutRideUseCase: CheckoutRideUseCase(repository),
      getRideStatusUseCase: GetRideStatusUseCase(repository),
      getRideDetailUseCase: GetRideDetailUseCase(repository),
      getRideEtaUseCase: GetRideEtaUseCase(repository),
      issueRideRealtimeTokenUseCase: IssueRideRealtimeTokenUseCase(repository),
      cancelRideUseCase: CancelRideUseCase(repository),
      updateRideRouteUseCase: UpdateRideRouteUseCase(repository),
    )..addListener(_onStateChanged);

    if (!widget.args.hasExistingRide) {
      _draftSaveFuture = _saveConfirmationDraft();
    } else {
      _draftCleared = true;
    }
    _controller.initialize();
  }

  Future<void> _saveConfirmationDraft() async {
    try {
      await _draftLocalDataSource.save(widget.args);
    } catch (_) {
      _draftCleared = true;
    }
  }

  Future<void> _clearConfirmationDraft() async {
    if (_draftCleared) return;

    _draftCleared = true;
    await _draftSaveFuture;
    await _draftLocalDataSource.clear();
  }

  Future<void> _handleBack() async {
    if (_isPopping) return;
    _isPopping = true;

    try {
      if (_controller.state.stage == RideStage.confirming) {
        await _clearConfirmationDraft();
      }
    } finally {
      if (mounted) {
        Navigator.of(context).pop();
      }
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _mapController?.dispose();
    _controller
      ..removeListener(_onStateChanged)
      ..dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _backgroundNotification.cancel();
      _controller.resumeTracking();
    } else if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.hidden) &&
        ModalRoute.of(context)?.isCurrent == true) {
      _showBackgroundNotification();
    }
  }

  void _showBackgroundNotification() {
    final state = _controller.state;
    if (state.stage == RideStage.completed ||
        state.stage == RideStage.cancelled) {
      _backgroundNotification.cancel();
      return;
    }
    final isConfirming = state.stage == RideStage.confirming;
    _backgroundNotification.show(
      title: isConfirming ? 'Continue sua corrida' : state.statusTitle,
      message: isConfirming
          ? 'Toque para escolher o veículo e confirmar a solicitação.'
          : 'Toque para voltar ao acompanhamento da corrida.',
    );
  }

  void _onStateChanged() {
    if (_controller.state.stage == RideStage.completed ||
        _controller.state.stage == RideStage.cancelled) {
      _backgroundNotification.cancel();
    }
    if (!_draftCleared && _controller.state.stage != RideStage.confirming) {
      unawaited(_clearConfirmationDraft());
    }
    final errorMessage = _controller.state.errorMessage;
    if (errorMessage != null &&
        errorMessage.isNotEmpty &&
        errorMessage != _lastErrorMessage &&
        mounted) {
      _lastErrorMessage = errorMessage;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(errorMessage)));
    }

    if (errorMessage == null) {
      _lastErrorMessage = null;
    }

    _syncApproachRoute();
  }

  Set<Marker> _buildMarkers() {
    final state = _controller.state;
    final isSearchingDriver = state.stage == RideStage.searchingDriver;
    final selectedProductName = state.selectedProduct?.name ?? '';
    final vehicleMarkerIcon = RideVehicleVisuals.isMotorcycle(
      selectedProductName,
    )
        ? _motorcycleMarkerIcon
        : _carMarkerIcon;
    final showVehicleMarker = isSearchingDriver && vehicleMarkerIcon != null;
    final markers = <Marker>{
      Marker(
        markerId: const MarkerId('origin'),
        position: LatLng(
          _origin.latitude,
          _origin.longitude,
        ),
        icon: showVehicleMarker
            ? vehicleMarkerIcon
            : BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRose),
        anchor:
            showVehicleMarker ? const Offset(0.5, 0.5) : const Offset(0.5, 1),
      ),
      Marker(
        markerId: const MarkerId('destination'),
        position: LatLng(
          _destination.latitude,
          _destination.longitude,
        ),
        icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
      ),
    };

    if (state.showsLiveDriverLocation) {
      markers.add(
        Marker(
          markerId: const MarkerId('driver'),
          position: LatLng(
            state.driverLatitude!,
            state.driverLongitude!,
          ),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueViolet,
          ),
        ),
      );
    }

    for (var index = 0; index < _stops.length; index++) {
      final stop = _stops[index];
      markers.add(
        Marker(
          markerId: MarkerId('stop-$index'),
          position: LatLng(stop.latitude, stop.longitude),
          icon: BitmapDescriptor.defaultMarkerWithHue(
            BitmapDescriptor.hueOrange,
          ),
          infoWindow: InfoWindow(
            title: 'Parada ${index + 1}',
            snippet: stop.title,
          ),
        ),
      );
    }

    return markers;
  }

  Future<void> _loadVehicleMarkerIcons() async {
    final icons = await Future.wait([
      _createVehicleMarkerIcon(Icons.directions_car_rounded),
      _createVehicleMarkerIcon(Icons.two_wheeler),
    ]);
    if (!mounted) {
      return;
    }
    setState(() {
      _carMarkerIcon = icons[0];
      _motorcycleMarkerIcon = icons[1];
    });
  }

  Future<BitmapDescriptor> _createVehicleMarkerIcon(IconData icon) async {
    const imageSize = 120.0;
    const markerRadius = 48.0;
    const brandColor = Color(0xFFC92D7A);
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    const center = Offset(imageSize / 2, imageSize / 2);

    canvas.drawCircle(
      center.translate(0, 4),
      markerRadius,
      Paint()..color = Colors.black.withValues(alpha: 0.18),
    );
    canvas.drawCircle(center, markerRadius, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      markerRadius - 6,
      Paint()..color = brandColor,
    );

    final iconPainter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          color: Colors.white,
          fontSize: 64,
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    iconPainter.paint(
      canvas,
      center - Offset(iconPainter.width / 2, iconPainter.height / 2),
    );

    final image = await recorder.endRecording().toImage(
          imageSize.toInt(),
          imageSize.toInt(),
        );
    final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
    return BitmapDescriptor.bytes(
      byteData!.buffer.asUint8List(),
      width: _vehicleMarkerLogicalSize,
      height: _vehicleMarkerLogicalSize,
    );
  }

  Set<Polyline> _buildPolylines() {
    final points = _controller.state.stage == RideStage.driverAssigned &&
            _controller.state.showsLiveDriverLocation &&
            _approachRoutePoints.isNotEmpty
        ? _approachRoutePoints
        : _routePoints;

    if (points.isEmpty) {
      return const {};
    }

    return {
      Polyline(
        polylineId: const PolylineId('ride-request-route'),
        color: const Color(0xFFC92D7A),
        width: 5,
        points: points
            .map((point) => LatLng(point.latitude, point.longitude))
            .toList(),
      ),
    };
  }

  Set<Circle> _buildCircles() {
    final state = _controller.state;

    final isSearchingDriver = state.stage != RideStage.confirming &&
        state.stage != RideStage.driverAssigned &&
        state.stage != RideStage.rideInProgress;

    if (isSearchingDriver) {
      return {
        Circle(
          circleId: const CircleId('radar_circle'),
          center: LatLng(
            _origin.latitude,
            _origin.longitude,
          ),
          radius: _searchRadarRadiusMeters,
          fillColor: const Color(0xFFC92D7A).withOpacity(0.12),
          strokeColor: const Color(0xFFC92D7A).withOpacity(0.4),
          strokeWidth: 2,
        ),
      };
    }
    return const {};
  }

  void _zoomIn() {
    _mapController?.animateCamera(CameraUpdate.zoomIn());
  }

  void _zoomOut() {
    _mapController?.animateCamera(CameraUpdate.zoomOut());
  }

  void _centerMap() {
    final points = _controller.state.stage == RideStage.driverAssigned &&
            _controller.state.showsLiveDriverLocation &&
            _approachRoutePoints.isNotEmpty
        ? _approachRoutePoints
        : _routePoints;
    if (_mapController == null || points.isEmpty) {
      return;
    }

    final latitudes = points.map((point) => point.latitude).toList()..sort();
    final longitudes = points.map((point) => point.longitude).toList()..sort();

    _mapController!.animateCamera(
      CameraUpdate.newLatLngBounds(
        LatLngBounds(
          southwest: LatLng(latitudes.first, longitudes.first),
          northeast: LatLng(latitudes.last, longitudes.last),
        ),
        60,
      ),
    );
  }

  Future<void> _replaceFriendRide({required bool chooseAgain}) async {
    if (_controller.state.isLoading ||
        _controller.state.stage != RideStage.confirming) return;
    final selection = chooseAgain
        ? await Navigator.of(context).push<FriendDriver>(
            MaterialPageRoute(builder: (_) => const FriendDriverSearchPage()))
        : null;
    if (!mounted || (chooseAgain && selection == null)) return;
    await _clearConfirmationDraft();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(MaterialPageRoute(
      builder: (_) => RideRequestPage(
        args: RideRequestArgs(
          userId: widget.args.userId,
          origin: _origin,
          destination: _destination,
          routePoints: _routePoints,
          friendSelection: selection?.selection,
          friendDriverName: selection?.name,
        ),
        onClearActiveRide: widget.onClearActiveRide,
      ),
    ));
  }

  void _openSOS() {
    Navigator.of(context).pushNamed(AppRoutes.sos);
  }

  Future<void> _handleRequestRide(RidePaymentMethod paymentMethod) async {
    if (!mounted || _submitGate.isRunning) return;
    await _submitGate.run(() async {
      setState(() {});
      await _submitRide(paymentMethod);
    });
    if (mounted) setState(() {});
  }

  Future<void> _submitRide(RidePaymentMethod paymentMethod) async {
    try {
      if (paymentMethod == RidePaymentMethod.pix) {
        if (!await _controller.prepareCheckoutForPayment() || !mounted) return;
        final success = await _openPixPayment();
        if (success == true && mounted) {
          await _controller.requestRide();
        }
      } else if (paymentMethod == RidePaymentMethod.card) {
        final String? selectedCardId = await Navigator.of(context).push(
          MaterialPageRoute(builder: (context) => const RegisteredCardsPage()),
        );

        if (selectedCardId != null && mounted) {
          if (!await _controller.prepareCheckoutForPayment() || !mounted)
            return;
          await _controller.requestRide(cardId: selectedCardId);
        }
      } else if (paymentMethod == RidePaymentMethod.cash) {
        await _controller.requestRide();
      }
      final errorMessage = _controller.state.errorMessage;
      if (errorMessage != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(errorMessage),
            backgroundColor: Colors.red,
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  Future<bool?> _openPixPayment() async {
    final selectedProduct = _controller.state.selectedProduct;
    final amount = selectedProduct?.estimatedPrice ?? 0.0;
    if (amount <= 0.0) return false;
    final result = await Navigator.of(context).pushNamed(
      AppRoutes.pixPayment,
      arguments: {
        'amount': amount,
        'rideId': _controller.state.rideId,
        'rideArgs': widget.args,
      },
    );
    return result == true;
  }

  Future<void> _syncApproachRoute() async {
    final state = _controller.state;
    if (state.stage != RideStage.driverAssigned ||
        !state.showsLiveDriverLocation) {
      // Invalidate any in-flight route for a position that is no longer live.
      _lastApproachRouteKey = null;
      if (_approachRoutePoints.isNotEmpty && mounted) {
        setState(() => _approachRoutePoints = const []);
      }
      return;
    }

    final routeKey =
        '${state.driverLatitude},${state.driverLongitude}:${_origin.latitude},${_origin.longitude}';
    if (_lastApproachRouteKey == routeKey) return;

    _lastApproachRouteKey = routeKey;
    try {
      final route = await _buildRoutePoints(
        origin: RouteLocation(
          title: state.driverDisplayName ?? 'Motorista',
          subtitle: '',
          latitude: state.driverLatitude!,
          longitude: state.driverLongitude!,
        ),
        destination: _origin,
      );
      if (!mounted ||
          _lastApproachRouteKey != routeKey ||
          !_controller.state.showsLiveDriverLocation) {
        return;
      }
      setState(() => _approachRoutePoints = route);
      WidgetsBinding.instance.addPostFrameCallback((_) => _centerMap());
    } catch (_) {
      if (!mounted || _lastApproachRouteKey != routeKey) return;
      setState(() => _approachRoutePoints = const []);
    }
  }

  String _titleForStage(RideStage stage, {bool driverArrived = false}) {
    if (driverArrived) {
      return 'Motorista Chegou';
    }
    switch (stage) {
      case RideStage.confirming:
        return 'Confirmar Corrida';
      case RideStage.driverAssigned:
        return 'Motorista a caminho';
      case RideStage.rideInProgress:
        return 'Viagem em Curso';
      case RideStage.completed:
        return 'Viagem Finalizada';
      default:
        return 'Solicitação de Viagem';
    }
  }

  Future<void> _dialDriver() async {
    final phoneNumber = _controller.state.driver?.phoneNumber;
    final launched = await DriverCallPrivacy.launch(phoneNumber);
    if (!launched && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Telefone do motorista indisponível.')),
      );
    }
  }

  Future<void> _openDriverChat() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ChatScreen(
          rideId: _controller.state.rideId,
          driverName: _controller.state.driverDisplayName ?? 'Motorista',
          driverRating: _controller.state.driver?.rating,
          driverPhone: _controller.state.driver?.phoneNumber,
          driverPhotoUrl: _controller.state.driver?.photoUrl,
        ),
      ),
    );
  }

  Future<void> _callDriver() async {
    final driverName = _controller.state.driverDisplayName ?? 'Motorista';
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => RideDriverSecureCallPage(
          driverName: driverName,
          driverRating: _controller.state.driver?.rating,
          driverPhotoUrl: _controller.state.driver?.photoUrl,
          onStartCall: _dialDriver,
        ),
      ),
    );
  }

  Future<void> _shareRide() async {
    final rideId = _controller.state.rideId;
    if (rideId == null || rideId.trim().isEmpty) return;

    try {
      await SharePlus.instance.share(
        ShareParams(
          subject: 'Minha viagem TMJ',
          text:
              'Estou em uma viagem pelo TMJ.\n\nOrigem: ${_origin.title}\nDestino: ${_destination.title}\nCódigo da viagem: $rideId\n\nAcompanhe pelo aplicativo TMJ.',
        ),
      );
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text('Não foi possível compartilhar a viagem.')),
      );
    }
  }

  bool _isDriverArrived(RideRequestState state) {
    if (!state.showsLiveDriverLocation) return false;

    final distanceKm = _distanceBetween(
      state.driverLatitude!,
      state.driverLongitude!,
      _origin.latitude,
      _origin.longitude,
    );
    return distanceKm <= 0.08;
  }

  bool _shouldShowDriverArrived(RideRequestState state) {
    if (!state.showsLiveDriverLocation) return false;
    if (state.stage == RideStage.confirming ||
        state.stage == RideStage.searchingDriver) {
      return false;
    }
    return _isDriverArrived(state);
  }

  double _distanceBetween(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const earthRadiusKm = 6371.0;
    final dLat = _toRadians(lat2 - lat1);
    final dLng = _toRadians(lng2 - lng1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(lat1)) *
            math.cos(_toRadians(lat2)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  double _toRadians(double degrees) => degrees * math.pi / 180;

  void _showPendingActionMessage(String label) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
          SnackBar(content: Text('$label será disponibilizado em breve.')));
  }

  Future<void> _handleCancelRide() async {
    final state = _controller.state;

    // Regra de negócio visual: Se o motorista já foi atribuído ou a viagem
    // está em andamento, exibimos a política de cancelamento.
    final shouldShowCancellationPolicy =
        state.stage == RideStage.driverAssigned ||
            state.stage == RideStage.rideInProgress;

    if (shouldShowCancellationPolicy) {
      // Valor padrão de taxa de cancelamento
      const cancellationFee = 5.0;

      final result = await Navigator.of(context).push<bool>(
        MaterialPageRoute(
          builder: (context) => RideCancellationPolicyPage(
            cancellationFee: cancellationFee,
            onDismiss: () => Navigator.of(context).pop(false),
            onConfirmCancellation: (reason) {
              Navigator.of(context).pop(true);
            },
          ),
        ),
      );

      // Se o usuário não confirmou o cancelamento, saímos
      if (result != true) return;
    }

    // Se não havia taxa (ex: estava apenas buscando) ou o usuário confirmou,
    // disparamos a ação real de cancelamento no Controller.
    _controller.cancelSearching();
  }

  Future<void> _editOrigin() async {
    final selectedOrigin = await Navigator.of(context).push<RouteLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Alterar local de partida',
          hintText: 'Digite o endereço de partida',
          initialQuery: _origin.title,
        ),
      ),
    );
    if (selectedOrigin == null || !mounted) return;
    await _applyEditedRoute(origin: selectedOrigin);
  }

  Future<void> _editDestination() async {
    final selectedDestination = await Navigator.of(context).push<RouteLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Alterar destino',
          hintText: 'Digite para onde você vai',
          initialQuery: _destination.title,
        ),
      ),
    );
    if (selectedDestination == null || !mounted) return;
    await _applyEditedRoute(destination: selectedDestination);
  }

  Future<void> _applyEditedRoute({
    RouteLocation? origin,
    RouteLocation? destination,
    List<RouteLocation>? stops,
  }) async {
    final nextOrigin = origin ?? _origin;
    final nextDestination = destination ?? _destination;
    final nextStops = stops ?? _stops;
    if (_controller.state.stage == RideStage.confirming) {
      await _replaceRideRequest(
        origin: nextOrigin,
        destination: nextDestination,
      );
      return;
    }

    if (_isUpdatingRoute) return;
    setState(() => _isUpdatingRoute = true);
    try {
      final routePoints = await _buildRoutePointsThroughStops(
        origin: nextOrigin,
        destination: nextDestination,
        stops: nextStops,
      );
      await _controller.updateRoute(
        origin: origin,
        destination: destination,
        stops: stops,
      );
      if (!mounted) return;
      setState(() {
        _origin = nextOrigin;
        _destination = nextDestination;
        _routePoints = routePoints;
        _stops = List.unmodifiable(nextStops);
        _isUpdatingRoute = false;
      });
      _centerMap();
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Endereço atualizado com sucesso.')),
        );
    } catch (error) {
      if (!mounted) return;
      setState(() => _isUpdatingRoute = false);
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(error.toString().replaceFirst('Exception: ', '')),
          ),
        );
    }
  }

  Future<void> _addStop() async {
    final stop = await Navigator.of(context).push<RouteLocation>(
      MaterialPageRoute(
        builder: (_) => const LocationPickerPage(
          title: 'Adicionar parada',
          hintText: 'Digite o endereço da parada',
        ),
      ),
    );
    if (stop == null || !mounted) return;
    await _applyEditedRoute(stops: [..._stops, stop]);
  }

  Future<void> _editStop(int index) async {
    final currentStop = _stops[index];
    final stop = await Navigator.of(context).push<RouteLocation>(
      MaterialPageRoute(
        builder: (_) => LocationPickerPage(
          title: 'Alterar parada',
          hintText: 'Digite o endereço da parada',
          initialQuery: currentStop.title,
        ),
      ),
    );
    if (stop == null || !mounted) return;
    final updatedStops = [..._stops]..[index] = stop;
    await _applyEditedRoute(stops: updatedStops);
  }

  Future<void> _removeStop(int index) async {
    final updatedStops = [..._stops]..removeAt(index);
    await _applyEditedRoute(stops: updatedStops);
  }

  Future<List<HomeLocation>> _buildRoutePointsThroughStops({
    required RouteLocation origin,
    required RouteLocation destination,
    required List<RouteLocation> stops,
  }) async {
    final locations = [origin, ...stops, destination];
    final route = <HomeLocation>[];
    for (var index = 0; index < locations.length - 1; index++) {
      final segment = await _buildRoutePoints(
        origin: locations[index],
        destination: locations[index + 1],
      );
      if (route.isNotEmpty && segment.isNotEmpty) {
        route.addAll(segment.skip(1));
      } else {
        route.addAll(segment);
      }
    }
    return route;
  }

  Future<void> _showEditAddressOptions() async {
    if (_isUpdatingRoute) return;
    final canEditOrigin = _controller.state.stage == RideStage.searchingDriver;
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => SafeArea(
        child: Container(
          margin: const EdgeInsets.all(12),
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Editar endereço',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF101828),
                ),
              ),
              const SizedBox(height: 8),
              if (canEditOrigin)
                ListTile(
                  leading: const Icon(
                    Icons.radio_button_checked_rounded,
                    color: Color(0xFFC92D7A),
                  ),
                  title: const Text('Alterar local de partida'),
                  subtitle: Text(
                    _origin.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.edit_rounded),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _editOrigin();
                  },
                ),
              ListTile(
                leading: const Icon(
                  Icons.location_on_rounded,
                  color: Color(0xFFC92D7A),
                ),
                title: const Text('Alterar destino'),
                subtitle: Text(
                  _destination.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.edit_rounded),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _editDestination();
                },
              ),
              for (var index = 0; index < _stops.length; index++)
                ListTile(
                  leading: CircleAvatar(
                    radius: 14,
                    backgroundColor: const Color(0xFFFCE7F3),
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(
                        color: Color(0xFFC92D7A),
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  title: Text('Parada ${index + 1}'),
                  subtitle: Text(
                    _stops[index].title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  onTap: () {
                    Navigator.of(sheetContext).pop();
                    _editStop(index);
                  },
                  trailing: IconButton(
                    tooltip: 'Remover parada',
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _removeStop(index);
                    },
                  ),
                ),
              const Divider(),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _stops.length >= 3
                      ? null
                      : () {
                          Navigator.of(sheetContext).pop();
                          _addStop();
                        },
                  icon: const Icon(Icons.add_rounded),
                  label: Text(
                    _stops.length >= 3
                        ? 'Limite de 3 paradas atingido'
                        : 'Adicionar parada',
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFFC92D7A),
                    side: const BorderSide(color: Color(0xFFC92D7A)),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _replaceRideRequest(
      {required RouteLocation origin,
      required RouteLocation destination}) async {
    try {
      final routePoints =
          await _buildRoutePoints(origin: origin, destination: destination);
      if (!mounted) return;
      await Navigator.of(context).pushReplacement(
        MaterialPageRoute(
          builder: (_) => RideRequestPage(
            args: RideRequestArgs(
              userId: widget.args.userId,
              origin: origin,
              destination: destination,
              routePoints: routePoints,
            ),
            onClearActiveRide: widget.onClearActiveRide,
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Future<List<HomeLocation>> _buildRoutePoints(
      {required RouteLocation origin, required RouteLocation destination}) {
    final repository = HomeRepositoryImpl(
        localDataSource: HomeLocalDataSource(),
        remoteDataSource: HomeRemoteDataSource());
    return BuildTripPreviewUseCase(repository).execute(
      origin:
          HomeLocation(latitude: origin.latitude, longitude: origin.longitude),
      destination: HomeLocation(
          latitude: destination.latitude, longitude: destination.longitude),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          unawaited(_handleBack());
        }
      },
      child: Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        body: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final state = _controller.state;

            // --- PASSO 1 DA ALTERAÇÃO AQUI! ---
            // Intercepta a tela ANTES de desenhar o Stack inteiro com o Mapa.
            // Isso garante que a tela de sucesso ocupe 100% livremente.
            if (state.stage == RideStage.cancelled) {
              return RideCancelledSuccessfullyPage(
                onBackToDashboard: () {
                  widget.onClearActiveRide?.call();
                  Navigator.of(context).popUntil((route) => route.isFirst);
                },
              );
            }

            final selectedProduct = state.selectedProduct;
            final isDriverArrived = _shouldShowDriverArrived(state);
            final isCompleted = state.stage == RideStage.completed;
            final etaLabel = liveTrackingEtaLabel(state);

            return Stack(
              children: [
                // --- MAPA OU FUNDO DEGRADÊ ---
                if (!isCompleted)
                  Positioned.fill(
                    child: GoogleMap(
                      initialCameraPosition: CameraPosition(
                        target: LatLng(_origin.latitude, _origin.longitude),
                        zoom: 12.8,
                      ),
                      onMapCreated: (controller) {
                        _mapController = controller;
                        WidgetsBinding.instance
                            .addPostFrameCallback((_) => _centerMap());
                      },
                      myLocationEnabled: true,
                      myLocationButtonEnabled: false,
                      zoomControlsEnabled: false,
                      compassEnabled: false,
                      markers: _buildMarkers(),
                      polylines: _buildPolylines(),
                      circles: _buildCircles(),
                    ),
                  )
                else
                  Positioned.fill(
                    child: Container(
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFFFFFFF), Color(0xFFF1F5F9)],
                        ),
                      ),
                    ),
                  ),

                // --- HEADER CONDICIONAL ---
                if (!isCompleted)
                  Positioned(
                    top: 0,
                    left: 0,
                    right: 0,
                    child: Container(
                      padding: EdgeInsets.only(
                        top: MediaQuery.of(context).padding.top + 12,
                        left: 16,
                        right: 16,
                      ),
                      child: Container(
                        height: 64,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Colors.white, Color(0xFFF8FAFC)],
                          ),
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.08),
                              blurRadius: 15,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SizedBox(
                                width: 60,
                                child: IconButton(
                                  icon: const Icon(Icons.arrow_back_rounded,
                                      color: Color(0xFFC92D7A), size: 24),
                                  onPressed: _handleBack,
                                ),
                              ),
                              Expanded(
                                child: Text(
                                  _titleForStage(state.stage,
                                      driverArrived: isDriverArrived),
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF1E293B),
                                  ),
                                ),
                              ),
                              Container(
                                width: 60,
                                alignment: Alignment.centerRight,
                                child: (state.stage ==
                                            RideStage.driverAssigned ||
                                        state.stage == RideStage.rideInProgress)
                                    ? Padding(
                                        padding:
                                            const EdgeInsets.only(right: 8),
                                        child: InkWell(
                                          onTap: _openSOS,
                                          borderRadius:
                                              BorderRadius.circular(999),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 10, vertical: 5),
                                            decoration: BoxDecoration(
                                              color: Colors.white,
                                              border: Border.all(
                                                  color:
                                                      const Color(0xFFDC2626),
                                                  width: 1.5),
                                              borderRadius:
                                                  BorderRadius.circular(999),
                                            ),
                                            child: Text(
                                              'SOS',
                                              style:
                                                  GoogleFonts.plusJakartaSans(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800,
                                                color: const Color(0xFFDC2626),
                                              ),
                                            ),
                                          ),
                                        ),
                                      )
                                    : const SizedBox(),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                // --- BOTÕES DO MAPA ---
                if (!isCompleted)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 90,
                    right: 16,
                    child: Column(
                      children: [
                        _MapFloatingButton(icon: Icons.add, onTap: _zoomIn),
                        const SizedBox(height: 12),
                        _MapFloatingButton(icon: Icons.remove, onTap: _zoomOut),
                        const SizedBox(height: 12),
                        _MapFloatingButton(
                            icon: Icons.my_location_rounded,
                            onTap: _centerMap,
                            isAccent: true),
                      ],
                    ),
                  ),

                if (state.stage == RideStage.searchingDriver ||
                    state.stage == RideStage.driverAssigned ||
                    state.stage == RideStage.rideInProgress)
                  Positioned(
                    top: MediaQuery.of(context).padding.top + 90,
                    left: 16,
                    child: _MapFloatingButton(
                      icon: _isUpdatingRoute
                          ? Icons.hourglass_top_rounded
                          : Icons.edit_rounded,
                      onTap: _showEditAddressOptions,
                      isAccent: true,
                    ),
                  ),

                // --- ÁREA DAS SHEETS ---
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  top:
                      isCompleted ? 0 : MediaQuery.of(context).padding.top + 90,
                  child: Align(
                    alignment: isCompleted
                        ? Alignment.topCenter
                        : Alignment.bottomCenter,
                    child: SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      child: SafeArea(
                        top: isCompleted,
                        bottom: true,
                        child: RideTrackingPanel(
                          state: state,
                          child: switch (state.stage) {
                            RideStage.confirming => Column(
                                mainAxisSize: MainAxisSize.min, children: [
                              RideConfirmSheet(
                                origin: _origin,
                                destination: _destination,
                                isLoading:
                                    state.isLoading || _submitGate.isRunning,
                                products: state.products,
                                selectedProductIndex: state.selectedProductIndex,
                                selectedPaymentMethod:
                                    state.selectedPaymentMethod,
                                paymentOptions: state.paymentOptions,
                                onSelectProduct: _controller.selectProduct,
                                onSelectPaymentMethod:
                                    _controller.selectPaymentMethod,
                                onEditOrigin: _editOrigin,
                                onEditDestination: _editDestination,
                                onRequestRide: () => _handleRequestRide(
                                    state.selectedPaymentMethod),
                                friendDriverName: widget.args.friendDriverName,
                                friendRide: widget.args.isFriendRide,
                              ),
                              if (!state.isLoading &&
                                  state.rideId == null &&
                                  state.errorMessage ==
                                      RideRequestRemoteDataSource
                                          .unavailableMessage)
                                Material(
                                  color: Colors.white,
                                  child: TextButton(
                                    onPressed: _controller.initialize,
                                    child: const Text(
                                        'Tentar carregar opções novamente'),
                                  ),
                                ),
                              if (widget.args.isFriendRide && !state.isLoading)
                                Material(
                                  color: Colors.white,
                                  child: Wrap(
                                      alignment: WrapAlignment.center,
                                      children: [
                                        TextButton(
                                            onPressed: () => _replaceFriendRide(
                                                chooseAgain: true),
                                            child: const Text(
                                                'Buscar motorista novamente')),
                                        TextButton(
                                            onPressed: () => _replaceFriendRide(
                                                chooseAgain: false),
                                            child: const Text(
                                                'Escolher Corrida comum')),
                                      ]),
                                ),
                            ]),
                            RideStage.driverAssigned => RideDriverAssignedSheet(
                                etaLabel: etaLabel,
                                driverName: state.driverDisplayName,
                                driverRating: state.driver?.rating,
                                driverPhotoUrl: state.driver?.photoUrl,
                                vehiclePlate: state.vehicle?.licensePlate,
                                vehicleSummary: state.vehicleDisplayName,
                                verificationCode: state.verificationCode,
                                onCall: _callDriver,
                                onChat: _openDriverChat,
                                onShare: _shareRide,
                                onCancel: _handleCancelRide,
                                canCancel: state.canCancel,
                                driverArrived: isDriverArrived,
                                meetingPointAddress: _origin.title,
                                onConfirmComing: () =>
                                    _showPendingActionMessage('Estou indo'),
                              ),
                            RideStage.rideInProgress => isDriverArrived
                                ? RideDriverAssignedSheet(
                                    etaLabel: etaLabel,
                                    driverName: state.driverDisplayName,
                                    driverRating: state.driver?.rating,
                                    driverPhotoUrl: state.driver?.photoUrl,
                                    vehiclePlate: state.vehicle?.licensePlate,
                                    vehicleSummary: state.vehicleDisplayName,
                                    verificationCode: state.verificationCode,
                                    onCall: _callDriver,
                                    onChat: _openDriverChat,
                                    onShare: _shareRide,
                                    onCancel: _handleCancelRide,
                                    canCancel: state.canCancel,
                                    driverArrived: true,
                                    meetingPointAddress: _origin.title,
                                    onConfirmComing: () =>
                                        _showPendingActionMessage('Estou indo'),
                                  )
                                : RideInProgressSheet(
                                    etaLabel: etaLabel,
                                    driverName: state.driverDisplayName,
                                    driverRating: state.driver?.rating,
                                    driverPhotoUrl: state.driver?.photoUrl,
                                    vehiclePlate: state.vehicle?.licensePlate,
                                    vehicleSummary: state.vehicleDisplayName,
                                    onCall: _callDriver,
                                    onChat: _openDriverChat,
                                    onShare: _shareRide,
                                  ),
                            RideStage.completed => RideFinishedSheet(
                                originTitle: _origin.title,
                                destinationTitle: _destination.title,
                                driverName: state.driverDisplayName,
                                driverPhotoUrl: state.driver?.photoUrl,
                                vehicleSummary: state.vehicleDisplayName,
                                vehiclePlate: state.vehicle?.licensePlate,
                                finalPrice: state.confirmedFinalAmount,
                                paymentMethod: state.paymentSummary,
                                onSubmitRating: state.rideId == null
                                    ? null
                                    : (rating) => RideRatingRemoteDataSource()
                                            .submitDriverRating(
                                          rideId: state.rideId!,
                                          rating: rating,
                                        ),
                                onSubmitRatingWithComment:
                                    state.rideId == null ||
                                            !const bool.fromEnvironment(
                                                "TMJ_RATING_FEEDBACK")
                                        ? null
                                        : (rating, comment) =>
                                            RideRatingRemoteDataSource()
                                                .submitDriverRating(
                                                    rideId: state.rideId!,
                                                    rating: rating,
                                                    comment: comment),
                                onFinish: () {
                                  Navigator.of(context)
                                      .popUntil((route) => route.isFirst);
                                },
                                onClearActiveRide: widget.onClearActiveRide,
                              ),
                            _ => RideSearchingSheet(
                                origin: _origin,
                                destination: _destination,
                                product: selectedProduct!,
                                paymentSummary: state.paymentSummary,
                                statusTitle: state.statusTitle,
                                statusDescription: state.statusDescription,
                                driverName: state.driverDisplayName,
                                driverRating: state.driver?.rating,
                                vehicleSummary: state.vehicleDisplayName,
                                plate: state.vehicle?.licensePlate,
                                hasRealtimeTracking: !state.isReconnecting &&
                                    state.realtimeSession != null,
                                hasDriverLocation:
                                    state.showsLiveDriverLocation,
                                isCancelling: state.isCancelling,
                                canCancel: state.canCancel,
                                onSOS: _openSOS,
                                onCancel: _handleCancelRide,
                              ),
                          },
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _MapFloatingButton extends StatelessWidget {
  const _MapFloatingButton(
      {required this.icon, required this.onTap, this.isAccent = false});
  final IconData icon;
  final VoidCallback onTap;
  final bool isAccent;
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withOpacity(0.08),
              blurRadius: 10,
              offset: const Offset(0, 4))
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon,
                color: isAccent
                    ? const Color(0xFFC92D7A)
                    : const Color(0xFF475467),
                size: 24),
          ),
        ),
      ),
    );
  }
}
