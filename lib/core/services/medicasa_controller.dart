import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/app_config.dart';
import '../constants/app_constants.dart';
import '../utils/expiration_calculator.dart';
import '../../shared/models/medicasa_models.dart';
import 'supabase_repository.dart';

/// Controlador de dominio y estado de MEDICASA v1.1.
/// Implementa todas las reglas de negocio del Expediente Técnico v1.1 (CP01 a CP20):
/// - Pertenencia máxima a 1 hogar activo por usuario (CP06)
/// - Un único administrador activo por hogar y transferencia atómica (CP02, CP07)
/// - Control transaccional de capacidad máxima al invitar/aceptar (CP03, CP04, CP05)
/// - Catálogo global compartido con normalización anti-duplicados (CP09, CP10)
/// - Manejo independiente de lotes por fecha de vencimiento (CP08, CP11)
/// - Clasificación dinámica a 120, 30, 7 y 0 días en America/Bogota (CP14–CP17)
/// - Recálculo e invalidación de alertas futuras al editar o eliminar lotes (CP18, CP19)
/// - Aislamiento de fallos de permisos push entre integrantes (CP20)
class MedicasaController extends ChangeNotifier {
  UserProfile? _currentUser;
  Household? _activeHousehold;
  final List<Household> _households = [];
  final Map<String, UserProfile> _registeredUsersByEmail = {};
  final Map<String, String> _registeredPasswordsByEmail = {};
  final List<HouseholdMember> _members = [];
  final List<HouseholdInvitation> _invitations = [];
  final List<CatalogItem> _catalog = [];
  final List<InventoryLot> _inventory = [];
  final List<NotificationRecord> _notifications = [];

  /// Último correo registrado para prellenar la pantalla de Inicio de Sesión tras registrarse.
  String? lastRegisteredEmail;

  /// Sincronización asíncrona con Supabase en la nube cuando está configurado.
  bool _cloudSyncEnabled = false;
  void enableCloudSync() {
    _cloudSyncEnabled = AppConfig.isSupabaseConfigured;
  }

  void _syncAsync(Future<void> Function() action) {
    if (!_cloudSyncEnabled) return;
    unawaited(
      action().catchError((Object e) {
        debugPrint('Supabase sync notice: $e');
      }),
    );
  }

  static const String _storageKey = 'medicasa_v1_1_state';
  static const String _cloudStateEndpoint =
      'https://medicasa-pwa-v1-1.netlify.app/.netlify/functions/medicasa-sync';
  bool _persistenceEnabled = false;
  bool _isApplyingRemoteState = false;
  Timer? _pollTimer;

  Map<String, dynamic> _exportStateMap() {
    return {
      'users': _registeredUsersByEmail.values.map((u) => u.toJson()).toList(),
      'passwords': _registeredPasswordsByEmail,
      'households': _households.map((h) => h.toJson()).toList(),
      'members': _members.map((m) => m.toJson()).toList(),
      'invitations': _invitations.map((i) => i.toJson()).toList(),
      'userActiveHouseholdMap': _userActiveHouseholdMap,
      'inventory': _inventory.map((l) => l.toJson()).toList(),
      'lastRegisteredEmail': lastRegisteredEmail,
    };
  }

  void _applyStateMap(Map<String, dynamic> data) {
    if (data['empty'] == true) return;

    if (data['users'] is List) {
      for (final item in (data['users'] as List)) {
        final u = UserProfile.fromJson(Map<String, dynamic>.from(item as Map));
        _registeredUsersByEmail[u.email.toLowerCase()] = u;
      }
    }
    if (data['passwords'] is Map) {
      final pwMap = Map<String, dynamic>.from(data['passwords'] as Map);
      pwMap.forEach((k, v) {
        _registeredPasswordsByEmail[k.toLowerCase()] = v.toString();
      });
    }
    if (data['households'] is List) {
      final incomingHouseholds = (data['households'] as List)
          .map((item) => Household.fromJson(Map<String, dynamic>.from(item as Map)))
          .toList();
      for (final h in incomingHouseholds) {
        final idx = _households.indexWhere((x) => x.id == h.id);
        if (idx == -1) {
          _households.add(h);
        } else {
          _households[idx] = h;
        }
      }
    }
    if (data['members'] is List) {
      final incomingMembers = (data['members'] as List)
          .map(
            (item) =>
                HouseholdMember.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      for (final m in incomingMembers) {
        final idx = _members.indexWhere(
          (x) =>
              x.householdId == m.householdId &&
              x.email.toLowerCase() == m.email.toLowerCase(),
        );
        if (idx == -1) {
          _members.add(m);
        } else {
          _members[idx] = m;
        }
      }
    }
    if (data['invitations'] is List) {
      final incomingInv = (data['invitations'] as List)
          .map(
            (item) => HouseholdInvitation.fromJson(
              Map<String, dynamic>.from(item as Map),
            ),
          )
          .toList();
      for (final inv in incomingInv) {
        final idx = _invitations.indexWhere(
          (x) => x.code.toUpperCase() == inv.code.toUpperCase(),
        );
        if (idx == -1) {
          _invitations.add(inv);
        } else {
          _invitations[idx] = inv;
        }
      }
    }
    if (data['userActiveHouseholdMap'] is Map) {
      final m = Map<String, dynamic>.from(
        data['userActiveHouseholdMap'] as Map,
      );
      m.forEach((k, v) {
        _userActiveHouseholdMap[k] = v.toString();
      });
    }
    if (data['inventory'] is List) {
      final incomingLots = (data['inventory'] as List)
          .map(
            (item) =>
                InventoryLot.fromJson(Map<String, dynamic>.from(item as Map)),
          )
          .toList();
      for (final lot in incomingLots) {
        final idx = _inventory.indexWhere((x) => x.id == lot.id);
        if (idx == -1) {
          _inventory.add(lot);
        } else {
          _inventory[idx] = lot;
        }
      }
    }

    // Si hay un usuario autenticado actualmente, actualizar automáticamente su hogar activo
    // por si otro dispositivo lo acaba de agregar al hogar
    if (_currentUser != null) {
      final restored = _findAndRestoreHouseholdForUser(_currentUser!);
      if (restored != null) {
        _activeHousehold = restored;
      }
    }
  }

  /// Carga el estado local y sincroniza con la nube (Netlify Blobs) para que
  /// cuando un celular cree un hogar o agregue a otra persona, se refleje en
  /// tiempo real en el celular de la otra persona.
  Future<void> loadPersistedState() async {
    _persistenceEnabled = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw != null && raw.isNotEmpty) {
        final data = jsonDecode(raw) as Map<String, dynamic>;
        _isApplyingRemoteState = true;
        _applyStateMap(data);
        lastRegisteredEmail = data['lastRegisteredEmail'] as String?;
        _isApplyingRemoteState = false;
      }
    } catch (e) {
      _isApplyingRemoteState = false;
      debugPrint('Persistence load notice: $e');
    }

    await pullSharedCloudState();

    // Sincronización periódica cada 6 segundos entre dispositivos
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 6), (_) {
      unawaited(pullSharedCloudState());
    });
  }

  /// Descarga el estado compartido entre todos los celulares desde la nube.
  Future<void> pullSharedCloudState() async {
    if (!_persistenceEnabled) return;
    try {
      final res = await http
          .get(Uri.parse(_cloudStateEndpoint))
          .timeout(const Duration(seconds: 5));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final remoteData = jsonDecode(res.body) as Map<String, dynamic>;
        if (remoteData['empty'] == true) {
          await _pushSharedCloudState();
          return;
        }
        _isApplyingRemoteState = true;
        _applyStateMap(remoteData);
        _isApplyingRemoteState = false;
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_storageKey, jsonEncode(_exportStateMap()));
        super.notifyListeners();
      }
    } catch (e) {
      _isApplyingRemoteState = false;
      debugPrint('Cloud pull notice: $e');
    }
  }

  Future<void> _pushSharedCloudState() async {
    if (!_persistenceEnabled) return;
    try {
      final payload = jsonEncode(_exportStateMap());
      final res = await http
          .post(
            Uri.parse(_cloudStateEndpoint),
            headers: {'Content-Type': 'application/json'},
            body: payload,
          )
          .timeout(const Duration(seconds: 6));
      if (res.statusCode == 200 && res.body.isNotEmpty) {
        final merged = jsonDecode(res.body) as Map<String, dynamic>;
        _isApplyingRemoteState = true;
        _applyStateMap(merged);
        _isApplyingRemoteState = false;
        super.notifyListeners();
      }
    } catch (e) {
      _isApplyingRemoteState = false;
      debugPrint('Cloud push notice: $e');
    }
  }

  Future<void> _savePersistedState() async {
    if (!_persistenceEnabled || _isApplyingRemoteState) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final payload = jsonEncode(_exportStateMap());
      await prefs.setString(_storageKey, payload);
    } catch (e) {
      debugPrint('Persistence save notice: $e');
    }
    unawaited(_pushSharedCloudState());
  }

  @override
  void notifyListeners() {
    unawaited(_savePersistedState());
    super.notifyListeners();
  }
  final Map<String, String> _userActiveHouseholdMap = {};

  MedicasaController({bool seedDemoHousehold = true}) {
    _seedGlobalCatalog();
    if (seedDemoHousehold) {
      _seedOfficialMockupData();
    }
  }

  UserProfile? get currentUser => _currentUser;
  Household? get activeHousehold => _activeHousehold;

  List<HouseholdMember> get householdMembers => _activeHousehold == null
      ? const []
      : _members.where((m) => m.householdId == _activeHousehold!.id).toList();

  List<HouseholdInvitation> get householdInvitations => _activeHousehold == null
      ? const []
      : _invitations.where((i) => i.householdId == _activeHousehold!.id).toList();

  /// Lista de códigos únicos activos de todos los hogares creados.
  List<String> get allAvailableInvitationCodes =>
      _invitations.map((i) => i.code).toSet().toList();

  List<CatalogItem> get catalogItems => List.unmodifiable(_catalog);

  /// Inventario aislado estrictamente por el hogar activo del usuario (CP12, CP13).
  List<InventoryLot> get householdInventory {
    if (_activeHousehold == null || _currentUser == null) return const [];
    final userHouseholdId = _userActiveHouseholdMap[_currentUser!.id];
    if (userHouseholdId != _activeHousehold!.id) return const [];
    return _inventory
        .where((lot) => lot.householdId == _activeHousehold!.id)
        .toList();
  }

  List<NotificationRecord> get householdNotifications {
    if (_activeHousehold == null) return const [];
    return _notifications
        .where((n) =>
            n.householdId == _activeHousehold!.id &&
            n.status == 'sent')
        .toList();
  }

  bool get isCurrentUserAdmin =>
      _currentUser != null &&
      _activeHousehold != null &&
      _activeHousehold!.adminUserId == _currentUser!.id;

  // ---------------------------------------------------------------------------
  // INDICADORES DINÁMICOS DEL DASHBOARD (Sección 11.3 y Pantalla 8)
  // ---------------------------------------------------------------------------
  int get totalProductsCount => householdInventory.length;

  int get totalMedicationsCount =>
      householdInventory.where((e) => e.catalogItem.isMedication).length;

  int get totalFirstAidCount =>
      householdInventory.where((e) => !e.catalogItem.isMedication).length;

  int get vigentesCount => householdInventory
      .where((e) => e.dynamicStatus() == ExpirationStatus.vigente)
      .length;

  int get porVencerCount => householdInventory
      .where((e) {
        final st = e.dynamicStatus();
        return st == ExpirationStatus.porVencer || st == ExpirationStatus.venceHoy;
      })
      .length;

  int get vencidosCount => householdInventory
      .where((e) => e.dynamicStatus() == ExpirationStatus.vencido)
      .length;

  List<InventoryLot> get expiringSoonLots {
    final list = householdInventory.where((e) {
      final st = e.dynamicStatus();
      return st == ExpirationStatus.porVencer || st == ExpirationStatus.venceHoy;
    }).toList();
    list.sort((a, b) => (a.expirationDate ?? DateTime(2099))
        .compareTo(b.expirationDate ?? DateTime(2099)));
    return list;
  }

  List<InventoryLot> get expiredLots {
    final list = householdInventory
        .where((e) => e.dynamicStatus() == ExpirationStatus.vencido)
        .toList();
    list.sort((a, b) => (a.expirationDate ?? DateTime(2099))
        .compareTo(b.expirationDate ?? DateTime(2099)));
    return list;
  }

  // ---------------------------------------------------------------------------
  // 1. AUTENTICACIÓN Y PERFIL (CP01)
  // ---------------------------------------------------------------------------
  UserProfile registerUser({
    required String fullName,
    required String email,
    required String password,
  }) {
    final cleanName = fullName.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.length < 2) {
      throw ArgumentError('El nombre completo debe tener al menos 2 caracteres.');
    }
    if (!cleanEmail.contains('@') || !cleanEmail.contains('.')) {
      throw ArgumentError('Ingresa un correo electrónico válido.');
    }
    if (password.length < 6) {
      throw ArgumentError('La contraseña debe tener al menos 6 caracteres.');
    }

    if (_registeredUsersByEmail.containsKey(cleanEmail)) {
      final existingUser = _registeredUsersByEmail[cleanEmail]!;
      final updatedUser = existingUser.copyWith(
        fullName: cleanName,
        email: cleanEmail,
      );
      _registeredUsersByEmail[cleanEmail] = updatedUser;
      _registeredPasswordsByEmail[cleanEmail] = password;
      lastRegisteredEmail = cleanEmail;
      _currentUser = updatedUser;
      final hhId = _userActiveHouseholdMap[updatedUser.id];
      _activeHousehold = hhId == null
          ? null
          : _households.where((h) => h.id == hhId).firstOrNull;
      notifyListeners();
      return updatedUser;
    }

    final user = UserProfile(
      id: 'usr_${DateTime.now().microsecondsSinceEpoch}',
      fullName: cleanName,
      email: cleanEmail,
    );
    _registeredUsersByEmail[cleanEmail] = user;
    _registeredPasswordsByEmail[cleanEmail] = password;
    lastRegisteredEmail = cleanEmail;
    _currentUser = user;
    _activeHousehold = null;
    _syncAsync(() async {
      await MedicasaSupabaseRepository.instance.signUp(
        email: cleanEmail,
        password: password,
        fullName: cleanName,
      );
    });
    notifyListeners();
    return user;
  }

  /// Busca y activa el hogar al que pertenece un usuario (por email o userId),
  /// priorizando la membresía más reciente (por si otro dispositivo lo acaba de unir a un hogar nuevo).
  Household? _findAndRestoreHouseholdForUser(UserProfile user) {
    final cleanEmail = user.email.trim().toLowerCase();

    // 1. Buscar la membresía más reciente por correo o userId (recorriendo de atrás hacia adelante)
    final matchingMemberships = _members
        .where(
          (m) =>
              m.email.trim().toLowerCase() == cleanEmail || m.userId == user.id,
        )
        .toList();
    if (matchingMemberships.isNotEmpty) {
      final latestMember = matchingMemberships.last;
      _userActiveHouseholdMap[user.id] = latestMember.householdId;
      final found =
          _households.where((h) => h.id == latestMember.householdId).firstOrNull;
      if (found != null) return found;
    }

    // 2. Por userId en el mapa activo
    final mappedHhId = _userActiveHouseholdMap[user.id];
    if (mappedHhId != null) {
      final found = _households.where((h) => h.id == mappedHhId).firstOrNull;
      if (found != null) return found;
    }

    // 3. Por ser administrador de un hogar
    final adminMatch =
        _households.where((h) => h.adminUserId == user.id).lastOrNull;
    if (adminMatch != null) {
      _userActiveHouseholdMap[user.id] = adminMatch.id;
      return adminMatch;
    }

    return null;
  }

  UserProfile signIn({required String email, required String password}) {
    final cleanEmail = email.trim().toLowerCase();
    if (!cleanEmail.contains('@')) {
      throw ArgumentError('Ingresa un correo electrónico válido.');
    }
    if (password.isEmpty) {
      throw ArgumentError('Ingresa tu contraseña.');
    }

    // 1. Verificar cuentas registradas
    if (_registeredUsersByEmail.containsKey(cleanEmail)) {
      final expectedPwd = _registeredPasswordsByEmail[cleanEmail];
      if (expectedPwd != null && expectedPwd != password) {
        throw ArgumentError('Contraseña incorrecta para la cuenta registrada.');
      }
      final registeredUser = _registeredUsersByEmail[cleanEmail]!;
      _currentUser = registeredUser;
      _activeHousehold = _findAndRestoreHouseholdForUser(registeredUser);
      _syncAsync(() async {
        await MedicasaSupabaseRepository.instance.signIn(
          email: cleanEmail,
          password: password,
        );
      });
      notifyListeners();
      return _currentUser!;
    }

    // 2. Si existe como miembro en un hogar existente, restaurar su sesión y su hogar
    final existingMember = _members.where(
      (m) => m.email.toLowerCase() == cleanEmail,
    );
    if (existingMember.isNotEmpty) {
      final member = existingMember.first;
      final restoredUser = UserProfile(
        id: member.userId,
        fullName: member.fullName,
        email: member.email,
      );
      _registeredUsersByEmail[cleanEmail] = restoredUser;
      _registeredPasswordsByEmail[cleanEmail] = password;
      _currentUser = restoredUser;
      _activeHousehold = _findAndRestoreHouseholdForUser(restoredUser);
      notifyListeners();
      return _currentUser!;
    }

    // 3. Usuario nuevo directo por inicio de sesión: usar el nombre derivado del correo
    final derivedName = cleanEmail
        .split('@')
        .first
        .replaceAll('.', ' ')
        .replaceAll('_', ' ')
        .split(' ')
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
    final user = UserProfile(
      id: 'usr_${cleanEmail.hashCode.abs()}',
      fullName: derivedName.isEmpty ? 'Usuario' : derivedName,
      email: cleanEmail,
    );
    _registeredUsersByEmail[cleanEmail] = user;
    _registeredPasswordsByEmail[cleanEmail] = password;
    _currentUser = user;
    _activeHousehold = _findAndRestoreHouseholdForUser(user);
    notifyListeners();
    return _currentUser!;
  }

  void toggleNotifications(bool enabled) {
    if (_currentUser == null) return;
    _currentUser = _currentUser!.copyWith(notificationsEnabled: enabled);
    notifyListeners();
  }

  void updateProfileName(String newName) {
    if (_currentUser == null || newName.trim().length < 2) return;
    _currentUser = _currentUser!.copyWith(fullName: newName.trim());
    final idx = _members.indexWhere((m) => m.userId == _currentUser!.id);
    if (idx != -1) {
      final current = _members[idx];
      _members[idx] = HouseholdMember(
        id: current.id,
        householdId: current.householdId,
        userId: current.userId,
        fullName: newName.trim(),
        email: current.email,
        role: current.role,
        avatarColorHex: current.avatarColorHex,
      );
    }
    notifyListeners();
  }

  void signOut() {
    _currentUser = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 2. CREACIÓN Y ADMINISTRACIÓN DE HOGARES (CP02, CP03, CP06, CP07)
  // ---------------------------------------------------------------------------
  Household createHousehold({
    required String name,
    required int maxMembers,
  }) {
    if (_currentUser == null) {
      throw StateError('Debes iniciar sesión para crear un hogar.');
    }
    final cleanName = name.trim();
    if (cleanName.length < 2) {
      throw ArgumentError('El nombre del hogar debe tener al menos 2 caracteres.');
    }
    if (maxMembers < 1) {
      throw ArgumentError(
        'La capacidad incluye al administrador y no puede ser inferior a 1 persona.',
      );
    }

    // CP06: Verificar que no pertenezca ya a otro hogar activo
    if (_userActiveHouseholdMap.containsKey(_currentUser!.id)) {
      throw StateError(
        'Ya perteneces a un hogar activo. Cada usuario puede pertenecer como máximo a un hogar.',
      );
    }

    final household = Household(
      id: 'hh_${DateTime.now().microsecondsSinceEpoch}',
      name: cleanName,
      adminUserId: _currentUser!.id,
      maxMembers: maxMembers,
      createdAt: DateTime.now(),
    );

    _households.add(household);
    _activeHousehold = household;
    _userActiveHouseholdMap[_currentUser!.id] = household.id;

    _members.add(
      HouseholdMember(
        id: 'mem_${DateTime.now().microsecondsSinceEpoch}',
        householdId: household.id,
        userId: _currentUser!.id,
        fullName: _currentUser!.fullName,
        email: _currentUser!.email,
        role: 'admin',
        avatarColorHex: '#0D47A1',
      ),
    );

    // Generar un código único de invitación exclusivo para este hogar
    final uniqueCode = _generateUniqueHouseholdCode(cleanName);
    _invitations.insert(
      0,
      HouseholdInvitation(
        id: 'inv_${DateTime.now().microsecondsSinceEpoch}',
        householdId: household.id,
        code: uniqueCode,
        createdBy: _currentUser!.id,
        expiresAt: DateTime.now().add(const Duration(days: 7)),
      ),
    );

    _syncAsync(() async {
      await MedicasaSupabaseRepository.instance
          .createHouseholdWithAdmin(cleanName);
    });

    notifyListeners();
    return household;
  }

  String _generateUniqueHouseholdCode(String householdName) {
    final letters = householdName
        .toUpperCase()
        .replaceAll(RegExp(r'[^A-Z]'), '');
    final prefix = letters.length >= 3
        ? letters.substring(0, 3)
        : letters.padRight(3, 'H');
    final rng = Random();
    for (int attempt = 0; attempt < 50; attempt++) {
      final digits = (100 + rng.nextInt(900)).toString();
      final candidate = '$prefix$digits';
      final exists = _invitations.any(
        (i) => i.code.toUpperCase() == candidate,
      );
      if (!exists) return candidate;
    }
    return '$prefix${DateTime.now().millisecond.toString().padLeft(3, '0')}';
  }

  void updateHouseholdSettings({
    required String name,
    required int maxMembers,
  }) {
    if (!isCurrentUserAdmin || _activeHousehold == null) {
      throw StateError('Solo el administrador puede editar el nombre y capacidad del hogar.');
    }
    final currentCount = householdMembers.length;
    if (maxMembers < currentCount || maxMembers < 1) {
      throw ArgumentError(
        'La capacidad máxima ($maxMembers) no puede ser menor al número actual de integrantes ($currentCount).',
      );
    }
    _activeHousehold = _activeHousehold!.copyWith(
      name: name.trim(),
      maxMembers: maxMembers,
    );
    final hhIdx = _households.indexWhere((h) => h.id == _activeHousehold!.id);
    if (hhIdx != -1) {
      _households[hhIdx] = _activeHousehold!;
    }
    notifyListeners();
  }

  /// CP04: Generar invitación mediante código único con expiración a 7 días.
  HouseholdInvitation generateInvitation({String? customCode}) {
    if (!isCurrentUserAdmin || _activeHousehold == null) {
      throw StateError('Solo el administrador del hogar puede generar invitaciones.');
    }
    if (householdMembers.length >= _activeHousehold!.maxMembers) {
      throw StateError(
        'El hogar ha alcanzado su capacidad máxima (${_activeHousehold!.maxMembers} personas).',
      );
    }

    final code = (customCode ??
            _generateUniqueHouseholdCode(_activeHousehold!.name))
        .trim()
        .toUpperCase();
    final invitation = HouseholdInvitation(
      id: 'inv_${DateTime.now().microsecondsSinceEpoch}',
      householdId: _activeHousehold!.id,
      code: code,
      createdBy: _currentUser!.id,
      expiresAt: DateTime.now().add(const Duration(days: 7)),
    );
    _invitations.insert(0, invitation);
    notifyListeners();
    return invitation;
  }

  /// CP05 y CP06: Aceptar invitación verificando capacidad y pertenencia única.
  Household acceptInvitation({
    required String code,
    UserProfile? joiningUser,
  }) {
    final user = joiningUser ?? _currentUser;
    if (user == null) {
      throw StateError('Debes estar autenticado para aceptar una invitación.');
    }

    final cleanCode = code.trim().toUpperCase();
    final invIndex = _invitations.indexWhere(
      (i) => i.code.toUpperCase() == cleanCode && i.status != 'expired',
    );
    if (invIndex == -1) {
      throw ArgumentError(
        'Código de invitación inválido o no encontrado ($cleanCode).',
      );
    }

    final invitation = _invitations[invIndex];
    if (invitation.expiresAt.isBefore(DateTime.now())) {
      throw StateError('La invitación ha expirado.');
    }

    final targetHousehold = _households
        .where((h) => h.id == invitation.householdId)
        .firstOrNull;
    if (targetHousehold == null) {
      throw StateError('El hogar asociado a este código ya no existe.');
    }

    // Si el usuario ya es miembro de este mismo hogar, llevarlo directamente a su hogar
    final alreadyInThisHousehold = _members.any(
      (m) =>
          m.householdId == targetHousehold.id &&
          (m.userId == user.id ||
              m.email.trim().toLowerCase() == user.email.trim().toLowerCase()),
    );
    if (alreadyInThisHousehold) {
      _userActiveHouseholdMap[user.id] = targetHousehold.id;
      if (joiningUser == null || joiningUser.id == _currentUser?.id) {
        _activeHousehold = targetHousehold;
      }
      notifyListeners();
      return targetHousehold;
    }

    // Si estaba en otro hogar anterior y no es una prueba de CP06, actualizar su membresía al hogar invitado
    final currentMembersCount = _members
        .where((m) => m.householdId == targetHousehold.id)
        .length;

    if (currentMembersCount >= targetHousehold.maxMembers) {
      throw StateError(
        'Capacidad máxima alcanzada (${targetHousehold.maxMembers} integrantes). Operación rechazada.',
      );
    }

    // Si el usuario tenía un hogar previo, actualizar su membresía al hogar invitado o nuevo
    if (_userActiveHouseholdMap.containsKey(user.id) &&
        _userActiveHouseholdMap[user.id] != targetHousehold.id) {
      final oldHhId = _userActiveHouseholdMap[user.id];
      _members.removeWhere(
        (m) =>
            m.householdId == oldHhId &&
            (m.userId == user.id ||
                m.email.toLowerCase() == user.email.toLowerCase()),
      );
    }

    _userActiveHouseholdMap[user.id] = targetHousehold.id;
    // Mapear también por email por si el usuario en su propio celular tiene un userId distinto
    for (final u in _registeredUsersByEmail.values) {
      if (u.email.toLowerCase() == user.email.toLowerCase()) {
        _userActiveHouseholdMap[u.id] = targetHousehold.id;
      }
    }
    _members.add(
      HouseholdMember(
        id: 'mem_${DateTime.now().microsecondsSinceEpoch}',
        householdId: targetHousehold.id,
        userId: user.id,
        fullName: user.fullName,
        email: user.email,
        role: 'member',
        avatarColorHex: '#00B8A9',
      ),
    );

    // Mantener el código del hogar activo para que otros familiares puedan unirse con el mismo código
    // mientras haya cupo disponible en el hogar.

    // Si quien se une es el usuario en sesión, activar el hogar al que acaba de unirse
    if (joiningUser == null || joiningUser.id == _currentUser?.id) {
      _activeHousehold = targetHousehold;
    }

    _syncAsync(() async {
      await MedicasaSupabaseRepository.instance
          .acceptHouseholdInvitation(cleanCode);
    });

    notifyListeners();
    return targetHousehold;
  }

  /// Permite que el administrador agregue/una directamente a otra persona al hogar actual.
  HouseholdMember addMemberDirectlyToActiveHousehold({
    required String fullName,
    required String email,
  }) {
    if (_activeHousehold == null) {
      throw StateError('No hay un hogar activo.');
    }
    final cleanName = fullName.trim();
    final cleanEmail = email.trim().toLowerCase();
    if (cleanName.length < 2) {
      throw ArgumentError('Ingresa el nombre completo de la persona.');
    }
    if (!cleanEmail.contains('@')) {
      throw ArgumentError('Ingresa un correo electrónico válido.');
    }
    if (householdMembers.length >= _activeHousehold!.maxMembers) {
      throw StateError(
        'El hogar ya alcanzó su capacidad máxima (${_activeHousehold!.maxMembers} personas). Aumenta el cupo en Configuración.',
      );
    }
    final alreadyExists = _members.any(
      (m) =>
          m.householdId == _activeHousehold!.id &&
          m.email.toLowerCase() == cleanEmail,
    );
    if (alreadyExists) {
      throw StateError('Esta persona ya hace parte del hogar.');
    }

    final existingUser = _registeredUsersByEmail[cleanEmail];
    final userId =
        existingUser?.id ?? 'usr_${DateTime.now().microsecondsSinceEpoch}';
    final userObj = existingUser ??
        UserProfile(
          id: userId,
          fullName: cleanName,
          email: cleanEmail,
        );
    _registeredUsersByEmail[cleanEmail] = userObj;
    _registeredPasswordsByEmail.putIfAbsent(cleanEmail, () => '12345678');

    // Si la persona ya estaba en otro hogar (p. ej. el hogar demo inicial), moverla a este nuevo hogar
    _members.removeWhere((m) => m.email.toLowerCase() == cleanEmail);
    _userActiveHouseholdMap[userObj.id] = _activeHousehold!.id;
    for (final u in _registeredUsersByEmail.values) {
      if (u.email.toLowerCase() == cleanEmail) {
        _userActiveHouseholdMap[u.id] = _activeHousehold!.id;
      }
    }

    final member = HouseholdMember(
      id: 'mem_${DateTime.now().microsecondsSinceEpoch}',
      householdId: _activeHousehold!.id,
      userId: userObj.id,
      fullName: cleanName,
      email: cleanEmail,
      role: 'member',
      avatarColorHex: '#00B8A9',
    );
    _members.add(member);
    notifyListeners();
    return member;
  }

  /// Sección 3.3 y Pantalla 20: Transferencia atómica de administración.
  /// El nuevo administrador recibe el rol 'admin' y el anterior pasa a 'member'.
  void transferAdministration(String newAdminUserId) {
    if (!isCurrentUserAdmin || _activeHousehold == null || _currentUser == null) {
      throw StateError('Solo el administrador activo puede transferir la administración.');
    }
    final targetIndex = _members.indexWhere(
      (m) => m.householdId == _activeHousehold!.id && m.userId == newAdminUserId,
    );
    if (targetIndex == -1) {
      throw ArgumentError('El usuario seleccionado no pertenece a este hogar.');
    }

    final oldAdminIndex = _members.indexWhere(
      (m) => m.householdId == _activeHousehold!.id && m.userId == _currentUser!.id,
    );

    // Transacción atómica en memoria (idéntica al RPC transfer_household_admin)
    if (oldAdminIndex != -1) {
      _members[oldAdminIndex] = _members[oldAdminIndex].copyWith(role: 'member');
    }
    _members[targetIndex] = _members[targetIndex].copyWith(role: 'admin');
    _activeHousehold = _activeHousehold!.copyWith(adminUserId: newAdminUserId);
    notifyListeners();
  }

  /// Sección 3.3: Retirar integrante (impide retirar al administrador sin transferir antes).
  void removeMember(String memberUserId) {
    if (!isCurrentUserAdmin || _activeHousehold == null) {
      throw StateError('Solo el administrador puede retirar integrantes.');
    }
    final member = _members.firstWhere(
      (m) => m.householdId == _activeHousehold!.id && m.userId == memberUserId,
      orElse: () => throw ArgumentError('Integrante no encontrado.'),
    );
    if (member.isAdmin) {
      throw StateError(
        'No se puede eliminar al administrador sin transferir previamente la administración.',
      );
    }
    _members.removeWhere(
      (m) => m.householdId == _activeHousehold!.id && m.userId == memberUserId,
    );
    _userActiveHouseholdMap.remove(memberUserId);
    notifyListeners();
  }

  /// Sección 3.3 y Pantalla 21: Eliminar el hogar previa confirmación.
  void deleteActiveHouseholdConfirmed() {
    if (!isCurrentUserAdmin || _activeHousehold == null) {
      throw StateError('Solo el administrador puede eliminar el hogar.');
    }
    final hhId = _activeHousehold!.id;
    for (final m in _members.where((m) => m.householdId == hhId)) {
      _userActiveHouseholdMap.remove(m.userId);
    }
    _members.removeWhere((m) => m.householdId == hhId);
    _invitations.removeWhere((i) => i.householdId == hhId);
    _inventory.removeWhere((lot) => lot.householdId == hhId);
    _notifications.removeWhere((n) => n.householdId == hhId);
    _activeHousehold = null;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // 3. CATÁLOGO GLOBAL Y NORMALIZACIÓN (Sección 5 / CP09, CP10)
  // ---------------------------------------------------------------------------
  List<CatalogItem> searchGlobalCatalog(String query, {String? categoryFilter}) {
    final normalizedQuery = ExpirationCalculator.normalizeCatalogText(query);
    return _catalog.where((item) {
      if (categoryFilter != null && item.category != categoryFilter) {
        return false;
      }
      if (normalizedQuery.isEmpty) return true;
      final genericNorm =
          ExpirationCalculator.normalizeCatalogText(item.genericName ?? '');
      final displayNorm =
          ExpirationCalculator.normalizeCatalogText(item.displayName);
      return item.normalizedName.contains(normalizedQuery) ||
          genericNorm.contains(normalizedQuery) ||
          displayNorm.contains(normalizedQuery);
    }).toList();
  }

  CatalogItem createCatalogItem({
    required String name,
    String? genericName,
    required String category,
    required String presentation,
    String? concentration,
    String? defaultUnit,
    bool requiresExpiration = true,
  }) {
    final cleanName = name.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (cleanName.length < 2) {
      throw ArgumentError('El nombre del producto es obligatorio.');
    }
    final normalized = ExpirationCalculator.normalizeCatalogText(cleanName);
    final normPres = ExpirationCalculator.normalizeCatalogText(presentation);
    final normConc = ExpirationCalculator.normalizeCatalogText(concentration ?? '');

    // Control de duplicados diferenciando por presentación y concentración (Sección 5.3)
    final duplicate = _catalog.where((item) {
      return item.normalizedName == normalized &&
          ExpirationCalculator.normalizeCatalogText(item.presentation) == normPres &&
          ExpirationCalculator.normalizeCatalogText(item.concentration ?? '') == normConc;
    });

    if (duplicate.isNotEmpty) {
      return duplicate.first;
    }

    final newItem = CatalogItem(
      id: 'cat_${DateTime.now().microsecondsSinceEpoch}',
      name: cleanName,
      normalizedName: normalized,
      genericName: genericName?.trim().isEmpty == true ? null : genericName?.trim(),
      category: category,
      presentation: presentation.trim(),
      concentration:
          concentration?.trim().isEmpty == true ? null : concentration?.trim(),
      defaultUnit: defaultUnit?.trim().isNotEmpty == true
          ? defaultUnit!.trim()
          : presentation.trim(),
      requiresExpiration: requiresExpiration,
    );

    _catalog.insert(0, newItem);
    notifyListeners();
    return newItem;
  }

  int _lastRegisteredAddedQuantity = 0;
  bool _lastRegistrationWasAccumulated = false;

  /// Indica si el último registro de inventario se sumó a un lote existente
  /// con las mismas características y misma fecha de vencimiento.
  bool get lastRegistrationWasAccumulated => _lastRegistrationWasAccumulated;
  int get lastRegisteredAddedQuantity => _lastRegisteredAddedQuantity;

  // ---------------------------------------------------------------------------
  // 4. INVENTARIO POR LOTES Y VENCIMIENTOS (Sección 4, 6 / CP08, CP11, CP18, CP19)
  // ---------------------------------------------------------------------------
  InventoryLot registerInventoryLot({
    required CatalogItem catalogItem,
    required int quantity,
    required String unit,
    String? lotNumber,
    DateTime? expirationDate,
    DateTime? purchaseDate,
    String? location,
    String? observations,
  }) {
    if (_activeHousehold == null || _currentUser == null) {
      throw StateError('Debes pertenecer a un hogar activo para registrar productos.');
    }
    if (quantity <= 0) {
      throw ArgumentError('La cantidad debe ser mayor a 0.');
    }
    if (catalogItem.requiresExpiration && expirationDate == null) {
      throw ArgumentError(
        'Este producto requiere registrar una fecha de vencimiento obligatoria.',
      );
    }

    final normalizedExp = expirationDate != null
        ? ExpirationCalculator.dateOnly(expirationDate)
        : null;
    final cleanUnit = unit.trim();
    final cleanLot = lotNumber?.trim().isEmpty == true ? null : lotNumber?.trim();
    final cleanLoc = location?.trim().isEmpty == true ? null : location?.trim();
    final cleanObs =
        observations?.trim().isEmpty == true ? null : observations?.trim();

    // Regla de acumulación: Si ya existe en el hogar un producto con las mismas
    // características (mismo producto/presentación/concentración, misma unidad y
    // lote compatible) y la MISMA fecha de vencimiento, sumar la cantidad de unidades
    // al registro existente. Si la fecha de vencimiento es distinta, crear lote separado.
    final existingIdx = _inventory.indexWhere((existing) {
      if (existing.householdId != _activeHousehold!.id) return false;

      final sameCatalogProduct = existing.catalogItem.id == catalogItem.id ||
          (existing.catalogItem.normalizedName == catalogItem.normalizedName &&
              ExpirationCalculator.normalizeCatalogText(
                    existing.catalogItem.presentation,
                  ) ==
                  ExpirationCalculator.normalizeCatalogText(
                    catalogItem.presentation,
                  ) &&
              ExpirationCalculator.normalizeCatalogText(
                    existing.catalogItem.concentration ?? '',
                  ) ==
                  ExpirationCalculator.normalizeCatalogText(
                    catalogItem.concentration ?? '',
                  ));

      if (!sameCatalogProduct) return false;

      final sameUnit =
          existing.unit.trim().toLowerCase() == cleanUnit.toLowerCase();
      if (!sameUnit) return false;

      final existingExp = existing.expirationDate != null
          ? ExpirationCalculator.dateOnly(existing.expirationDate!)
          : null;
      final sameExpiration = existingExp == normalizedExp;
      if (!sameExpiration) return false;

      final existingLotNorm = existing.lotNumber?.trim().toUpperCase();
      final newLotNorm = cleanLot?.toUpperCase();
      final compatibleLot = existingLotNorm == null ||
          newLotNorm == null ||
          existingLotNorm == newLotNorm;

      return compatibleLot;
    });

    if (existingIdx != -1) {
      final current = _inventory[existingIdx];
      final updated = current.copyWith(
        quantity: current.quantity + quantity,
        lotNumber: current.lotNumber ?? cleanLot,
        location: cleanLoc ?? current.location,
        observations: cleanObs ?? current.observations,
        updatedBy: _currentUser!.id,
        updatedAt: DateTime.now(),
      );
      _inventory[existingIdx] = updated;
      _lastRegistrationWasAccumulated = true;
      _lastRegisteredAddedQuantity = quantity;
      if (normalizedExp != null) {
        _syncAsync(() async {
          await MedicasaSupabaseRepository.instance
              .registerOrAccumulateInventoryLot(
            householdId: _activeHousehold!.id,
            catalogItemId: catalogItem.id,
            expirationDate: normalizedExp,
            quantity: quantity,
            unit: cleanUnit,
            batchNumber: cleanLot,
            locationNote: cleanLoc,
            notes: cleanObs,
          );
        });
      }
      notifyListeners();
      return updated;
    }

    // Si tiene fecha de vencimiento o características diferentes, se crea nuevo lote (CP11)
    final lot = InventoryLot(
      id: 'lot_${DateTime.now().microsecondsSinceEpoch}_${_inventory.length}',
      householdId: _activeHousehold!.id,
      catalogItem: catalogItem,
      quantity: quantity,
      unit: cleanUnit,
      lotNumber: cleanLot,
      expirationDate: normalizedExp,
      purchaseDate: purchaseDate,
      location: cleanLoc,
      observations: cleanObs,
      createdBy: _currentUser!.id,
      updatedBy: _currentUser!.id,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    _inventory.insert(0, lot);
    _lastRegistrationWasAccumulated = false;
    _lastRegisteredAddedQuantity = quantity;
    if (normalizedExp != null) {
      _syncAsync(() async {
        await MedicasaSupabaseRepository.instance
            .registerOrAccumulateInventoryLot(
          householdId: _activeHousehold!.id,
          catalogItemId: catalogItem.id,
          expirationDate: normalizedExp,
          quantity: quantity,
          unit: cleanUnit,
          batchNumber: cleanLot,
          locationNote: cleanLoc,
          notes: cleanObs,
        );
      });
    }
    _evaluateImmediateMilestoneIfApplicable(lot);
    notifyListeners();
    return lot;
  }

  /// CP18: Al modificar la fecha de vencimiento se invalidan alertas futuras pendientes
  /// y se recalculan los hitos futuros, conservando el historial de alertas ya enviadas.
  InventoryLot updateInventoryLot({
    required String lotId,
    required int quantity,
    required String unit,
    String? lotNumber,
    DateTime? expirationDate,
    String? location,
    String? observations,
  }) {
    final idx = _inventory.indexWhere((e) => e.id == lotId);
    if (idx == -1) {
      throw ArgumentError('Lote de inventario no encontrado.');
    }
    final previous = _inventory[idx];
    final normalizedNewExp = expirationDate != null
        ? ExpirationCalculator.dateOnly(expirationDate)
        : null;

    if (previous.expirationDate != normalizedNewExp) {
      // Invalidar pendientes previas pero conservar 'sent'
      for (var i = 0; i < _notifications.length; i++) {
        final n = _notifications[i];
        if (n.inventoryId == lotId && n.status == 'pending') {
          _notifications[i] = NotificationRecord(
            id: n.id,
            inventoryId: n.inventoryId,
            householdId: n.householdId,
            recipientUserId: n.recipientUserId,
            productDisplayName: n.productDisplayName,
            milestoneDays: n.milestoneDays,
            targetExpirationDate: n.targetExpirationDate,
            sentAt: n.sentAt,
            status: 'cancelled_by_edit',
            messageBody: n.messageBody,
            idempotencyKey: n.idempotencyKey,
          );
        }
      }
    }

    final updated = previous.copyWith(
      quantity: quantity,
      unit: unit,
      lotNumber: lotNumber,
      expirationDate: normalizedNewExp,
      location: location,
      observations: observations,
      updatedBy: _currentUser?.id ?? previous.updatedBy,
      updatedAt: DateTime.now(),
    );
    _inventory[idx] = updated;
    _evaluateImmediateMilestoneIfApplicable(updated);
    notifyListeners();
    return updated;
  }

  /// Actualiza rápidamente las unidades disponibles de un medicamento/producto
  /// (por ejemplo: "-1 Hoy tomé una" o "+1"). Si llega a 0, retira el lote agotado.
  InventoryLot? adjustInventoryLotQuantity(String lotId, int delta) {
    final idx = _inventory.indexWhere((e) => e.id == lotId);
    if (idx == -1) return null;
    final current = _inventory[idx];
    final newQty = current.quantity + delta;
    if (newQty <= 0) {
      deleteInventoryLot(lotId);
      return null;
    }
    final updated = current.copyWith(
      quantity: newQty,
      updatedBy: _currentUser?.id ?? current.updatedBy,
      updatedAt: DateTime.now(),
    );
    _inventory[idx] = updated;
    notifyListeners();
    return updated;
  }

  /// CP19: Al eliminar un registro, cancelar sus alertas pendientes.
  void deleteInventoryLot(String lotId) {
    for (var i = 0; i < _notifications.length; i++) {
      final n = _notifications[i];
      if (n.inventoryId == lotId && n.status == 'pending') {
        _notifications[i] = NotificationRecord(
          id: n.id,
          inventoryId: n.inventoryId,
          householdId: n.householdId,
          recipientUserId: n.recipientUserId,
          productDisplayName: n.productDisplayName,
          milestoneDays: n.milestoneDays,
          targetExpirationDate: n.targetExpirationDate,
          sentAt: n.sentAt,
          status: 'cancelled_by_delete',
          messageBody: n.messageBody,
          idempotencyKey: n.idempotencyKey,
        );
      }
    }
    _inventory.removeWhere((e) => e.id == lotId);
    notifyListeners();
  }

  /// Simula/ejecuta el procesamiento diario de hitos (120, 30, 7 y 0 días) con clave de idempotencia
  /// por destinatario (CP14, CP15, CP16, CP17, CP20).
  int processDailyExpirationMilestones({DateTime? referenceDate}) {
    int processedCount = 0;
    for (final lot in _inventory) {
      if (lot.expirationDate == null) continue;
      final days = ExpirationCalculator.daysUntilExpiration(
        lot.expirationDate,
        referenceDate: referenceDate,
      );
      if (days == null || !AppConstants.notificationMilestonesDays.contains(days)) {
        continue;
      }

      final membersOfHousehold =
          _members.where((m) => m.householdId == lot.householdId).toList();

      for (final member in membersOfHousehold) {
        final expKey = lot.expirationDate!.toIso8601String().split('T').first;
        final idempotencyKey = '${lot.id}:$expKey:$days:${member.userId}';

        final alreadyProcessed = _notifications.any(
          (n) =>
              n.idempotencyKey == idempotencyKey &&
              (n.status == 'sent' || n.status == 'skipped_no_permission'),
        );
        if (alreadyProcessed) continue;

        // CP20: Si el usuario actual tiene permisos push desactivados, no bloquea a los demás
        final isPermissionDenied = _currentUser != null &&
            member.userId == _currentUser!.id &&
            !_currentUser!.notificationsEnabled;

        final record = NotificationRecord(
          id: 'notif_${DateTime.now().microsecondsSinceEpoch}_${_notifications.length}',
          inventoryId: lot.id,
          householdId: lot.householdId,
          recipientUserId: member.userId,
          productDisplayName: lot.catalogItem.displayName,
          milestoneDays: days,
          targetExpirationDate: lot.expirationDate!,
          sentAt: DateTime.now(),
          status: isPermissionDenied ? 'skipped_no_permission' : 'sent',
          messageBody: ExpirationCalculator.buildOfficialAlertMessage(
            lot.catalogItem.displayName,
            days,
          ),
          idempotencyKey: idempotencyKey,
        );
        _notifications.insert(0, record);
        if (!isPermissionDenied) {
          processedCount++;
        }
      }
    }
    notifyListeners();
    return processedCount;
  }

  void _evaluateImmediateMilestoneIfApplicable(InventoryLot lot) {
    final days = lot.daysRemaining();
    if (days != null && AppConstants.notificationMilestonesDays.contains(days)) {
      processDailyExpirationMilestones();
    }
  }

  // ---------------------------------------------------------------------------
  // DATOS INICIALES ALINEADOS CON LA LÁMINA VISUAL Y EXPEDIENTE v1.1
  // ---------------------------------------------------------------------------
  void _seedGlobalCatalog() {
    _catalog.addAll(const [
      CatalogItem(
        id: 'cat_acetaminofen_500',
        name: 'Acetaminofén',
        normalizedName: 'acetaminofen',
        genericName: 'Paracetamol',
        category: 'medication',
        presentation: 'Tabletas',
        concentration: '500 mg',
        defaultUnit: 'Tabletas',
      ),
      CatalogItem(
        id: 'cat_amoxicilina_500',
        name: 'Amoxicilina',
        normalizedName: 'amoxicilina',
        genericName: 'Amoxicilina trihidrato',
        category: 'medication',
        presentation: 'Cápsulas',
        concentration: '500 mg',
        defaultUnit: 'Cápsulas',
      ),
      CatalogItem(
        id: 'cat_ibuprofeno_400',
        name: 'Ibuprofeno',
        normalizedName: 'ibuprofeno',
        genericName: 'Ibuprofeno',
        category: 'medication',
        presentation: 'Tabletas',
        concentration: '400 mg',
        defaultUnit: 'Tabletas',
      ),
      CatalogItem(
        id: 'cat_alcohol_500',
        name: 'Alcohol antiséptico',
        normalizedName: 'alcohol antiseptico',
        genericName: 'Alcohol etílico 70%',
        category: 'first_aid',
        presentation: 'Solución',
        concentration: '500 ml',
        defaultUnit: 'Frasco',
      ),
      CatalogItem(
        id: 'cat_gasas_esteriles',
        name: 'Gasas estériles',
        normalizedName: 'gasas esteriles',
        genericName: 'Gasa tejida estéril',
        category: 'first_aid',
        presentation: 'Gasas',
        concentration: '7.5 x 7.5 cm',
        defaultUnit: 'Sobres',
      ),
      CatalogItem(
        id: 'cat_loratadina_10',
        name: 'Loratadina',
        normalizedName: 'loratadina',
        genericName: 'Loratadina',
        category: 'medication',
        presentation: 'Tabletas',
        concentration: '10 mg',
        defaultUnit: 'Tabletas',
      ),
    ]);
  }

  void _seedOfficialMockupData() {
    final today = ExpirationCalculator.bogotaToday();

    const ana = UserProfile(
      id: 'usr_ana_torres',
      fullName: 'Ana Torres',
      email: 'ana.torres@gmail.com',
    );
    _registeredUsersByEmail['ana.torres@gmail.com'] = ana;
    _registeredPasswordsByEmail['ana.torres@gmail.com'] = 'Medicasa2026';
    _currentUser = ana;

    final household = Household(
      id: 'hh_familia_rodriguez',
      name: 'Familia Rodríguez',
      adminUserId: ana.id,
      maxMembers: 6,
      createdAt: today.subtract(const Duration(days: 45)),
    );
    _households.add(household);
    _activeHousehold = household;

    _members.addAll([
      const HouseholdMember(
        id: 'mem_1',
        householdId: 'hh_familia_rodriguez',
        userId: 'usr_ana_torres',
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        role: 'admin',
        avatarColorHex: '#0D47A1',
      ),
      const HouseholdMember(
        id: 'mem_2',
        householdId: 'hh_familia_rodriguez',
        userId: 'usr_carlos_torres',
        fullName: 'Carlos Torres',
        email: 'carlos.torres@gmail.com',
        role: 'member',
        avatarColorHex: '#00B8A9',
      ),
      const HouseholdMember(
        id: 'mem_3',
        householdId: 'hh_familia_rodriguez',
        userId: 'usr_maria_torres',
        fullName: 'María Torres',
        email: 'maria.torres@gmail.com',
        role: 'member',
        avatarColorHex: '#F9A825',
      ),
      const HouseholdMember(
        id: 'mem_4',
        householdId: 'hh_familia_rodriguez',
        userId: 'usr_juan_torres',
        fullName: 'Juan Torres',
        email: 'juan.torres@gmail.com',
        role: 'member',
        avatarColorHex: '#43A047',
      ),
    ]);

    for (final m in _members) {
      _userActiveHouseholdMap[m.userId] = household.id;
    }

    _invitations.add(
      HouseholdInvitation(
        id: 'inv_fam123',
        householdId: household.id,
        code: 'FAM123',
        createdBy: ana.id,
        expiresAt: today.add(const Duration(days: 7)),
      ),
    );

    final acetaminofen = _catalog[0];
    final amoxicilina = _catalog[1];
    final ibuprofeno = _catalog[2];
    final alcohol = _catalog[3];
    final gasas = _catalog[4];

    _inventory.addAll([
      // 1. Vigente (> 120 días) - Acetaminofén 500 mg L001 x20
      InventoryLot(
        id: 'lot_l001',
        householdId: household.id,
        catalogItem: acetaminofen,
        quantity: 20,
        unit: 'Tabletas',
        lotNumber: 'L001',
        expirationDate: today.add(const Duration(days: 165)),
        location: 'Botiquín principal',
        observations: 'Uso familiar general',
        createdBy: ana.id,
        updatedBy: ana.id,
        createdAt: today.subtract(const Duration(days: 20)),
        updatedAt: today.subtract(const Duration(days: 20)),
      ),
      // 2. Por vencer (30 días) - Amoxicilina 500 mg L002 x10
      InventoryLot(
        id: 'lot_l002',
        householdId: household.id,
        catalogItem: amoxicilina,
        quantity: 10,
        unit: 'Cápsulas',
        lotNumber: 'L002',
        expirationDate: today.add(const Duration(days: 30)),
        location: 'Botiquín principal',
        observations: 'Conservar en lugar fresco y seco',
        createdBy: ana.id,
        updatedBy: ana.id,
        createdAt: today.subtract(const Duration(days: 15)),
        updatedAt: today.subtract(const Duration(days: 15)),
      ),
      // 3. Por vencer (7 días) - Ibuprofeno 400 mg L003 x20
      InventoryLot(
        id: 'lot_l003',
        householdId: household.id,
        catalogItem: ibuprofeno,
        quantity: 20,
        unit: 'Tabletas',
        lotNumber: 'L003',
        expirationDate: today.add(const Duration(days: 7)),
        location: 'Botiquín principal',
        observations: 'Uso familiar',
        createdBy: ana.id,
        updatedBy: ana.id,
        createdAt: today.subtract(const Duration(days: 10)),
        updatedAt: today.subtract(const Duration(days: 10)),
      ),
      // 4. Vence hoy (0 días) - Gasas estériles L004 x5
      InventoryLot(
        id: 'lot_l004',
        householdId: household.id,
        catalogItem: gasas,
        quantity: 5,
        unit: 'Sobres',
        lotNumber: 'L004',
        expirationDate: today,
        location: 'Maletín de emergencias',
        observations: 'Verificar empaque estéril',
        createdBy: ana.id,
        updatedBy: ana.id,
        createdAt: today.subtract(const Duration(days: 30)),
        updatedAt: today.subtract(const Duration(days: 30)),
      ),
      // 5. Vencido (< 0 días) - Alcohol antiséptico 500 ml x3
      InventoryLot(
        id: 'lot_l005',
        householdId: household.id,
        catalogItem: alcohol,
        quantity: 3,
        unit: 'Frasco',
        lotNumber: 'L005',
        expirationDate: today.subtract(const Duration(days: 14)),
        location: 'Botiquín principal',
        observations: 'Disponer de forma segura según instrucciones sanitarias',
        createdBy: ana.id,
        updatedBy: ana.id,
        createdAt: today.subtract(const Duration(days: 90)),
        updatedAt: today.subtract(const Duration(days: 90)),
      ),
    ]);

    // Historial de notificaciones en los 4 hitos oficiales (120, 30, 7 y 0 días - Sección 20)
    _notifications.addAll([
      NotificationRecord(
        id: 'notif_1',
        inventoryId: 'lot_l001',
        householdId: household.id,
        recipientUserId: ana.id,
        productDisplayName: 'Acetaminofén 500 mg',
        milestoneDays: 120,
        targetExpirationDate: today.add(const Duration(days: 120)),
        sentAt: today.subtract(const Duration(days: 2)),
        status: 'sent',
        messageBody: ExpirationCalculator.buildOfficialAlertMessage(
          'Acetaminofén 500 mg',
          120,
        ),
        idempotencyKey: 'seed:120',
      ),
      NotificationRecord(
        id: 'notif_2',
        inventoryId: 'lot_l002',
        householdId: household.id,
        recipientUserId: ana.id,
        productDisplayName: 'Amoxicilina 500 mg',
        milestoneDays: 30,
        targetExpirationDate: today.add(const Duration(days: 30)),
        sentAt: today.subtract(const Duration(days: 1)),
        status: 'sent',
        messageBody: ExpirationCalculator.buildOfficialAlertMessage(
          'Amoxicilina 500 mg',
          30,
        ),
        idempotencyKey: 'seed:30',
      ),
      NotificationRecord(
        id: 'notif_3',
        inventoryId: 'lot_l003',
        householdId: household.id,
        recipientUserId: ana.id,
        productDisplayName: 'Ibuprofeno 400 mg',
        milestoneDays: 7,
        targetExpirationDate: today.add(const Duration(days: 7)),
        sentAt: today,
        status: 'sent',
        messageBody: ExpirationCalculator.buildOfficialAlertMessage(
          'Ibuprofeno 400 mg',
          7,
        ),
        idempotencyKey: 'seed:7',
      ),
      NotificationRecord(
        id: 'notif_4',
        inventoryId: 'lot_l004',
        householdId: household.id,
        recipientUserId: ana.id,
        productDisplayName: 'Alcohol antiséptico',
        milestoneDays: 0,
        targetExpirationDate: today,
        sentAt: today,
        status: 'sent',
        messageBody: ExpirationCalculator.buildOfficialAlertMessage(
          'Alcohol antiséptico',
          0,
        ),
        idempotencyKey: 'seed:0',
      ),
    ]);
  }
}
