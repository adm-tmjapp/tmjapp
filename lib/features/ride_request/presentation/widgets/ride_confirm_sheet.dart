import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:tmjapp/features/destination_search/domain/entities/route_location.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_method.dart';
import 'package:tmjapp/features/ride_request/presentation/utils/ride_vehicle_visuals.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_payment_option.dart';
import 'package:tmjapp/features/ride_request/domain/entities/ride_product.dart';

class RideConfirmSheet extends StatelessWidget {
  const RideConfirmSheet({
    super.key,
    required this.origin,
    required this.destination,
    required this.isLoading,
    required this.products,
    required this.selectedProductIndex,
    required this.selectedPaymentMethod,
    required this.paymentOptions,
    required this.onSelectProduct,
    required this.onSelectPaymentMethod,
    required this.onEditOrigin,
    required this.onEditDestination,
    required this.onRequestRide,
    this.friendDriverName,
    this.friendRide = false,
  });

  final RouteLocation origin;
  final RouteLocation destination;
  final bool isLoading;
  final List<RideProduct> products;
  final int selectedProductIndex;
  final RidePaymentMethod selectedPaymentMethod;
  final List<RidePaymentOption> paymentOptions;
  final ValueChanged<int> onSelectProduct;
  final ValueChanged<RidePaymentMethod> onSelectPaymentMethod;
  final VoidCallback onEditOrigin;
  final VoidCallback onEditDestination;
  final VoidCallback onRequestRide;
  final String? friendDriverName;
  final bool friendRide;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
      // Limitando a altura máxima do BottomSheet para 60% da tela
      // Assim o mapa e o topo nunca irão desaparecer!
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.60,
      ),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(28),
          topRight: Radius.circular(28),
        ),
      ),
      // Retiramos o SingleChildScrollView global e usamos uma Column principal
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Cabeçalho Fixo (Tracejado + Título)
          Center(
            child: Container(
              width: 48,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFE2E8F0),
                borderRadius: BorderRadius.circular(999),
              ),
            ),
          ),
          const SizedBox(height: 24),
          if ((friendDriverName ?? '').isNotEmpty) ...[
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFFDF2F8),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFF3C5DC)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.people_alt_outlined,
                      color: Color(0xFFC92D7A)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Corrida Amigo com $friendDriverName',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF831843),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            'ESCOLHA SEU VEÍCULO',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF64748B),
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 16),

          // 2. Área Rolável (Apenas os veículos)
          // O Flexible permite que a lista ocupe o espaço restante sem quebrar a tela
          Flexible(
            child: SingleChildScrollView(
              child: isLoading
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 36),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : Column(
                      children: products.asMap().entries.map((entry) {
                        final index = entry.key;
                        final product = entry.value;
                        final isSelected = index == selectedProductIndex;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(16),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(16),
                              onTap: () => onSelectProduct(index),
                              child: AnimatedContainer(
                                key: ValueKey('ride-product-${product.id}'),
                                duration: const Duration(milliseconds: 180),
                                curve: Curves.easeOut,
                                padding: const EdgeInsets.all(16),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? const Color(0xFFFDF2F8)
                                      : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: isSelected
                                        ? const Color(0xFFC92D7A)
                                        : const Color(0xFFE2E8F0),
                                    width: isSelected ? 2 : 1,
                                  ),
                                  boxShadow: isSelected
                                      ? const [
                                          BoxShadow(
                                            color: Color(0x26C92D7A),
                                            blurRadius: 12,
                                            offset: Offset(0, 4),
                                          ),
                                        ]
                                      : const [],
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 52,
                                      height: 52,
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? const Color(0xFFC92D7A)
                                            : Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        RideVehicleVisuals.iconFor(
                                            product.name),
                                        color: isSelected
                                            ? Colors.white
                                            : const Color(0xFF334155),
                                        size: 28,
                                      ),
                                    ),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            product.name,
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 16,
                                              fontWeight: FontWeight.w800,
                                              color: const Color(0xFF0F172A),
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Text(
                                            '${product.etaLabel} • ${product.subtitle}',
                                            style: GoogleFonts.plusJakartaSans(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                              color: const Color(0xFF64748B),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Text(
                                      'R\$ ${product.estimatedPrice.toStringAsFixed(2).replaceAll('.', ',')}',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }).toList(),
                    ),
            ),
          ),

          // 3. Rodapé Fixo (Forma de pagamento + Botão Solicitar)
          // Estes itens nunca mais sumirão da tela
          const SizedBox(height: 12),
          if (friendRide && paymentOptions.isEmpty)
            const Text(
                'Pagamento em dinheiro não disponível para esta corrida.')
          else
            _PaymentCard(
              selectedPaymentMethod: selectedPaymentMethod,
              paymentOptions: paymentOptions,
              onSelectPaymentMethod: onSelectPaymentMethod,
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 54,
            child: ElevatedButton(
              onPressed: isLoading ||
                      selectedProductIndex < 0 ||
                      (friendRide && paymentOptions.isEmpty)
                  ? null
                  : onRequestRide,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFC92D7A),
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: Text(
                'SOLICITAR TMJ',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentCard extends StatelessWidget {
  const _PaymentCard({
    required this.selectedPaymentMethod,
    required this.paymentOptions,
    required this.onSelectPaymentMethod,
  });

  final RidePaymentMethod selectedPaymentMethod;
  final List<RidePaymentOption> paymentOptions;
  final ValueChanged<RidePaymentMethod> onSelectPaymentMethod;

  // Função auxiliar para garantir o nome caso a opção não venha da API
  String _getFallbackLabel(RidePaymentMethod method) {
    switch (method) {
      case RidePaymentMethod.pix:
        return 'Pix';
      case RidePaymentMethod.cash:
        return 'Dinheiro';
      case RidePaymentMethod.card:
        return 'Cartão';
    }
  }

  @override
  Widget build(BuildContext context) {
    final selectedOption = paymentOptions
        .where((option) => option.method == selectedPaymentMethod)
        .cast<RidePaymentOption?>()
        .firstWhere(
          (option) => option != null,
          orElse: () => null,
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFF1F5F9)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Icon(
              _iconForMethod(selectedPaymentMethod),
              color: const Color(0xFF3B82F6),
              size: 20,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              // Pega o nome da API, se não existir, usa a nossa função de segurança
              selectedOption?.label ?? _getFallbackLabel(selectedPaymentMethod),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF1E293B),
              ),
            ),
          ),
          PopupMenuButton<RidePaymentMethod>(
            initialValue: selectedPaymentMethod,
            onSelected: onSelectPaymentMethod,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            itemBuilder: (context) {
              // 1. Mapeia as opções que já vieram
              final items = paymentOptions
                  .map(
                    (option) => PopupMenuItem<RidePaymentMethod>(
                      value: option.method,
                      child: Row(
                        children: [
                          Icon(
                            _iconForMethod(option.method),
                            size: 18,
                            color: const Color(0xFF3B82F6),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              option.label,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF1E293B),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                  .toList();

              // 2. Verifica se a opção "Dinheiro" já existe na lista
              final hasCash = paymentOptions
                  .any((opt) => opt.method == RidePaymentMethod.cash);

              // 3. Se não existir, injetamos ela manualmente no menu!
              if (!hasCash) {
                items.add(
                  PopupMenuItem<RidePaymentMethod>(
                    value: RidePaymentMethod.cash,
                    child: Row(
                      children: [
                        Icon(
                          _iconForMethod(RidePaymentMethod.cash),
                          size: 18,
                          color: const Color(0xFF3B82F6),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Dinheiro',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF1E293B),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }

              return items;
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Text(
                'Alterar',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFEA580C),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  IconData _iconForMethod(RidePaymentMethod method) {
    switch (method) {
      case RidePaymentMethod.pix:
        return Icons.pix_rounded;
      case RidePaymentMethod.cash:
        return Icons.payments_rounded;
      case RidePaymentMethod.card:
        return Icons.credit_card_rounded;
    }
  }
}
