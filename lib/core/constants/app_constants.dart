/// Constantes de negocio aprobadas en el Expediente Técnico MEDICASA v1.1.
class AppConstants {
  AppConstants._();

  /// Hitos aprobados de notificación (Sección 6.1 y Sección 20).
  /// Prevalece la regla aprobada de 120, 30, 7 y 0 días.
  static const List<int> notificationMilestonesDays = [120, 30, 7, 0];

  /// Umbral de días para clasificar un producto como "Por vencer" vs "Vigente".
  static const int expiringSoonThresholdDays = 120;

  /// Categorías principales (Sección 4.1).
  static const String categoryMedication = 'medication';
  static const String categoryFirstAid = 'first_aid';

  /// Presentaciones para Medicamentos (Sección 4.1).
  static const List<String> medicationPresentations = [
    'Tabletas',
    'Cápsulas',
    'Jarabe',
    'Gotas',
    'Crema',
    'Pomada',
    'Solución',
    'Inyectable',
    'Otros',
  ];

  /// Presentaciones para Botiquín y primeros auxilios (Sección 4.1).
  static const List<String> firstAidPresentations = [
    'Gasas',
    'Vendas',
    'Alcohol antiséptico',
    'Algodón',
    'Esparadrapo',
    'Guantes',
    'Antiséptico',
    'Apósitos',
    'Otros',
  ];

  /// Unidades de medida comunes (Sección 4.2).
  static const List<String> unitsOfMeasure = [
    'Tabletas',
    'Cápsulas',
    'ml',
    'Gotas',
    'Sobres',
    'Unidades',
    'Frasco',
    'Tubos',
    'Rollos',
    'Pares',
    'Paquetes',
  ];

  /// Ubicaciones sugeridas dentro del hogar.
  static const List<String> suggestedLocations = [
    'Botiquín principal',
    'Alacena alta cocina',
    'Habitación principal',
    'Maletín de emergencias',
    'Refrigerador (puerta superior)',
  ];

  /// Aviso legal y de responsabilidad sanitaria (Sección 16).
  static const String safetyDisclaimer =
      'MEDICASA es una herramienta de organización y control de inventario, '
      'no de diagnóstico ni prescripción. No recomienda tratamientos, dosis, '
      'suspensiones ni sustituciones. Los productos vencidos deben desecharse '
      'siguiendo las instrucciones del fabricante o autoridades sanitarias (Puntos Azules).';
}
