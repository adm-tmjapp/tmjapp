import 'package:flutter/material.dart';
import 'package:tmjapp/features/ride_request/presentation/controllers/ride_request_state.dart';

/// The quote's ETA is only an estimate; a cached point must not imply live ETA.
String liveTrackingEtaLabel(RideRequestState state) {
  final estimate = state.selectedProduct?.etaLabel.trim() ?? '';
  return state.showsLiveDriverLocation && estimate.isNotEmpty
      ? estimate
      : 'Sem previsão';
}

class RideTrackingPanel extends StatelessWidget {
  const RideTrackingPanel({
    super.key,
    required this.state,
    required this.child,
  });

  final RideRequestState state;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (!state.isTrackingRide) return child;

    final String title;
    final String description;
    if (state.isReconnecting) {
      title = 'Reconectando…';
      final lastStatus = state.lastStatusConfirmedAt;
      description = lastStatus == null
          ? 'Buscando o último status da corrida.'
          : 'Último status confirmado às ${_formatTime(context, lastStatus)}.';
    } else if (state.isTrackingDriver && !state.showsLiveDriverLocation) {
      final lastLocation = state.driverLocationUpdatedAt;
      title = lastLocation == null
          ? 'Aguardando localização do motorista'
          : 'Localização do motorista desatualizada';
      description = lastLocation == null
          ? 'O status da corrida continua sendo atualizado.'
          : 'Última posição conhecida às ${_formatTime(context, lastLocation)}.';
    } else {
      return child;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          container: true,
          liveRegion: true,
          child: Container(
            width: double.infinity,
            color: const Color(0xFFFFF7E6),
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  state.isReconnecting ? Icons.sync : Icons.location_off,
                  size: 20,
                  color: const Color(0xFF713F12),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF713F12),
                        ),
                      ),
                      Text(
                        description,
                        style: const TextStyle(color: Color(0xFF713F12)),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        child,
      ],
    );
  }

  String _formatTime(BuildContext context, DateTime instant) {
    return MaterialLocalizations.of(context).formatTimeOfDay(
      TimeOfDay.fromDateTime(instant.toLocal()),
      alwaysUse24HourFormat: true,
    );
  }
}
