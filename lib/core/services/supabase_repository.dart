import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/app_config.dart';

/// Repositorio oficial de conexión con Supabase PostgreSQL + Auth + RLS (v1.1).
/// Todas las escrituras críticas invocan las RPCs transaccionales del backend
/// y jamás exponen `service_role` en el cliente móvil.
class MedicasaSupabaseRepository {
  MedicasaSupabaseRepository._();
  static final MedicasaSupabaseRepository instance = MedicasaSupabaseRepository._();

  bool get isConfigured => AppConfig.isSupabaseConfigured;

  SupabaseClient get _client => Supabase.instance.client;

  // ===========================================================================
  // 1. AUTENTICACIÓN Y PERFIL
  // ===========================================================================
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String fullName,
  }) async {
    return await _client.auth.signUp(
      email: email.trim(),
      password: password,
      data: {'full_name': fullName.trim()},
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    return await _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> resetPassword(String email) async {
    await _client.auth.resetPasswordForEmail(email.trim());
  }

  Future<void> signOut() async {
    await _client.auth.signOut();
  }

  // ===========================================================================
  // 2. HOGAR COLABORATIVO (RPCs TRANSACCIONALES CON BLOQUEO FOR UPDATE)
  // ===========================================================================
  Future<String> createHouseholdWithAdmin(String name) async {
    final res = await _client.rpc(
      'create_household_with_admin',
      params: {'p_name': name.trim()},
    );
    return res.toString();
  }

  Future<Map<String, dynamic>> createHouseholdInvitation({
    required String householdId,
    required String invitedEmail,
  }) async {
    final res = await _client.rpc(
      'create_household_invitation',
      params: {
        'p_household_id': householdId,
        'p_invited_email': invitedEmail.trim(),
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<Map<String, dynamic>> acceptHouseholdInvitation(String code) async {
    final res = await _client.rpc(
      'accept_household_invitation',
      params: {'p_code': code.trim()},
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<void> transferHouseholdAdmin({
    required String householdId,
    required String newAdminUserId,
  }) async {
    await _client.rpc(
      'transfer_household_admin',
      params: {
        'p_household_id': householdId,
        'p_new_admin_user_id': newAdminUserId,
      },
    );
  }

  Future<void> removeHouseholdMember({
    required String householdId,
    required String targetUserId,
  }) async {
    await _client.rpc(
      'remove_household_member',
      params: {
        'p_household_id': householdId,
        'p_target_user_id': targetUserId,
      },
    );
  }

  Future<void> updateHouseholdSettings({
    required String householdId,
    required String name,
    required int maxMembers,
  }) async {
    await _client.rpc(
      'update_household_settings',
      params: {
        'p_household_id': householdId,
        'p_name': name.trim(),
        'p_max_members': maxMembers,
      },
    );
  }

  Future<void> deleteHouseholdConfirmed({
    required String householdId,
    required String confirmationText,
  }) async {
    await _client.rpc(
      'delete_household_confirmed',
      params: {
        'p_household_id': householdId,
        'p_confirmation_text': confirmationText.trim(),
      },
    );
  }

  // ===========================================================================
  // 3. CATÁLOGO COMPARTIDO E INVENTARIO CON ACUMULACIÓN AUTOMÁTICA DE LOTES
  // ===========================================================================
  Future<List<Map<String, dynamic>>> fetchCatalogItems([String? query]) async {
    var builder = _client.from('catalog_items').select().eq('is_active', true);
    if (query != null && query.trim().isNotEmpty) {
      builder = builder.ilike('product_name', '%${query.trim()}%');
    }
    final res = await builder.order('product_name', ascending: true);
    return List<Map<String, dynamic>>.from(res);
  }

  /// Registra un medicamento en el inventario del hogar o suma automáticamente
  /// la cantidad (`quantity = quantity + p_quantity`) si ya existe un lote activo
  /// con las mismas características y la misma fecha de vencimiento.
  Future<Map<String, dynamic>> registerOrAccumulateInventoryLot({
    required String householdId,
    required String catalogItemId,
    required DateTime expirationDate,
    required num quantity,
    required String unit,
    String? batchNumber,
    String? locationNote,
    String? notes,
  }) async {
    final dateStr =
        '${expirationDate.year.toString().padLeft(4, '0')}-${expirationDate.month.toString().padLeft(2, '0')}-${expirationDate.day.toString().padLeft(2, '0')}';
    final res = await _client.rpc(
      'register_or_accumulate_inventory_lot',
      params: {
        'p_household_id': householdId,
        'p_catalog_item_id': catalogItemId,
        'p_expiration_date': dateStr,
        'p_quantity': quantity,
        'p_unit': unit.trim(),
        'p_batch_number': batchNumber,
        'p_location_note': locationNote,
        'p_notes': notes,
      },
    );
    return Map<String, dynamic>.from(res as Map);
  }

  Future<List<Map<String, dynamic>>> fetchHouseholdInventory(String householdId) async {
    final res = await _client
        .from('v_household_inventory_status')
        .select()
        .eq('household_id', householdId)
        .order('expiration_date', ascending: true);
    return List<Map<String, dynamic>>.from(res);
  }

  Future<Map<String, dynamic>> fetchDashboardSummary(String householdId) async {
    final res = await _client.rpc(
      'get_household_dashboard_summary',
      params: {'p_household_id': householdId},
    );
    return Map<String, dynamic>.from(res as Map);
  }

  // ===========================================================================
  // 4. DISPOSITIVOS FCM Y BANDEJA DE NOTIFICACIONES
  // ===========================================================================
  Future<void> upsertDeviceToken({
    required String userId,
    required String fcmToken,
    required String platform,
    required bool pushPermissionGranted,
  }) async {
    await _client.from('device_tokens').upsert(
      {
        'user_id': userId,
        'fcm_token': fcmToken,
        'platform': platform,
        'push_permission_granted': pushPermissionGranted,
        'is_active': true,
        'last_seen_at': DateTime.now().toIso8601String(),
      },
      onConflict: 'fcm_token',
    );
  }

  Future<List<Map<String, dynamic>>> fetchNotificationLogs(String householdId) async {
    final res = await _client
        .from('notification_logs')
        .select()
        .eq('household_id', householdId)
        .order('scheduled_for_date', ascending: false);
    return List<Map<String, dynamic>>.from(res);
  }
}
