import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tmjapp/features/ride_request/presentation/widgets/driver_avatar.dart';

class RideFinishedSheet extends StatefulWidget {
  const RideFinishedSheet({
    super.key,
    required this.originTitle,
    required this.destinationTitle,
    required this.driverName,
    this.driverPhotoUrl,
    this.vehicleSummary,
    this.vehiclePlate,
    required this.finalPrice,
    required this.paymentMethod,
    required this.onFinish,
    this.onSubmitRating,
    this.onSubmitRatingWithComment,
    this.onClearActiveRide,
  });

  final String originTitle;
  final String destinationTitle;
  final String? driverName;
  final String? driverPhotoUrl;
  final String? vehicleSummary;
  final String? vehiclePlate;
  final double? finalPrice;
  final String paymentMethod;
  final VoidCallback onFinish;
  final Future<void> Function(int rating)? onSubmitRating;
  final Future<void> Function(int rating, String? comment)?
      onSubmitRatingWithComment;
  final VoidCallback? onClearActiveRide;

  @override
  State<RideFinishedSheet> createState() => _RideFinishedSheetState();
}

class _RideFinishedSheetState extends State<RideFinishedSheet> {
  int _selectedRating = 0;
  bool _isSubmittingRating = false;
  String? _ratingError;
  final _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_isSubmittingRating) return;
    if (_selectedRating > 0 &&
        (widget.onSubmitRating != null ||
            widget.onSubmitRatingWithComment != null)) {
      setState(() {
        _isSubmittingRating = true;
        _ratingError = null;
      });
      try {
        final comment = _commentController.text.trim();
        final submitWithComment = widget.onSubmitRatingWithComment;
        if (submitWithComment != null) {
          await submitWithComment(
              _selectedRating, comment.isEmpty ? null : comment);
        } else {
          await widget.onSubmitRating!(_selectedRating);
        }
      } catch (error) {
        if (!mounted) return;
        setState(() {
          _isSubmittingRating = false;
          _ratingError = error.toString().replaceFirst('Exception: ', '');
        });
        return;
      }
    }
    if (!mounted) return;
    widget.onClearActiveRide?.call();
    widget.onFinish();
  }

  @override
  Widget build(BuildContext context) {
    final finalPrice = widget.finalPrice;
    final driverFirstName =
        (widget.driverName ?? 'o motorista').split(' ').first;
    final vehicleInfo = [
      widget.vehicleSummary?.trim(),
      widget.vehiclePlate?.trim(),
    ].whereType<String>().where((value) => value.isNotEmpty).join(' • ');

    return Container(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Título no topo superior esquerdo
          Text(
            'Viagem Finalizada',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: const Color(0xFF1E293B),
            ),
          ),
          const SizedBox(height: 24),

          // --- CARD RESUMO ---
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Colors.white, Color(0xFFF9FAFB)],
              ),
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.06),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: Column(
              children: [
                Text(
                  'VALOR FINAL DA CORRIDA',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF98A2B3),
                    letterSpacing: 0.5,
                  ),
                ),
                Text(
                  finalPrice == null
                      ? 'Valor aguardando confirmação'
                      : 'R\$ ${finalPrice.toStringAsFixed(2).replaceAll('.', ',')}',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: finalPrice == null ? 16 : 28,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.payments_outlined,
                        color: Color(0xFFC92D7A), size: 16),
                    const SizedBox(width: 6),
                    Text(
                      widget.paymentMethod,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFFC92D7A),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(height: 1, color: const Color(0xFFF1F5F9)),
                const SizedBox(height: 18),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _RouteDetailColumn(label: 'DISTÂNCIA', value: '6.2 km'),
                    _RouteDetailColumn(label: 'TEMPO', value: '14 min'),
                  ],
                ),
                const SizedBox(height: 18),
                _RoutePoint(
                    label: 'ORIGEM',
                    value: widget.originTitle,
                    isFilled: false),
                _RoutePoint(
                    label: 'DESTINO',
                    value: widget.destinationTitle,
                    isFilled: true),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // --- CARD DE AVALIAÇÃO ---
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFF1F5F9)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    DriverAvatar(
                      photoUrl: widget.driverPhotoUrl,
                      size: 54,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.driverName ?? 'João Santos',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF101828),
                            ),
                          ),
                          Text(
                            vehicleInfo.isEmpty
                                ? 'Veículo não informado'
                                : vehicleInfo,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF667085),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'Como foi sua experiência com $driverFirstName?',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF1E293B),
                  ),
                ),
                const SizedBox(height: 12),
                Semantics(
                  label: _selectedRating == 0
                      ? 'Avaliar motorista, de 1 a 5 estrelas'
                      : 'Avaliação selecionada: $_selectedRating de 5 estrelas',
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(5, (index) {
                      final rating = index + 1;
                      final selected = rating <= _selectedRating;
                      return IconButton(
                        tooltip:
                            '$rating ${rating == 1 ? 'estrela' : 'estrelas'}',
                        onPressed: _isSubmittingRating
                            ? null
                            : () => setState(() => _selectedRating = rating),
                        icon: Icon(
                          selected
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          color: const Color(0xFFC92D7A),
                          size: 36,
                        ),
                      );
                    }),
                  ),
                ),
                if (_selectedRating > 0) ...[
                  const SizedBox(height: 4),
                  Text(
                    '$_selectedRating ${_selectedRating == 1 ? 'estrela selecionada' : 'estrelas selecionadas'}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFC92D7A),
                    ),
                  ),
                ],
                if (_selectedRating > 0 &&
                    widget.onSubmitRatingWithComment != null) ...[
                  const SizedBox(height: 12),
                  TextField(
                    controller: _commentController,
                    enabled: !_isSubmittingRating,
                    maxLines: 3,
                    maxLength: 500,
                    decoration: const InputDecoration(
                      labelText: 'Comentário opcional',
                      helperText:
                          'Só a equipe de suporte da TMJ pode ler este comentário.',
                      helperMaxLines: 2,
                      hintText:
                          'Conte como foi a corrida, sem informar dados pessoais.',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
                if (_ratingError != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _ratingError!,
                    textAlign: TextAlign.center,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFB42318),
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 24),

          // --- BOTÃO CONCLUIR ---
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _isSubmittingRating ? null : _finish,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC92D7A),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(18)),
              ),
              child: Text(
                _isSubmittingRating ? 'ENVIANDO AVALIAÇÃO...' : 'CONCLUIR',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// --- SUB-WIDGETS (CLASSES AUXILIARES) ---

class _RouteDetailColumn extends StatelessWidget {
  const _RouteDetailColumn({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF98A2B3),
          ),
        ),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF1E293B),
          ),
        ),
      ],
    );
  }
}

class _RoutePoint extends StatelessWidget {
  const _RoutePoint(
      {required this.label, required this.value, required this.isFilled});
  final String label;
  final String value;
  final bool isFilled;
  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            const Icon(Icons.circle, color: Color(0xFFC92D7A), size: 14),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF98A2B3),
                    ),
                  ),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF344054),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        if (!isFilled)
          Padding(
            padding: const EdgeInsets.only(left: 6),
            child: Container(
              width: 2,
              height: 16,
              color: const Color(0xFFE4E7EC),
            ),
          ),
      ],
    );
  }
}
