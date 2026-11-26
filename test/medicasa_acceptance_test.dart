import 'package:flutter_test/flutter_test.dart';
import 'package:medicasa/core/services/medicasa_controller.dart';
import 'package:medicasa/core/utils/expiration_calculator.dart';
import 'package:medicasa/shared/models/medicasa_models.dart';

void main() {
  group('MEDICASA v1.1 - Criterios de Aceptación (CP01 a CP20)', () {
    late MedicasaController controller;

    setUp(() {
      controller = MedicasaController(seedDemoHousehold: false);
    });

    test('CP01: Crear usuario correctamente sin hogar inicial', () {
      final user = controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      expect(user.fullName, 'Ana Torres');
      expect(controller.activeHousehold, isNull);
    });

    test('CP02 y CP03: Crear hogar, asignar creador como administrador y definir capacidad', () {
      controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      final household = controller.createHousehold(
        name: 'Familia Rodríguez',
        maxMembers: 2,
      );

      expect(household.name, 'Familia Rodríguez');
      expect(household.maxMembers, 2);
      expect(controller.isCurrentUserAdmin, isTrue);
      expect(controller.householdMembers.length, 1);
      expect(controller.householdMembers.first.role, 'admin');
    });

    test('CP04 y CP05: Generar invitación e impedir superar la capacidad máxima del hogar', () {
      controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      controller.createHousehold(name: 'Familia Rodríguez', maxMembers: 2);

      // CP04: Generar invitación
      final inv1 = controller.generateInvitation(customCode: 'FAM123');
      expect(inv1.code, 'FAM123');

      // Se une el integrante #2 (capacidad 2/2)
      const carlos = UserProfile(
        id: 'usr_carlos',
        fullName: 'Carlos Torres',
        email: 'carlos@gmail.com',
      );
      controller.acceptInvitation(code: 'FAM123', joiningUser: carlos);
      expect(controller.householdMembers.length, 2);

      // CP05: Superar capacidad (intentar generar u obtener cupo para integrante #3)
      expect(
        () => controller.generateInvitation(customCode: 'FAM999'),
        throwsStateError,
      );
    });

    test('CP06: Impedir crear o pertenecer a un segundo hogar activo', () {
      controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      controller.createHousehold(name: 'Hogar Uno', maxMembers: 4);

      expect(
        () => controller.createHousehold(name: 'Segundo Hogar', maxMembers: 4),
        throwsStateError,
      );
    });

    test('CP07: Garantizar un único administrador activo y transferencia atómica', () {
      controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      controller.createHousehold(name: 'Familia Rodríguez', maxMembers: 4);
      final inv = controller.generateInvitation(customCode: 'FAM123');

      const maria = UserProfile(
        id: 'usr_maria',
        fullName: 'María Torres',
        email: 'maria@gmail.com',
      );
      controller.acceptInvitation(code: inv.code, joiningUser: maria);

      // No se puede eliminar al administrador sin transferir previamente
      expect(
        () => controller.removeMember(controller.currentUser!.id),
        throwsStateError,
      );

      // Transferencia atómica a María
      controller.transferAdministration(maria.id);

      final admins = controller.householdMembers.where((m) => m.isAdmin).toList();
      expect(admins.length, 1);
      expect(admins.first.userId, maria.id);
    });

    test('CP08, CP09, CP10 y CP11: Catálogo global normalizado y registro de lotes independientes', () {
      controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      controller.createHousehold(name: 'Familia Rodríguez', maxMembers: 4);

      // CP09: Crear producto nuevo en catálogo global
      final created = controller.createCatalogItem(
        name: '  Cetirizina  ',
        genericName: 'Cetirizina diclorhidrato',
        category: 'medication',
        presentation: 'Tabletas',
        concentration: '10 mg',
      );
      expect(created.normalizedName, 'cetirizina');

      // CP10: Buscar producto nuevo aparece como sugerencia
      final searchResults = controller.searchGlobalCatalog('cetiri');
      expect(searchResults.any((item) => item.id == created.id), isTrue);

      // CP08 y CP11: Registrar múltiples lotes del mismo producto con vencimientos distintos
      final today = ExpirationCalculator.bogotaToday();
      final lot1 = controller.registerInventoryLot(
        catalogItem: created,
        quantity: 20,
        unit: 'Tabletas',
        lotNumber: 'L001',
        expirationDate: today.add(const Duration(days: 150)),
      );
      final lot2 = controller.registerInventoryLot(
        catalogItem: created,
        quantity: 10,
        unit: 'Tabletas',
        lotNumber: 'L002',
        expirationDate: today.add(const Duration(days: 45)),
      );

      expect(controller.householdInventory.length, 2);
      expect(lot1.id, isNot(equals(lot2.id)));
      expect(lot1.dynamicStatus(today), ExpirationStatus.vigente);
      expect(lot2.dynamicStatus(today), ExpirationStatus.porVencer);

      // Si se registra de nuevo el mismo medicamento con las mismas características
      // y la MISMA fecha de vencimiento, se suma la cantidad al existente sin duplicar fila
      final accumulated = controller.registerInventoryLot(
        catalogItem: created,
        quantity: 15,
        unit: 'Tabletas',
        lotNumber: 'L001',
        expirationDate: today.add(const Duration(days: 150)),
      );
      expect(controller.lastRegistrationWasAccumulated, isTrue);
      expect(controller.householdInventory.length, 2);
      expect(accumulated.id, equals(lot1.id));
      expect(accumulated.quantity, equals(35)); // 20 + 15 = 35 unidades
    });

    test('CP14, CP15, CP16, CP17: Hitos 120, 30, 7 y 0 días con idempotencia por destinatario', () {
      controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      controller.createHousehold(name: 'Familia Rodríguez', maxMembers: 4);
      final product = controller.catalogItems.first;
      final today = ExpirationCalculator.bogotaToday();

      for (final milestone in [120, 30, 7, 0]) {
        controller.registerInventoryLot(
          catalogItem: product,
          quantity: 10,
          unit: 'Tabletas',
          lotNumber: 'L_$milestone',
          expirationDate: today.add(Duration(days: milestone)),
        );
      }

      // Ejecutar por segunda vez el proceso diario: la clave de idempotencia impide duplicados
      final secondRunCount =
          controller.processDailyExpirationMilestones(referenceDate: today);
      expect(secondRunCount, 0);
      expect(controller.householdNotifications.length, 4);
    });

    test('CP18, CP19 y CP20: Recalcular al modificar, cancelar al eliminar y aislar permisos push', () {
      controller.registerUser(
        fullName: 'Ana Torres',
        email: 'ana.torres@gmail.com',
        password: 'Password123',
      );
      controller.createHousehold(name: 'Familia Rodríguez', maxMembers: 4);
      final inv = controller.generateInvitation(customCode: 'FAM777');
      const carlos = UserProfile(
        id: 'usr_carlos',
        fullName: 'Carlos Torres',
        email: 'carlos@gmail.com',
      );
      controller.acceptInvitation(code: inv.code, joiningUser: carlos);

      // CP20: Ana desactiva permisos push; Carlos sigue recibiendo la alerta sin bloqueo
      controller.toggleNotifications(false);

      final today = ExpirationCalculator.bogotaToday();
      final lot = controller.registerInventoryLot(
        catalogItem: controller.catalogItems.first,
        quantity: 15,
        unit: 'Tabletas',
        lotNumber: 'L_PUSH',
        expirationDate: today.add(const Duration(days: 30)),
      );

      // Solo Carlos recibe la alerta 'sent' (1 destinatario activo con push), Ana queda 'skipped_no_permission'
      expect(controller.householdNotifications.length, 1);

      // CP18: Modificar fecha de vencimiento conserva el historial enviado y permite nuevos hitos
      controller.updateInventoryLot(
        lotId: lot.id,
        quantity: 15,
        unit: 'Tabletas',
        lotNumber: 'L_PUSH',
        expirationDate: today.add(const Duration(days: 7)),
      );
      expect(controller.householdNotifications.length, 2);

      // CP19: Eliminar lote retira el producto del inventario activo
      controller.deleteInventoryLot(lot.id);
      expect(controller.householdInventory.where((e) => e.id == lot.id), isEmpty);
    });
  });
}
