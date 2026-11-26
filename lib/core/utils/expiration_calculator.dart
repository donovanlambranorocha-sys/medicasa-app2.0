import 'package:flutter/material.dart';
import '../constants/app_colors.dart';
import '../constants/app_constants.dart';

/// Estados dinámicos de vencimiento según Sección 6.2 y Sección 20 del Expediente v1.1.
enum ExpirationStatus {
  /// Faltan más de 120 días (o no requiere vencimiento).
  vigente,

  /// Faltan entre 1 y 120 días.
  porVencer,

  /// Vencimiento igual a la fecha actual en America/Bogota (0 días).
  venceHoy,

  /// La fecha de vencimiento ya pasó (< 0 días).
  vencido,
}

/// Utilidades de cálculo dinámico de vencimientos y normalización de catálogo.
class ExpirationCalculator {
  ExpirationCalculator._();

  /// Retorna la fecha calendario actual en zona horaria `America/Bogota` (UTC-5).
  static DateTime bogotaToday([DateTime? nowUtc]) {
    final utc = (nowUtc ?? DateTime.now()).toUtc();
    final bogota = utc.subtract(const Duration(hours: 5));
    return DateTime.utc(bogota.year, bogota.month, bogota.day);
  }

  /// Normaliza una fecha cualquiera a fecha calendario pura (sin horas).
  static DateTime dateOnly(DateTime date) {
    return DateTime.utc(date.year, date.month, date.day);
  }

  /// Calcula el número exacto de días calendario restantes hasta `expirationDate`.
  /// Retorna `null` si el producto no tiene fecha de vencimiento.
  static int? daysUntilExpiration(DateTime? expirationDate, {DateTime? referenceDate}) {
    if (expirationDate == null) return null;
    final today = referenceDate != null ? dateOnly(referenceDate) : bogotaToday();
    final target = dateOnly(expirationDate);
    return target.difference(today).inDays;
  }

  /// Clasifica dinámicamente el estado de vencimiento (Sección 6.2 y 20):
  /// - Vigente: > 120 días (o sin fecha de vencimiento)
  /// - Por vencer: 1 a 120 días
  /// - Vence hoy: 0 días
  /// - Vencido: < 0 días
  static ExpirationStatus classify(DateTime? expirationDate, {DateTime? referenceDate}) {
    final days = daysUntilExpiration(expirationDate, referenceDate: referenceDate);
    if (days == null) return ExpirationStatus.vigente;
    if (days < 0) return ExpirationStatus.vencido;
    if (days == 0) return ExpirationStatus.venceHoy;
    if (days <= AppConstants.expiringSoonThresholdDays) {
      return ExpirationStatus.porVencer;
    }
    return ExpirationStatus.vigente;
  }

  /// Retorna los hitos futuros aplicables a un registro (Sección 6.3: Registros tardíos).
  /// Si un producto se registra cuando faltan 20 días, solo retorna `[7, 0]`.
  /// Si ya está vencido, retorna lista vacía `[]`.
  static List<int> applicableFutureMilestones(
    DateTime? expirationDate, {
    DateTime? referenceDate,
  }) {
    final days = daysUntilExpiration(expirationDate, referenceDate: referenceDate);
    if (days == null || days < 0) return const [];
    return AppConstants.notificationMilestonesDays
        .where((milestone) => milestone <= days)
        .toList();
  }

  /// Genera el texto oficial de notificación para cada hito aprobado (Sección 7.3 y 20).
  static String buildOfficialAlertMessage(String productName, int milestoneDays) {
    final cleanName = productName.trim();
    switch (milestoneDays) {
      case 120:
        return 'MEDICASA: $cleanName vencerá dentro de 120 días. Revisa el inventario de tu hogar.';
      case 30:
        return 'MEDICASA: $cleanName está próximo a vencer. Faltan 30 días.';
      case 7:
        return 'MEDICASA: Atención. $cleanName vencerá dentro de 7 días.';
      case 0:
        return 'MEDICASA: $cleanName vence hoy. Verifica su estado y evita utilizar productos vencidos.';
      default:
        return 'MEDICASA: $cleanName vence en $milestoneDays días.';
    }
  }

  /// Etiqueta legible para acompañar el color e icono en tarjetas (Sección 18.3).
  static String statusTitle(ExpirationStatus status) {
    switch (status) {
      case ExpirationStatus.vigente:
        return 'Vigente';
      case ExpirationStatus.porVencer:
        return 'Por vencer';
      case ExpirationStatus.venceHoy:
        return 'Vence hoy';
      case ExpirationStatus.vencido:
        return 'Vencido';
    }
  }

  /// Subtítulo descriptivo con días restantes o fecha vencida.
  static String statusSubtitle(DateTime? expirationDate, {DateTime? referenceDate}) {
    if (expirationDate == null) return 'Sin fecha de vencimiento';
    final days = daysUntilExpiration(expirationDate, referenceDate: referenceDate)!;
    if (days > 120) {
      return 'Vence en más de 120 días ($days días)';
    } else if (days > 1) {
      return 'Vence en $days días';
    } else if (days == 1) {
      return 'Vence mañana (1 día)';
    } else if (days == 0) {
      return 'Su vencimiento es hoy';
    } else {
      final elapsed = days.abs();
      return elapsed == 1 ? 'Venció hace 1 día' : 'Venció hace $elapsed días';
    }
  }

  /// Color principal asociado al estado.
  static Color statusColor(ExpirationStatus status) {
    switch (status) {
      case ExpirationStatus.vigente:
        return AppColors.successGreen;
      case ExpirationStatus.porVencer:
        return AppColors.warningAmber;
      case ExpirationStatus.venceHoy:
      case ExpirationStatus.vencido:
        return AppColors.criticalRed;
    }
  }

  /// Color de fondo suave asociado al estado.
  static Color statusBackgroundColor(ExpirationStatus status) {
    switch (status) {
      case ExpirationStatus.vigente:
        return AppColors.lightGreenCard;
      case ExpirationStatus.porVencer:
        return AppColors.lightAmberCard;
      case ExpirationStatus.venceHoy:
      case ExpirationStatus.vencido:
        return AppColors.lightRedCard;
    }
  }

  /// Icono semántico obligatorio para accesibilidad visual (Sección 18.3: nunca comunicar
  /// el vencimiento únicamente mediante color).
  static IconData statusIcon(ExpirationStatus status) {
    switch (status) {
      case ExpirationStatus.vigente:
        return Icons.check_circle_rounded;
      case ExpirationStatus.porVencer:
        return Icons.access_time_filled_rounded;
      case ExpirationStatus.venceHoy:
        return Icons.event_busy_rounded;
      case ExpirationStatus.vencido:
        return Icons.cancel_rounded;
    }
  }

  /// Normaliza el texto del catálogo global para control de duplicados (Sección 5.3):
  /// minúsculas, sin espacios iniciales/finales, sin espacios repetidos y sin tildes.
  static String normalizeCatalogText(String input) {
    const accents = 'áàäâãéèëêíìïîóòöôõúùüûñçÁÀÄÂÃÉÈËÊÍÌÏÎÓÒÖÔÕÚÙÜÛÑÇ';
    const without = 'aaaaaeeeeiiiiooooouuuuncAAAAAEEEEIIIIOOOOOUUUUNC';
    var result = input.trim();
    for (var i = 0; i < accents.length; i++) {
      result = result.replaceAll(accents[i], without[i]);
    }
    return result.toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  }
}
