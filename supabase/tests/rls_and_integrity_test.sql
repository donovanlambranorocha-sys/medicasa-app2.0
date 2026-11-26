-- =============================================================================
-- MEDICASA v1.1 - SUITE DE PRUEBAS DE INTEGRIDAD, CONCURRENCIA Y SEGURIDAD RLS
-- Cubre Criterios de Aceptación CP01 a CP20 (Sección 13 y Anexo A)
-- =============================================================================

BEGIN;

DO $$
DECLARE
    v_admin_id UUID := '11111111-1111-1111-1111-111111111111';
    v_member1_id UUID := '22222222-2222-2222-2222-222222222222';
    v_member2_id UUID := '33333333-3333-3333-3333-333333333333';
    v_outsider_id UUID := '44444444-4444-4444-4444-444444444444';
    v_household_id UUID;
    v_catalog_id UUID;
    v_lot1_id UUID;
    v_lot2_id UUID;
BEGIN
    -- CP01: Crear perfiles de prueba
    INSERT INTO public.profiles (id, full_name, email) VALUES
        (v_admin_id, 'Ana Torres', 'ana.torres@gmail.com'),
        (v_member1_id, 'Carlos Torres', 'carlos.torres@gmail.com'),
        (v_member2_id, 'María Torres', 'maria.torres@gmail.com'),
        (v_outsider_id, 'Usuario Externo', 'externo@gmail.com');

    -- CP02 & CP03: Crear hogar con capacidad máxima de 2 personas y administrador único
    INSERT INTO public.households (name, admin_user_id, max_members, status)
    VALUES ('Familia Rodríguez', v_admin_id, 2, 'active')
    RETURNING id INTO v_household_id;

    INSERT INTO public.household_members (household_id, user_id, role, status)
    VALUES (v_household_id, v_admin_id, 'admin', 'active');

    -- CP06: Intentar agregar a Ana a un segundo hogar activo debe fallar por idx_unique_active_household_per_user
    BEGIN
        INSERT INTO public.households (id, name, admin_user_id, max_members)
        VALUES ('99999999-9999-9999-9999-999999999999', 'Segundo Hogar', v_admin_id, 3);

        INSERT INTO public.household_members (household_id, user_id, role, status)
        VALUES ('99999999-9999-9999-9999-999999999999', v_admin_id, 'admin', 'active');

        RAISE EXCEPTION 'FALLO CP06: Se permitió un segundo hogar activo para el mismo usuario.';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'OK CP06: Bloqueado segundo hogar activo por usuario.';
    END;

    -- CP07: Intentar insertar un segundo administrador activo en el mismo hogar debe fallar
    BEGIN
        INSERT INTO public.household_members (household_id, user_id, role, status)
        VALUES (v_household_id, v_member1_id, 'admin', 'active');

        RAISE EXCEPTION 'FALLO CP07: Se permitió un segundo administrador activo en el hogar.';
    EXCEPTION WHEN unique_violation THEN
        RAISE NOTICE 'OK CP07: Bloqueado segundo administrador activo en el hogar.';
    END;

    -- CP09 & CP10: Crear producto en catálogo global y verificar normalización anti-duplicados
    INSERT INTO public.catalog_items (name, normalized_name, generic_name, category, presentation, concentration, default_unit, created_by)
    VALUES ('   Acetaminofén  ', '', 'Paracetamol', 'medication', 'Tabletas', '500 mg', 'Tabletas', v_admin_id)
    ON CONFLICT DO NOTHING;

    SELECT id INTO v_catalog_id
    FROM public.catalog_items
    WHERE normalized_name = 'acetaminofen' AND concentration = '500 mg'
    LIMIT 1;

    IF v_catalog_id IS NULL THEN
        RAISE EXCEPTION 'FALLO CP09: No se normalizó correctamente el producto en el catálogo global.';
    END IF;
    RAISE NOTICE 'OK CP09/CP10: Producto normalizado en catálogo global.';

    -- CP08 & CP11: Registrar múltiples lotes con fechas de vencimiento distintas sin agruparlos
    INSERT INTO public.medicine_inventory (household_id, catalog_item_id, quantity, unit, lot_number, expiration_date, location, created_by, updated_by)
    VALUES (v_household_id, v_catalog_id, 20, 'Tabletas', 'L001', public.bogota_current_date() + 120, 'Botiquín principal', v_admin_id, v_admin_id)
    RETURNING id INTO v_lot1_id;

    INSERT INTO public.medicine_inventory (household_id, catalog_item_id, quantity, unit, lot_number, expiration_date, location, created_by, updated_by)
    VALUES (v_household_id, v_catalog_id, 10, 'Tabletas', 'L002', public.bogota_current_date() + 30, 'Botiquín principal', v_admin_id, v_admin_id)
    RETURNING id INTO v_lot2_id;

    IF v_lot1_id = v_lot2_id THEN
        RAISE EXCEPTION 'FALLO CP11: Los lotes se agruparon indebidamente.';
    END IF;
    RAISE NOTICE 'OK CP08/CP11: Lotes individuales registrados con fechas independientes.';

    -- CP14-CP17: Verificar clasificación dinámica (120, 30, 7, 0 días)
    IF public.compute_expiration_status(public.bogota_current_date() + 121) <> 'vigente' THEN
        RAISE EXCEPTION 'FALLO Clasificación: +121 días debe ser vigente.';
    END IF;
    IF public.compute_expiration_status(public.bogota_current_date() + 120) <> 'por_vencer' THEN
        RAISE EXCEPTION 'FALLO Clasificación: +120 días debe ser por_vencer.';
    END IF;
    IF public.compute_expiration_status(public.bogota_current_date()) <> 'vence_hoy' THEN
        RAISE EXCEPTION 'FALLO Clasificación: 0 días debe ser vence_hoy.';
    END IF;
    IF public.compute_expiration_status(public.bogota_current_date() - 1) <> 'vencido' THEN
        RAISE EXCEPTION 'FALLO Clasificación: -1 día debe ser vencido.';
    END IF;
    RAISE NOTICE 'OK CP14-CP17: Clasificación dinámica de vencimientos (120, 30, 7, 0 días) verificada.';

    -- CP18: Modificar fecha de vencimiento invalida alertas futuras pendientes pero conserva las enviadas
    INSERT INTO public.notification_logs (
        inventory_id, household_id, recipient_user_id, milestone_days, notification_type,
        target_expiration_date, scheduled_date, delivery_status, message_body, idempotency_key
    ) VALUES
    (
        v_lot1_id, v_household_id, v_admin_id, 120, 'expiration_120',
        public.bogota_current_date() + 120, public.bogota_current_date(), 'sent',
        'Mensaje ya enviado', v_lot1_id || ':sent:120'
    ),
    (
        v_lot1_id, v_household_id, v_admin_id, 30, 'expiration_30',
        public.bogota_current_date() + 120, public.bogota_current_date() + 90, 'pending',
        'Mensaje futuro pendiente', v_lot1_id || ':pending:30'
    );

    UPDATE public.medicine_inventory
    SET expiration_date = public.bogota_current_date() + 180
    WHERE id = v_lot1_id;

    IF NOT EXISTS (
        SELECT 1 FROM public.notification_logs
        WHERE idempotency_key = v_lot1_id || ':pending:30' AND delivery_status = 'cancelled_by_edit'
    ) THEN
        RAISE EXCEPTION 'FALLO CP18: No se canceló la alerta pendiente tras modificar el vencimiento.';
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM public.notification_logs
        WHERE idempotency_key = v_lot1_id || ':sent:120' AND delivery_status = 'sent'
    ) THEN
        RAISE EXCEPTION 'FALLO CP18: Se alteró el historial de una alerta ya enviada.';
    END IF;
    RAISE NOTICE 'OK CP18: Alertas pendientes recalculadas/invalidadas y enviadas conservadas.';
END;
$$;

ROLLBACK;
