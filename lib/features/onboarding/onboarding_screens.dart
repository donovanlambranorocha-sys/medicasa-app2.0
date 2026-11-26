import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../shared/widgets/medicasa_logo.dart';

/// PANTALLA 1: Splash inicial con degradado azul/turquesa, onda inferior e isotipo blanco.
class SplashScreen extends StatefulWidget {
  final VoidCallback onContinue;

  const SplashScreen({super.key, required this.onContinue});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> {
  @override
  void initState() {
    super.initState();
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (mounted) {
        widget.onContinue();
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: widget.onContinue,
        child: Container(
          width: double.infinity,
          height: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                Color(0xFF0D47A1),
                Color(0xFF00838F),
                Color(0xFF00B8A9),
              ],
            ),
          ),
          child: Stack(
            children: [
              // Onda decorativa inferior idéntica a la lámina 1
              Align(
                alignment: Alignment.bottomCenter,
                child: ClipPath(
                  clipper: _BottomWaveClipper(),
                  child: Container(
                    height: 150,
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
                ),
              ),
              const Center(
                child: MedicasaLogo(
                  size: 112,
                  showText: true,
                  showTagline: true,
                  isWhiteVariant: true,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BottomWaveClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final path = Path()
      ..moveTo(0, size.height * 0.45)
      ..quadraticBezierTo(
        size.width * 0.28,
        size.height * 0.85,
        size.width * 0.62,
        size.height * 0.38,
      )
      ..quadraticBezierTo(
        size.width * 0.84,
        size.height * 0.08,
        size.width,
        size.height * 0.30,
      )
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// PANTALLA 2: Bienvenida y presentación de MEDICASA.
class WelcomeScreen extends StatelessWidget {
  final VoidCallback onStart;
  final VoidCallback onSignIn;

  const WelcomeScreen({
    super.key,
    required this.onStart,
    required this.onSignIn,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceWhite,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 20),
          child: Column(
            children: [
              const Spacer(),
              // Ilustración familiar con escudo médico y medicamentos (Pantalla 2)
              SizedBox(
                height: 220,
                width: 240,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    Container(
                      width: 190,
                      height: 190,
                      decoration: const BoxDecoration(
                        color: AppColors.lightBlueCard,
                        shape: BoxShape.circle,
                      ),
                    ),
                    // Escudo superior con cruz médica
                    Positioned(
                      top: 12,
                      child: Container(
                        width: 52,
                        height: 58,
                        decoration: BoxDecoration(
                          color: AppColors.primaryBlue,
                          borderRadius: BorderRadius.circular(14),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.primaryBlue.withValues(alpha: 0.25),
                              blurRadius: 10,
                              offset: const Offset(0, 4),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 34,
                        ),
                      ),
                    ),
                    // Icono central de familia protegida
                    const Positioned(
                      bottom: 28,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          _FamilyAvatarIcon(
                            icon: Icons.person_rounded,
                            color: AppColors.primaryBlue,
                            size: 62,
                          ),
                          SizedBox(width: 4),
                          _FamilyAvatarIcon(
                            icon: Icons.child_care_rounded,
                            color: AppColors.warningAmber,
                            size: 50,
                          ),
                          SizedBox(width: 4),
                          _FamilyAvatarIcon(
                            icon: Icons.person_3_rounded,
                            color: AppColors.turquoise,
                            size: 60,
                          ),
                        ],
                      ),
                    ),
                    // Cápsula decorativa izquierda
                    Positioned(
                      left: 16,
                      top: 56,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.medication_rounded,
                          color: AppColors.turquoise,
                          size: 22,
                        ),
                      ),
                    ),
                    // Botiquín decorativo derecho
                    Positioned(
                      right: 14,
                      top: 64,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.medical_services_rounded,
                          color: AppColors.primaryBlue,
                          size: 22,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 28),
              const Text(
                'Cuida la salud de\ntu hogar',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryBlue,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 14),
              const Text(
                'Registra tus medicamentos,\ncontrola sus vencimientos y\nrecibe alertas a tiempo.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 14,
                  color: AppColors.textSecondary,
                  height: 1.45,
                ),
              ),
              const Spacer(),
              // Indicadores de página (3 puntos como en la lámina 2)
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    width: 10,
                    height: 10,
                    decoration: const BoxDecoration(
                      color: AppColors.primaryBlue,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.25),
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: AppColors.primaryBlue.withValues(alpha: 0.25),
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: onStart,
                child: const Text('Comenzar'),
              ),
              const SizedBox(height: 10),
              TextButton(
                onPressed: onSignIn,
                child: const Text(
                  '¿Ya tienes cuenta? Inicia sesión',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.primaryBlue,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FamilyAvatarIcon extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;

  const _FamilyAvatarIcon({
    required this.icon,
    required this.color,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        shape: BoxShape.circle,
        border: Border.all(color: Colors.white, width: 2.5),
      ),
      child: Icon(icon, color: color, size: size * 0.62),
    );
  }
}
