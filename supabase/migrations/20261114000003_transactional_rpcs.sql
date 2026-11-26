-- =============================================================================
-- MEDICASA v1.1 - MIGRACIÓN 00003: FUNCIONES TRANSACCIONALES BACKEND (RPC)
-- Cumple con Secciones 3.2, 3.3, 3.5, 9.1 y 10 del Expediente Técnico v1.1
-- =============================================================================

-- -----------------------------------------------------------------------------
-- FUNCIONES AUXILIARES DE SEGURIDAD (SECURITY DEFINER)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_my_active_household_id()
RETURNS UUID
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT household_id
    FROM public.household_members
    WHERE user_id = auth.uid()
      AND status = 'active'
    LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_household_admin(p_household_id UUID)
RETURNS BOOLEAN
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM public.household_members hm
        JOIN public.households h ON h.id = hm.household_id
        WHERE hm.household_id = p_household_id
          AND hm.user_id = auth.uid()
          AND hm.role = 'admin'
          AND hm.status = 'active'
          AND h.admin_user_id = auth.uid()
          AND h.status = 'active'
    );
$$;

-- -----------------------------------------------------------------------------
-- 1. CREAR HOGAR Y ASIGNAR CREADOR COMO ADMINISTRADOR ÚNICO (CP02, CP03, CP06)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_household_with_admin(
    p_name TEXT,
    p_max_members INTEGER DEFAULT 5
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_existing_household UUID;
    v_new_household_id UUID;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Debes iniciar sesión para crear un hogar.';
    END IF;

    IF p_max_members < 1 OR p_max_members > 50 THEN
        RAISE EXCEPTION 'La capacidad del hogar debe ser de al menos 1 persona (incluyendo al administrador).';
    END IF;

    -- Verificar que el usuario no pertenezca ya a un hogar activo (CP06)
    SELECT household_id INTO v_existing_household
    FROM public.household_members
    WHERE user_id = v_user_id AND status = 'active'
    FOR UPDATE;

    IF v_existing_household IS NOT NULL THEN
        RAISE EXCEPTION 'Ya perteneces a un hogar activo. Cada usuario solo puede pertenecer a un hogar.';
    END IF;

    -- Crear hogar
    INSERT INTO public.households (name, admin_user_id, max_members, status)
    VALUES (trim(p_name), v_user_id, p_max_members, 'active')
    RETURNING id INTO v_new_household_id;

    -- Asignar creador como único administrador
    INSERT INTO public.household_members (household_id, user_id, role, status)
    VALUES (v_new_household_id, v_user_id, 'admin', 'active');

    RETURN v_new_household_id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 2. GENERAR INVITACIÓN CON CÓDIGO ÚNICO Y EXPIRACIÓN (CP04)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.create_household_invitation(
    p_household_id UUID,
    p_invited_email TEXT DEFAULT NULL,
    p_custom_code TEXT DEFAULT NULL
)
RETURNS TABLE (
    invitation_id UUID,
    invitation_code TEXT,
    expires_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_max_members INTEGER;
    v_current_members INTEGER;
    v_code TEXT;
    v_code_hash TEXT;
    v_inv_id UUID;
    v_expires TIMESTAMPTZ := now() + INTERVAL '7 days';
BEGIN
    IF NOT public.is_household_admin(p_household_id) THEN
        RAISE EXCEPTION 'Solo el administrador del hogar puede generar invitaciones.';
    END IF;

    SELECT h.max_members INTO v_max_members
    FROM public.households h
    WHERE h.id = p_household_id AND h.status = 'active'
    FOR SHARE;

    SELECT count(*)::INTEGER INTO v_current_members
    FROM public.household_members hm
    WHERE hm.household_id = p_household_id AND hm.status = 'active';

    IF v_current_members >= v_max_members THEN
        RAISE EXCEPTION 'El hogar ha alcanzado su capacidad máxima (% de % integrantes).', v_current_members, v_max_members;
    END IF;

    -- Generar código alfanumérico legible de 6 caracteres (ej. FAM123)
    IF p_custom_code IS NOT NULL AND char_length(trim(p_custom_code)) BETWEEN 4 AND 12 THEN
        v_code := upper(trim(p_custom_code));
    ELSE
        v_code := 'FAM' || upper(substring(encode(gen_random_bytes(3), 'hex') from 1 for 3));
    END IF;

    v_code_hash := encode(digest(v_code, 'sha256'), 'hex');

    INSERT INTO public.household_invitations (
        household_id,
        invitation_code,
        invitation_code_hash,
        invited_email,
        created_by,
        expires_at,
        status
    )
    VALUES (
        p_household_id,
        v_code,
        v_code_hash,
        NULLIF(lower(trim(p_invited_email)), ''),
        v_user_id,
        v_expires,
        'pending'
    )
    RETURNING id INTO v_inv_id;

    RETURN QUERY SELECT v_inv_id, v_code, v_expires;
END;
$$;

-- -----------------------------------------------------------------------------
-- 3. ACEPTAR INVITACIÓN CON CONTROL TRANSACCIONAL DE CAPACIDAD (CP05, CP06)
-- Evita superar la capacidad ante aceptaciones simultáneas mediante FOR UPDATE
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.accept_household_invitation(
    p_invitation_code TEXT
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_clean_code TEXT := upper(trim(p_invitation_code));
    v_code_hash TEXT := encode(digest(v_clean_code, 'sha256'), 'hex');
    v_invitation RECORD;
    v_household RECORD;
    v_current_members INTEGER;
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Debes iniciar sesión para aceptar una invitación.';
    END IF;

    -- 1. Verificar que el usuario no tenga hogar activo
    IF EXISTS (
        SELECT 1 FROM public.household_members
        WHERE user_id = v_user_id AND status = 'active'
    ) THEN
        RAISE EXCEPTION 'Ya perteneces a un hogar activo. No puedes unirte a un segundo hogar.';
    END IF;

    -- 2. Bloquear y validar la invitación
    SELECT * INTO v_invitation
    FROM public.household_invitations
    WHERE (invitation_code_hash = v_code_hash OR upper(invitation_code) = v_clean_code)
      AND status = 'pending'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El código de invitación no es válido o ya fue utilizado.';
    END IF;

    IF v_invitation.expires_at < now() THEN
        UPDATE public.household_invitations
        SET status = 'expired', updated_at = now()
        WHERE id = v_invitation.id;
        RAISE EXCEPTION 'La invitación ha expirado.';
    END IF;

    -- 3. Bloquear la fila del hogar (FOR UPDATE) para serializar aceptaciones concurrentes
    SELECT * INTO v_household
    FROM public.households
    WHERE id = v_invitation.household_id AND status = 'active'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El hogar asociado a la invitación ya no está activo.';
    END IF;

    -- 4. Contar integrantes activos dentro del bloqueo transaccional (CP05)
    SELECT count(*)::INTEGER INTO v_current_members
    FROM public.household_members
    WHERE household_id = v_household.id AND status = 'active';

    IF v_current_members >= v_household.max_members THEN
        RAISE EXCEPTION 'Capacidad máxima alcanzada (% de % personas). No es posible unirse al hogar.',
            v_current_members, v_household.max_members;
    END IF;

    -- 5. Insertar o reactivar membresía como 'member'
    INSERT INTO public.household_members (household_id, user_id, role, status, joined_at, updated_at)
    VALUES (v_household.id, v_user_id, 'member', 'active', now(), now())
    ON CONFLICT (household_id, user_id) DO UPDATE
    SET role = 'member',
        status = 'active',
        joined_at = now(),
        updated_at = now();

    -- 6. Marcar invitación como aceptada
    UPDATE public.household_invitations
    SET status = 'accepted',
        accepted_by = v_user_id,
        accepted_at = now(),
        updated_at = now()
    WHERE id = v_invitation.id;

    RETURN v_household.id;
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. TRANSFERENCIA ATÓMICA DE ADMINISTRACIÓN (Sección 3.3 / Pantalla 20)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.transfer_household_admin(
    p_household_id UUID,
    p_new_admin_user_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_current_admin UUID := auth.uid();
BEGIN
    IF NOT public.is_household_admin(p_household_id) THEN
        RAISE EXCEPTION 'Solo el administrador actual puede transferir la administración.';
    END IF;

    IF p_new_admin_user_id = v_current_admin THEN
        RAISE EXCEPTION 'Ya eres el administrador activo de este hogar.';
    END IF;

    -- Verificar que el destinatario sea un integrante activo del mismo hogar
    IF NOT EXISTS (
        SELECT 1 FROM public.household_members
        WHERE household_id = p_household_id
          AND user_id = p_new_admin_user_id
          AND status = 'active'
        FOR UPDATE
    ) THEN
        RAISE EXCEPTION 'El usuario seleccionado no es un integrante activo de este hogar.';
    END IF;

    -- 1. Degradar al administrador actual a integrante ('member') primero para respetar el índice único parcial
    UPDATE public.household_members
    SET role = 'member', updated_at = now()
    WHERE household_id = p_household_id
      AND user_id = v_current_admin
      AND status = 'active';

    -- 2. Promover al nuevo administrador ('admin')
    UPDATE public.household_members
    SET role = 'admin', updated_at = now()
    WHERE household_id = p_household_id
      AND user_id = p_new_admin_user_id
      AND status = 'active';

    -- 3. Mantener coherencia en households.admin_user_id
    UPDATE public.households
    SET admin_user_id = p_new_admin_user_id,
        updated_at = now()
    WHERE id = p_household_id;

    -- 4. Registrar en auditoría
    INSERT INTO public.audit_logs (household_id, user_id, table_name, operation, record_id, old_values, new_values)
    VALUES (
        p_household_id,
        v_current_admin,
        'households',
        'TRANSFER_ADMIN',
        p_household_id,
        jsonb_build_object('previous_admin_user_id', v_current_admin),
        jsonb_build_object('new_admin_user_id', p_new_admin_user_id)
    );

    RETURN TRUE;
END;
$$;

-- -----------------------------------------------------------------------------
-- 5. RETIRAR INTEGRANTE (Impedir retirar al administrador sin transferir antes)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.remove_household_member(
    p_household_id UUID,
    p_member_user_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_target_role TEXT;
BEGIN
    IF NOT public.is_household_admin(p_household_id) THEN
        RAISE EXCEPTION 'Solo el administrador puede retirar integrantes del hogar.';
    END IF;

    SELECT role INTO v_target_role
    FROM public.household_members
    WHERE household_id = p_household_id
      AND user_id = p_member_user_id
      AND status = 'active'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El integrante no pertenece activamente a este hogar.';
    END IF;

    IF v_target_role = 'admin' THEN
        RAISE EXCEPTION 'No se puede retirar al administrador sin transferir previamente la administración a otro integrante.';
    END IF;

    UPDATE public.household_members
    SET status = 'removed', updated_at = now()
    WHERE household_id = p_household_id
      AND user_id = p_member_user_id
      AND status = 'active';

    RETURN TRUE;
END;
$$;

-- -----------------------------------------------------------------------------
-- 6. ACTUALIZAR CONFIGURACIÓN DEL HOGAR (Nombre y Capacidad)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.update_household_settings(
    p_household_id UUID,
    p_name TEXT,
    p_max_members INTEGER
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_current_members INTEGER;
BEGIN
    IF NOT public.is_household_admin(p_household_id) THEN
        RAISE EXCEPTION 'Solo el administrador puede editar la configuración del hogar.';
    END IF;

    SELECT count(*)::INTEGER INTO v_current_members
    FROM public.household_members
    WHERE household_id = p_household_id AND status = 'active';

    IF p_max_members < v_current_members OR p_max_members < 1 THEN
        RAISE EXCEPTION 'La capacidad máxima (%) no puede ser menor al número actual de integrantes (%).',
            p_max_members, v_current_members;
    END IF;

    UPDATE public.households
    SET name = trim(p_name),
        max_members = p_max_members,
        updated_at = now()
    WHERE id = p_household_id;

    RETURN TRUE;
END;
$$;

-- -----------------------------------------------------------------------------
-- 7. ELIMINAR HOGAR PREVIA CONFIRMACIÓN (Sección 3.3 / Pantalla 21)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.delete_household_confirmed(
    p_household_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF NOT public.is_household_admin(p_household_id) THEN
        RAISE EXCEPTION 'Solo el administrador puede eliminar el hogar.';
    END IF;

    -- Cancelar notificaciones pendientes del hogar
    UPDATE public.notification_logs
    SET delivery_status = 'cancelled_by_delete',
        error_message = 'Hogar eliminado por el administrador.'
    WHERE household_id = p_household_id
      AND delivery_status = 'pending';

    -- Eliminar el hogar (ON DELETE CASCADE limpia membresías, invitaciones e inventario)
    DELETE FROM public.households
    WHERE id = p_household_id;

    RETURN TRUE;
END;
$$;

-- -----------------------------------------------------------------------------
-- 8. REGISTRAR O ACUMULAR CANTIDAD EN INVENTARIO (Sección 4.3 + Regla de acumulación)
-- Si ya existe un registro activo en el hogar con el mismo producto (catalog_item_id),
-- misma unidad, misma fecha de vencimiento y lote compatible, suma la cantidad
-- al registro existente en lugar de duplicarlo. Si la fecha de vencimiento es
-- diferente, crea un nuevo registro independiente.
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.register_or_accumulate_inventory_lot(
    p_household_id UUID,
    p_catalog_item_id UUID,
    p_quantity NUMERIC(10, 2),
    p_unit TEXT,
    p_lot_number TEXT DEFAULT NULL,
    p_expiration_date DATE DEFAULT NULL,
    p_purchase_date DATE DEFAULT NULL,
    p_location TEXT DEFAULT NULL,
    p_observations TEXT DEFAULT NULL
)
RETURNS TABLE (
    inventory_id UUID,
    final_quantity NUMERIC(10, 2),
    was_accumulated BOOLEAN
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_user_id UUID := auth.uid();
    v_existing RECORD;
    v_clean_unit TEXT := trim(p_unit);
    v_clean_lot TEXT := NULLIF(upper(trim(COALESCE(p_lot_number, ''))), '');
    v_new_id UUID;
    v_new_qty NUMERIC(10, 2);
BEGIN
    IF v_user_id IS NULL THEN
        RAISE EXCEPTION 'Debes iniciar sesión para registrar medicamentos.';
    END IF;

    IF p_household_id IS DISTINCT FROM public.get_my_active_household_id() THEN
        RAISE EXCEPTION 'Solo puedes registrar productos en tu propio hogar activo.';
    END IF;

    IF p_quantity <= 0 THEN
        RAISE EXCEPTION 'La cantidad a registrar debe ser mayor a cero.';
    END IF;

    -- Buscar si ya existe un lote activo con las mismas características y misma fecha de vencimiento
    SELECT mi.id, mi.quantity, mi.lot_number, mi.location, mi.observations
    INTO v_existing
    FROM public.medicine_inventory mi
    WHERE mi.household_id = p_household_id
      AND mi.catalog_item_id = p_catalog_item_id
      AND mi.status = 'active'
      AND lower(trim(mi.unit)) = lower(v_clean_unit)
      AND mi.expiration_date IS NOT DISTINCT FROM p_expiration_date
      AND (
          v_clean_lot IS NULL
          OR mi.lot_number IS NULL
          OR upper(trim(mi.lot_number)) = v_clean_lot
      )
    ORDER BY mi.created_at ASC
    LIMIT 1
    FOR UPDATE;

    IF FOUND THEN
        v_new_qty := v_existing.quantity + p_quantity;

        UPDATE public.medicine_inventory
        SET quantity = v_new_qty,
            lot_number = COALESCE(v_existing.lot_number, v_clean_lot),
            location = COALESCE(NULLIF(trim(p_location), ''), v_existing.location),
            observations = COALESCE(NULLIF(trim(p_observations), ''), v_existing.observations),
            updated_by = v_user_id,
            updated_at = now()
        WHERE id = v_existing.id;

        RETURN QUERY SELECT v_existing.id, v_new_qty, TRUE;
    ELSE
        INSERT INTO public.medicine_inventory (
            household_id,
            catalog_item_id,
            quantity,
            unit,
            lot_number,
            expiration_date,
            purchase_date,
            location,
            observations,
            status,
            created_by,
            updated_by
        )
        VALUES (
            p_household_id,
            p_catalog_item_id,
            p_quantity,
            v_clean_unit,
            v_clean_lot,
            p_expiration_date,
            p_purchase_date,
            NULLIF(trim(p_location), ''),
            NULLIF(trim(p_observations), ''),
            'active',
            v_user_id,
            v_user_id
        )
        RETURNING id, quantity INTO v_new_id, v_new_qty;

        RETURN QUERY SELECT v_new_id, v_new_qty, FALSE;
    END IF;
END;
$$;
