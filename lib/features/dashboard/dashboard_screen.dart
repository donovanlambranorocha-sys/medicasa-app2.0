import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/medicasa_controller.dart';
import '../../core/utils/expiration_calculator.dart';
import '../../shared/models/medicasa_models.dart';
import '../../shared/widgets/expiration_status_badge.dart';
import '../../shared/widgets/medicasa_logo.dart';

/// PANTALLA 8: Panel principal (Dashboard) idéntico a la lámina visual oficial
/// y cumplimiento de la Sección 11.3 del Expediente Técnico.
class DashboardScreen extends StatelessWidget {
  final MedicasaController controller;
  final VoidCallback onOpenNotifications;
  final VoidCallback onOpenExpiringSoon;
  final VoidCallback onOpenExpired;
  final VoidCallback onOpenInventory;
  final VoidCallback onOpenHouseholdSettings;
  final void Function(InventoryLot lot) onOpenLotDetail;

  const DashboardScreen({
    super.key,
    required this.controller,
    required this.onOpenNotifications,
    required this.onOpenExpiringSoon,
    required this.onOpenExpired,
    required this.onOpenInventory,
    required this.onOpenHouseholdSettings,
    required this.onOpenLotDetail,
  });

  @override
  Widget build(BuildContext context) {
    final userName = controller.currentUser?.firstName ?? 'Ana';
    final householdName = controller.activeHousehold?.name ?? 'Familia Rodríguez';
    final dateFmt = DateFormat('dd MMM yyyy');

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
      children: [
        // Cabecera: "Hola, Ana 👋" y campana de notificaciones
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Hola, $userName 👋',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: onOpenHouseholdSettings,
                    borderRadius: BorderRadius.circular(18),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.lightBlueCard,
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Flexible(
                            child: Text(
                              'Hogar: $householdName',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryBlue,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.keyboard_arrow_down_rounded,
                            size: 17,
                            color: AppColors.primaryBlue,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Stack(
              children: [
                IconButton(
                  onPressed: onOpenNotifications,
                  style: IconButton.styleFrom(
                    backgroundColor: AppColors.surfaceWhite,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                      side: const BorderSide(color: AppColors.borderLight),
                    ),
                  ),
                  icon: const Icon(
                    Icons.notifications_none_rounded,
                    color: AppColors.primaryBlue,
                    size: 25,
                  ),
                ),
                if (controller.householdNotifications.isNotEmpty)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Container(
                      width: 9,
                      height: 9,
                      decoration: const BoxDecoration(
                        color: AppColors.criticalRed,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),

        // Grid 2x2 de tarjetas de resumen como en la Pantalla 8 de la lámina
        Row(
          children: [
            Expanded(
              child: _DashboardMetricCard(
                value: '${controller.totalProductsCount}',
                label: 'Productos',
                subtitle: '${controller.vigentesCount} vigentes (>120d)',
                backgroundColor: const Color(0xFFE6F6F4),
                valueColor: AppColors.textPrimary,
                labelColor: AppColors.successGreen,
                onTap: onOpenInventory,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DashboardMetricCard(
                value: '${controller.totalMedicationsCount}',
                label: 'Medicamentos',
                subtitle: 'En inventario',
                backgroundColor: AppColors.lightBlueCard,
                valueColor: AppColors.textPrimary,
                labelColor: AppColors.primaryBlue,
                onTap: onOpenInventory,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _DashboardMetricCard(
                value: '${controller.totalFirstAidCount}',
                label: 'Botiquín',
                subtitle: 'Primeros auxilios',
                backgroundColor: AppColors.lightGreenCard,
                valueColor: AppColors.textPrimary,
                labelColor: AppColors.successGreen,
                onTap: onOpenInventory,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _DashboardMetricCard(
                value: '${controller.porVencerCount}',
                label: 'Por vencer',
                subtitle: '1 a 120 días / Hoy',
                backgroundColor: AppColors.lightAmberCard,
                valueColor: AppColors.textPrimary,
                labelColor: AppColors.warningAmber,
                onTap: onOpenExpiringSoon,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Quinta fila: Tarjeta de "Vencido" a la izquierda + Ilustración de Botiquín a la derecha (Pantalla 8)
        Row(
          children: [
            Expanded(
              child: _DashboardMetricCard(
                value: '${controller.vencidosCount}',
                label: 'Vencido',
                subtitle: 'Retirar del botiquín',
                backgroundColor: AppColors.lightRedCard,
                valueColor: AppColors.textPrimary,
                labelColor: AppColors.criticalRed,
                onTap: onOpenExpired,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Container(
                height: 100,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.surfaceWhite,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: AppColors.borderLight),
                ),
                child: const Center(
                  child: FirstAidKitIllustration(size: 76),
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 22),

        // Sección de Próximos Vencimientos (Sección 11.3 Dashboard)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Próximos vencimientos',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            TextButton(
              onPressed: onOpenExpiringSoon,
              child: const Text(
                'Ver todos',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryBlue,
                ),
              ),
            ),
          ],
        ),
        if (controller.expiringSoonLots.isEmpty && controller.expiredLots.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite,
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Text(
              'No hay productos próximos a vencer en los próximos 120 días.',
              style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
            ),
          )
        else
          ...([...controller.expiringSoonLots, ...controller.expiredLots]
              .take(3)
              .map((lot) {
            final status = lot.dynamicStatus();
            final statusColor = ExpirationCalculator.statusColor(status);
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                onTap: () => onOpenLotDetail(lot),
                leading: ExpirationStatusDot(status: status),
                title: Text(
                  lot.catalogItem.displayName,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ExpirationCalculator.statusSubtitle(lot.expirationDate),
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                        color: statusColor,
                      ),
                    ),
                    if (lot.expirationDate != null)
                      Text(
                        '${dateFmt.format(lot.expirationDate!)} · Lote ${lot.lotNumber ?? '-'}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textSecondary,
                        ),
                      ),
                  ],
                ),
                trailing: const Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.textSecondary,
                ),
              ),
            );
          })),
      ],
    );
  }
}

class _DashboardMetricCard extends StatelessWidget {
  final String value;
  final String label;
  final String subtitle;
  final Color backgroundColor;
  final Color valueColor;
  final Color labelColor;
  final VoidCallback onTap;

  const _DashboardMetricCard({
    required this.value,
    required this.label,
    required this.subtitle,
    required this.backgroundColor,
    required this.valueColor,
    required this.labelColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              value,
              style: TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.w800,
                color: valueColor,
                height: 1.1,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w700,
                color: labelColor,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
