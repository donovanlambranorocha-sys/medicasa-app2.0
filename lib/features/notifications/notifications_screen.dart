import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/constants/app_colors.dart';
import '../../core/services/medicasa_controller.dart';

/// PANTALLA 17: Centro e historial de notificaciones (hitos 120, 30, 7 y 0 días).
class NotificationsHistoryScreen extends StatelessWidget {
  final MedicasaController controller;

  const NotificationsHistoryScreen({super.key, required this.controller});

  Color _bellColorForMilestone(int days) {
    if (days == 0) return AppColors.criticalRed;
    if (days <= 30) return AppColors.warningAmber;
    return AppColors.turquoise;
  }

  @override
  Widget build(BuildContext context) {
    final notifications = controller.householdNotifications;
    final dateFmt = DateFormat('dd MMM yyyy');
    final pushEnabled = controller.currentUser?.notificationsEnabled ?? true;

    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      appBar: AppBar(
        title: const Text('Notificaciones'),
      ),
      body: Column(
        children: [
          // Aviso claro cuando los permisos push están desactivados (Sección 19.7)
          if (!pushEnabled)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(18, 10, 18, 4),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.lightAmberCard,
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.notifications_off_outlined,
                    color: AppColors.warningAmber,
                  ),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Las notificaciones push están desactivadas en este dispositivo. Puedes seguir consultando el historial de alertas del hogar aquí.',
                      style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                    ),
                  ),
                ],
              ),
            ),
          Expanded(
            child: notifications.isEmpty
                ? const Center(
                    child: Text(
                      'No hay alertas registradas hasta el momento.',
                      style: TextStyle(color: AppColors.textSecondary),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    itemCount: notifications.length,
                    separatorBuilder: (_, __) => const Divider(height: 22),
                    itemBuilder: (context, index) {
                      final item = notifications[index];
                      final color = _bellColorForMilestone(item.milestoneDays);

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: color.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.notifications_active_rounded,
                              color: color,
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.titleLabel,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  item.productDisplayName,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${dateFmt.format(item.targetExpirationDate)} · ${item.messageBody}',
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
