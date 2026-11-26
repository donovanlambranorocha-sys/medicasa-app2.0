import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';
import '../../core/services/medicasa_controller.dart';
import '../../core/utils/expiration_calculator.dart';
import '../../shared/models/medicasa_models.dart';
import '../../shared/widgets/expiration_status_badge.dart';

/// PANTALLA 14: Próximos vencimientos y vencidos con pestañas "Por vencer" | "Vencidos"
/// y referencia visual de estados (Pantalla 22).
class UpcomingExpirationsScreen extends StatefulWidget {
  final MedicasaController controller;
  final bool initialShowExpired;
  final void Function(InventoryLot lot) onTapLot;

  const UpcomingExpirationsScreen({
    super.key,
    required this.controller,
    this.initialShowExpired = false,
    required this.onTapLot,
  });

  @override
  State<UpcomingExpirationsScreen> createState() =>
      _UpcomingExpirationsScreenState();
}

class _UpcomingExpirationsScreenState extends State<UpcomingExpirationsScreen> {
  late bool _showExpired;

  @override
  void initState() {
    super.initState();
    _showExpired = widget.initialShowExpired;
  }

  @override
  Widget build(BuildContext context) {
    final dateFmt = DateFormat('dd MMM yyyy');
    final lots = _showExpired
        ? widget.controller.expiredLots
        : widget.controller.expiringSoonLots;

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Próximos vencimientos'),
      ),
      body: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Column(
          children: [
            // Pestañas "Por vencer" | "Vencidos" (Pantalla 14)
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: AppColors.scaffoldBackground,
                borderRadius: BorderRadius.circular(24),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showExpired = false),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: !_showExpired
                              ? AppColors.turquoise
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Por vencer (${widget.controller.expiringSoonLots.length})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: !_showExpired
                                ? Colors.white
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: GestureDetector(
                      onTap: () => setState(() => _showExpired = true),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10),
                        decoration: BoxDecoration(
                          color: _showExpired
                              ? AppColors.criticalRed
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Vencidos (${widget.controller.expiredLots.length})',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: _showExpired
                                ? Colors.white
                                : AppColors.textSecondary,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_showExpired)
              Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.lightRedCard,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: AppColors.criticalRed,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Evita utilizar productos vencidos. Consulta las instrucciones del fabricante o puntos de recolección autorizados para su disposición segura.',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: lots.isEmpty
                  ? const Center(
                      child: Text(
                        'No hay registros en esta categoría.',
                        style: TextStyle(color: AppColors.textSecondary),
                      ),
                    )
                  : ListView.builder(
                      itemCount: lots.length,
                      itemBuilder: (context, index) {
                        final lot = lots[index];
                        final status = lot.dynamicStatus();
                        final statusColor =
                            ExpirationCalculator.statusColor(status);

                        return Card(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: ListTile(
                            onTap: () => widget.onTapLot(lot),
                            leading: ExpirationStatusDot(status: status),
                            title: Text(
                              lot.catalogItem.displayName,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 2),
                                Text(
                                  ExpirationCalculator.statusSubtitle(
                                    lot.expirationDate,
                                  ),
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor,
                                  ),
                                ),
                                if (lot.expirationDate != null)
                                  Text(
                                    dateFmt.format(lot.expirationDate!),
                                    style: const TextStyle(
                                      fontSize: 12,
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
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// PANTALLA 22: Guía de estados semánticos y variantes de marca de MEDICASA v1.1.
class StatusAndAlertsReferenceScreen extends StatelessWidget {
  const StatusAndAlertsReferenceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Estados y política de alertas v1.1'),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: const [
          Text(
            'Clasificación dinámica (America/Bogota)',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          SizedBox(height: 12),
          ExpirationStatusBannerCard(
            status: ExpirationStatus.vigente,
            subtitle: 'Vence en más de 120 días',
          ),
          SizedBox(height: 10),
          ExpirationStatusBannerCard(
            status: ExpirationStatus.porVencer,
            subtitle: 'Vence entre 1 y 120 días (hitos 120, 30 y 7 días)',
          ),
          SizedBox(height: 10),
          ExpirationStatusBannerCard(
            status: ExpirationStatus.venceHoy,
            subtitle: 'Su vencimiento es hoy (hito 0 días)',
          ),
          SizedBox(height: 10),
          ExpirationStatusBannerCard(
            status: ExpirationStatus.vencido,
            subtitle: 'La fecha de vencimiento ya pasó',
          ),
          SizedBox(height: 22),
          Text(
            'Responsabilidad sanitaria (Sección 16)',
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.primaryBlue,
            ),
          ),
          SizedBox(height: 8),
          Text(
            AppConstants.safetyDisclaimer,
            style: TextStyle(
              fontSize: 12.5,
              color: AppColors.textSecondary,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}
