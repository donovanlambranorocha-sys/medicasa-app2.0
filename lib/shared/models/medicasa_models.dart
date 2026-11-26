import '../../core/utils/expiration_calculator.dart';

class UserProfile {
  final String id;
  final String fullName;
  final String email;
  final bool notificationsEnabled;
  final String language;

  const UserProfile({
    required this.id,
    required this.fullName,
    required this.email,
    this.notificationsEnabled = true,
    this.language = 'Español',
  });

  String get firstName => fullName.trim().split(' ').first;

  Map<String, dynamic> toJson() => {
        'id': id,
        'fullName': fullName,
        'email': email,
        'notificationsEnabled': notificationsEnabled,
        'language': language,
      };

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        id: json['id'] as String,
        fullName: json['fullName'] as String,
        email: json['email'] as String,
        notificationsEnabled: json['notificationsEnabled'] as bool? ?? true,
        language: json['language'] as String? ?? 'Español',
      );

  UserProfile copyWith({
    String? fullName,
    String? email,
    bool? notificationsEnabled,
    String? language,
  }) {
    return UserProfile(
      id: id,
      fullName: fullName ?? this.fullName,
      email: email ?? this.email,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
      language: language ?? this.language,
    );
  }
}

class Household {
  final String id;
  final String name;
  final String adminUserId;
  final int maxMembers;
  final DateTime createdAt;

  const Household({
    required this.id,
    required this.name,
    required this.adminUserId,
    required this.maxMembers,
    required this.createdAt,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'adminUserId': adminUserId,
        'maxMembers': maxMembers,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Household.fromJson(Map<String, dynamic> json) => Household(
        id: json['id'] as String,
        name: json['name'] as String,
        adminUserId: json['adminUserId'] as String,
        maxMembers: (json['maxMembers'] as num).toInt(),
        createdAt: DateTime.parse(json['createdAt'] as String),
      );

  Household copyWith({
    String? name,
    String? adminUserId,
    int? maxMembers,
  }) {
    return Household(
      id: id,
      name: name ?? this.name,
      adminUserId: adminUserId ?? this.adminUserId,
      maxMembers: maxMembers ?? this.maxMembers,
      createdAt: createdAt,
    );
  }
}

class HouseholdMember {
  final String id;
  final String householdId;
  final String userId;
  final String fullName;
  final String email;
  final String role; // 'admin' | 'member'
  final String avatarColorHex;

  const HouseholdMember({
    required this.id,
    required this.householdId,
    required this.userId,
    required this.fullName,
    required this.email,
    required this.role,
    this.avatarColorHex = '#0D47A1',
  });

  bool get isAdmin => role == 'admin';

  Map<String, dynamic> toJson() => {
        'id': id,
        'householdId': householdId,
        'userId': userId,
        'fullName': fullName,
        'email': email,
        'role': role,
        'avatarColorHex': avatarColorHex,
      };

  factory HouseholdMember.fromJson(Map<String, dynamic> json) =>
      HouseholdMember(
        id: json['id'] as String,
        householdId: json['householdId'] as String,
        userId: json['userId'] as String,
        fullName: json['fullName'] as String,
        email: json['email'] as String,
        role: json['role'] as String,
        avatarColorHex: json['avatarColorHex'] as String? ?? '#0D47A1',
      );

  HouseholdMember copyWith({String? role}) {
    return HouseholdMember(
      id: id,
      householdId: householdId,
      userId: userId,
      fullName: fullName,
      email: email,
      role: role ?? this.role,
      avatarColorHex: avatarColorHex,
    );
  }
}

class HouseholdInvitation {
  final String id;
  final String householdId;
  final String code;
  final String createdBy;
  final DateTime expiresAt;
  final String status; // 'pending' | 'accepted' | 'expired' | 'revoked'

  const HouseholdInvitation({
    required this.id,
    required this.householdId,
    required this.code,
    required this.createdBy,
    required this.expiresAt,
    this.status = 'pending',
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'householdId': householdId,
        'code': code,
        'createdBy': createdBy,
        'expiresAt': expiresAt.toIso8601String(),
        'status': status,
      };

  factory HouseholdInvitation.fromJson(Map<String, dynamic> json) =>
      HouseholdInvitation(
        id: json['id'] as String,
        householdId: json['householdId'] as String,
        code: json['code'] as String,
        createdBy: json['createdBy'] as String,
        expiresAt: DateTime.parse(json['expiresAt'] as String),
        status: json['status'] as String? ?? 'pending',
      );
}

class CatalogItem {
  final String id;
  final String name;
  final String normalizedName;
  final String? genericName;
  final String category; // 'medication' | 'first_aid'
  final String presentation;
  final String? concentration;
  final String defaultUnit;
  final bool requiresExpiration;

  const CatalogItem({
    required this.id,
    required this.name,
    required this.normalizedName,
    this.genericName,
    required this.category,
    required this.presentation,
    this.concentration,
    required this.defaultUnit,
    this.requiresExpiration = true,
  });

  String get displayName =>
      concentration != null && concentration!.trim().isNotEmpty
          ? '$name $concentration'
          : name;

  bool get isMedication => category == 'medication';

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'normalizedName': normalizedName,
        'genericName': genericName,
        'category': category,
        'presentation': presentation,
        'concentration': concentration,
        'defaultUnit': defaultUnit,
        'requiresExpiration': requiresExpiration,
      };

  factory CatalogItem.fromJson(Map<String, dynamic> json) => CatalogItem(
        id: json['id'] as String,
        name: json['name'] as String,
        normalizedName: json['normalizedName'] as String,
        genericName: json['genericName'] as String?,
        category: json['category'] as String,
        presentation: json['presentation'] as String,
        concentration: json['concentration'] as String?,
        defaultUnit: json['defaultUnit'] as String,
        requiresExpiration: json['requiresExpiration'] as bool? ?? true,
      );
}

class InventoryLot {
  final String id;
  final String householdId;
  final CatalogItem catalogItem;
  final int quantity;
  final String unit;
  final String? lotNumber;
  final DateTime? expirationDate;
  final DateTime? purchaseDate;
  final String? location;
  final String? observations;
  final String createdBy;
  final String updatedBy;
  final DateTime createdAt;
  final DateTime updatedAt;

  const InventoryLot({
    required this.id,
    required this.householdId,
    required this.catalogItem,
    required this.quantity,
    required this.unit,
    this.lotNumber,
    this.expirationDate,
    this.purchaseDate,
    this.location,
    this.observations,
    required this.createdBy,
    required this.updatedBy,
    required this.createdAt,
    required this.updatedAt,
  });

  /// Clasificación calculada dinámicamente según Sección 6.2 y 20 (120, 30, 7, 0 días).
  ExpirationStatus dynamicStatus([DateTime? referenceDate]) =>
      ExpirationCalculator.classify(expirationDate, referenceDate: referenceDate);

  int? daysRemaining([DateTime? referenceDate]) =>
      ExpirationCalculator.daysUntilExpiration(expirationDate, referenceDate: referenceDate);

  Map<String, dynamic> toJson() => {
        'id': id,
        'householdId': householdId,
        'catalogItem': catalogItem.toJson(),
        'quantity': quantity,
        'unit': unit,
        'lotNumber': lotNumber,
        'expirationDate': expirationDate?.toIso8601String(),
        'purchaseDate': purchaseDate?.toIso8601String(),
        'location': location,
        'observations': observations,
        'createdBy': createdBy,
        'updatedBy': updatedBy,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
      };

  factory InventoryLot.fromJson(Map<String, dynamic> json) => InventoryLot(
        id: json['id'] as String,
        householdId: json['householdId'] as String,
        catalogItem: CatalogItem.fromJson(
          Map<String, dynamic>.from(json['catalogItem'] as Map),
        ),
        quantity: (json['quantity'] as num).toInt(),
        unit: json['unit'] as String,
        lotNumber: json['lotNumber'] as String?,
        expirationDate: json['expirationDate'] != null
            ? DateTime.parse(json['expirationDate'] as String)
            : null,
        purchaseDate: json['purchaseDate'] != null
            ? DateTime.parse(json['purchaseDate'] as String)
            : null,
        location: json['location'] as String?,
        observations: json['observations'] as String?,
        createdBy: json['createdBy'] as String,
        updatedBy: json['updatedBy'] as String,
        createdAt: DateTime.parse(json['createdAt'] as String),
        updatedAt: DateTime.parse(json['updatedAt'] as String),
      );

  InventoryLot copyWith({
    int? quantity,
    String? unit,
    String? lotNumber,
    DateTime? expirationDate,
    String? location,
    String? observations,
    String? updatedBy,
    DateTime? updatedAt,
  }) {
    return InventoryLot(
      id: id,
      householdId: householdId,
      catalogItem: catalogItem,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      lotNumber: lotNumber ?? this.lotNumber,
      expirationDate: expirationDate ?? this.expirationDate,
      purchaseDate: purchaseDate,
      location: location ?? this.location,
      observations: observations ?? this.observations,
      createdBy: createdBy,
      updatedBy: updatedBy ?? this.updatedBy,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }
}

class NotificationRecord {
  final String id;
  final String inventoryId;
  final String householdId;
  final String recipientUserId;
  final String productDisplayName;
  final int milestoneDays; // 120, 30, 7, 0
  final DateTime targetExpirationDate;
  final DateTime sentAt;
  final String status; // 'sent' | 'cancelled_by_edit' | 'cancelled_by_delete' | 'skipped_no_permission'
  final String messageBody;
  final String idempotencyKey;

  const NotificationRecord({
    required this.id,
    required this.inventoryId,
    required this.householdId,
    required this.recipientUserId,
    required this.productDisplayName,
    required this.milestoneDays,
    required this.targetExpirationDate,
    required this.sentAt,
    required this.status,
    required this.messageBody,
    required this.idempotencyKey,
  });

  String get titleLabel {
    switch (milestoneDays) {
      case 120:
        return 'Vence en 120 días';
      case 30:
        return 'Vence en 30 días';
      case 7:
        return 'Vence en 7 días';
      case 0:
        return 'Vence hoy';
      default:
        return 'Vence en $milestoneDays días';
    }
  }
}
