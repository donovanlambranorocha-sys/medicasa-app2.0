import 'package:flutter/material.dart';

/// Paleta cromática oficial de MEDICASA v1.1 (Sección 18.2 y lámina visual).
class AppColors {
  AppColors._();

  /// Azul principal (#0D47A1) - Marca, títulos, navegación y acciones principales.
  static const Color primaryBlue = Color(0xFF0D47A1);

  /// Azul intermedio para degradados de Splash y cabeceras.
  static const Color primaryBlueLight = Color(0xFF1565C0);

  /// Turquesa (#00B8A9) - Acciones secundarias, selección y acentos.
  static const Color turquoise = Color(0xFF00B8A9);

  /// Azul claro (#E3F2FD) - Fondos de tarjetas informativas.
  static const Color lightBlueCard = Color(0xFFE3F2FD);

  /// Fondo suave turquesa/verde para tarjetas del Dashboard.
  static const Color lightGreenCard = Color(0xFFE8F5E9);

  /// Fondo suave ámbar para tarjetas de "Por vencer".
  static const Color lightAmberCard = Color(0xFFFFF8E1);

  /// Fondo suave rojo para tarjetas de "Vencido / Vence hoy".
  static const Color lightRedCard = Color(0xFFFFEBEE);

  /// Fondo general (#F5F7FA) - Gris azulado para fondos de pantallas.
  static const Color scaffoldBackground = Color(0xFFF5F7FA);

  /// Éxito / vigente (#43A047) - Verde para confirmaciones y estado vigente.
  static const Color successGreen = Color(0xFF43A047);

  /// Advertencia (#F9A825) - Ámbar para productos próximos a vencer (1 a 120 días).
  static const Color warningAmber = Color(0xFFF9A825);

  /// Vencido / crítico (#E53935) - Rojo para vencimiento alcanzado o superado.
  static const Color criticalRed = Color(0xFFE53935);

  /// Texto principal oscuro para lectura óptima.
  static const Color textPrimary = Color(0xFF1F2937);

  /// Texto secundario (#6B7280) - Gris para ayudas, metadatos y descripciones.
  static const Color textSecondary = Color(0xFF6B7280);

  /// Bordes suaves de campos de texto y divisores.
  static const Color borderLight = Color(0xFFE5E7EB);

  /// Blanco (#FFFFFF) - Tarjetas y superficies.
  static const Color surfaceWhite = Color(0xFFFFFFFF);
}
