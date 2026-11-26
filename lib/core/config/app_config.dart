/// Configuración de entorno para MEDICASA v1.1.
/// Cumple con Sección 8 y 11: Flutter nunca contiene la clave `service_role`
/// ni credenciales privadas.
class AppConfig {
  AppConfig._();

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: 'https://sluwxbvziexbwqldodeb.supabase.co',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: 'sb_publishable_J6MLAibJiBR9YjojQ39opw_Z8daZFLh',
  );

  static const String supabaseJwksUrl = String.fromEnvironment(
    'SUPABASE_JWKS_URL',
    defaultValue:
        'https://sluwxbvziexbwqldodeb.supabase.co/auth/v1/.well-known/jwks.json',
  );

  static const String timeZone = 'America/Bogota';
  static const int bogotaUtcOffsetHours = -5;
  static const String appVersion = 'v1.1.0';

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty &&
      supabaseAnonKey.isNotEmpty &&
      !supabaseUrl.contains('tu-proyecto');
}
