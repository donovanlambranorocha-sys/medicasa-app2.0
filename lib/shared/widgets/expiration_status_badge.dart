import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/expiration_calculator.dart';

/// Tarjeta semántica de estado de vencimiento (Pantalla 22 de la lámina oficial).
/// Siempre comunica el estado con icono + texto + color (Sección 18.3).
class ExpirationStatusBannerCard extends StatelessWidget {
  final ExpirationStatus status;
  final String subtitle;

  const ExpirationStatusBannerCard({
    super.key,
    required this.status,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final color = ExpirationCalculator.statusColor(status);
    final bgColor = ExpirationCalculator.statusBackgroundColor(status);
    final icon = ExpirationCalculator.statusIcon(status);
    final title = ExpirationCalculator.statusTitle(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Pill compacto con icono y etiqueta de estado para listas de inventario.
class ExpirationStatusDot extends StatelessWidget {
  final ExpirationStatus status;

  const ExpirationStatusDot({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final color = ExpirationCalculator.statusColor(status);
    final icon = ExpirationCalculator.statusIcon(status);

    return Container(
      width: 28,
      height: 28,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        shape: BoxShape.circle,
      ),
      child: Icon(icon, color: color, size: 17),
    );
  }
}
