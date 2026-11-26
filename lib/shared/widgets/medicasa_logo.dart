import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';

/// Isotipo y Logotipo oficial de MEDICASA (Sección 18.1 y Lámina 22):
/// Integra una casa (entorno familiar), una cruz médica (cuidado y primeros auxilios)
/// y una cápsula inclinada (inventario de medicamentos).
class MedicasaLogo extends StatelessWidget {
  final double size;
  final bool showText;
  final bool showTagline;
  final bool isWhiteVariant;
  final bool horizontal;

  const MedicasaLogo({
    super.key,
    this.size = 76,
    this.showText = true,
    this.showTagline = false,
    this.isWhiteVariant = false,
    this.horizontal = false,
  });

  @override
  Widget build(BuildContext context) {
    final iconWidget = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MedicasaIsotipoPainter(isWhiteVariant: isWhiteVariant),
      ),
    );

    if (!showText) return iconWidget;

    final titleWidget = Text(
      'MEDICASA',
      style: TextStyle(
        fontSize: size * 0.34,
        fontWeight: FontWeight.w800,
        letterSpacing: 0.8,
        color: isWhiteVariant ? Colors.white : AppColors.primaryBlue,
      ),
    );

    if (horizontal) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          iconWidget,
          const SizedBox(width: 12),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              titleWidget,
              if (showTagline)
                Text(
                  'Tu botiquín del hogar siempre al día',
                  style: TextStyle(
                    fontSize: size * 0.17,
                    color: isWhiteVariant
                        ? Colors.white.withValues(alpha: 0.9)
                        : AppColors.textSecondary,
                  ),
                ),
            ],
          ),
        ],
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        iconWidget,
        const SizedBox(height: 8),
        titleWidget,
        if (showTagline) ...[
          const SizedBox(height: 6),
          Text(
            'Tu botiquín del hogar\nsiempre al día',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: size * 0.19,
              height: 1.3,
              fontWeight: FontWeight.w500,
              color: isWhiteVariant
                  ? Colors.white.withValues(alpha: 0.92)
                  : AppColors.textPrimary,
            ),
          ),
        ],
      ],
    );
  }
}

class _MedicasaIsotipoPainter extends CustomPainter {
  final bool isWhiteVariant;

  _MedicasaIsotipoPainter({required this.isWhiteVariant});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final houseFillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: isWhiteVariant
            ? [Colors.white, const Color(0xFFE0F7FA)]
            : [const Color(0xFF26C6DA), AppColors.turquoise, AppColors.primaryBlue],
      ).createShader(Rect.fromLTWH(0, 0, w, h))
      ..style = PaintingStyle.fill;

    // Cuerpo de la casa con techo a dos aguas y chimenea
    final housePath = Path()
      ..moveTo(w * 0.50, h * 0.10)
      ..lineTo(w * 0.88, h * 0.42)
      ..lineTo(w * 0.79, h * 0.42)
      ..lineTo(w * 0.79, h * 0.82)
      ..quadraticBezierTo(w * 0.79, h * 0.88, w * 0.72, h * 0.88)
      ..lineTo(w * 0.28, h * 0.88)
      ..quadraticBezierTo(w * 0.21, h * 0.88, w * 0.21, h * 0.82)
      ..lineTo(w * 0.21, h * 0.42)
      ..lineTo(w * 0.12, h * 0.42)
      ..close();

    // Chimenea derecha
    final chimneyRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(w * 0.67, h * 0.16, w * 0.10, h * 0.18),
      Radius.circular(w * 0.02),
    );
    canvas.drawRRect(chimneyRect, houseFillPaint);
    canvas.drawPath(housePath, houseFillPaint);

    // Ventana blanca circular central con cruz médica
    final centerCirclePaint = Paint()
      ..color = isWhiteVariant ? AppColors.primaryBlue : Colors.white
      ..style = PaintingStyle.fill;

    canvas.drawCircle(
      Offset(w * 0.50, h * 0.54),
      w * 0.21,
      centerCirclePaint,
    );

    // Cruz médica en el centro
    final crossPaint = Paint()
      ..color = isWhiteVariant ? Colors.white : AppColors.turquoise
      ..style = PaintingStyle.fill;

    final crossV = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.54),
        width: w * 0.085,
        height: w * 0.24,
      ),
      Radius.circular(w * 0.02),
    );
    final crossH = RRect.fromRectAndRadius(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.54),
        width: w * 0.24,
        height: w * 0.085,
      ),
      Radius.circular(w * 0.02),
    );
    canvas.drawRRect(crossV, crossPaint);
    canvas.drawRRect(crossH, crossPaint);

    // Cápsula inclinada en la esquina inferior derecha (idéntica al isotipo oficial)
    canvas.save();
    canvas.translate(w * 0.68, h * 0.76);
    canvas.rotate(-math.pi / 4.2);

    final capsuleWidth = w * 0.36;
    final capsuleHeight = h * 0.17;
    final capsuleRect = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: capsuleWidth, height: capsuleHeight),
      Radius.circular(capsuleHeight / 2),
    );

    final borderPaint = Paint()
      ..color = AppColors.primaryBlue
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.032;

    final leftHalfPaint = Paint()
      ..color = const Color(0xFF80DEEA)
      ..style = PaintingStyle.fill;

    final rightHalfPaint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.clipRRect(capsuleRect);
    canvas.drawRect(
      Rect.fromLTWH(-capsuleWidth / 2, -capsuleHeight / 2, capsuleWidth / 2, capsuleHeight),
      leftHalfPaint,
    );
    canvas.drawRect(
      Rect.fromLTWH(0, -capsuleHeight / 2, capsuleWidth / 2, capsuleHeight),
      rightHalfPaint,
    );
    canvas.restore();

    canvas.drawRRect(capsuleRect, borderPaint);
    canvas.drawLine(
      Offset(0, -capsuleHeight / 2),
      Offset(0, capsuleHeight / 2),
      borderPaint,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MedicasaIsotipoPainter oldDelegate) =>
      oldDelegate.isWhiteVariant != isWhiteVariant;
}

/// Ilustración de botiquín para la tarjeta del Dashboard (Pantalla 8 de la lámina).
class FirstAidKitIllustration extends StatelessWidget {
  final double size;

  const FirstAidKitIllustration({super.key, this.size = 64});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size * 0.85,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned(
            top: 2,
            child: Container(
              width: size * 0.36,
              height: size * 0.18,
              decoration: BoxDecoration(
                border: Border.all(color: AppColors.primaryBlue, width: 3.5),
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          Positioned(
            bottom: 0,
            child: Container(
              width: size * 0.88,
              height: size * 0.66,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFF00B8A9), Color(0xFF0D47A1)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryBlue.withValues(alpha: 0.20),
                    blurRadius: 8,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: size * 0.32,
                  height: size * 0.32,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.add_rounded,
                    color: AppColors.turquoise,
                    size: size * 0.25,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
