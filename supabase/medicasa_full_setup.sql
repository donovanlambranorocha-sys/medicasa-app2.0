-- =============================================================================
-- MEDICASA v1.1 - SCRIPT MAESTRO CONSOLIDADO PARA SUPABASE SQL EDITOR
-- Instrucciones:
-- 1. Entra a tu proyecto en https://supabase.com/dashboard
-- 2. Abre "SQL Editor" -> "New query"
-- 3. Pega todo este contenido y haz clic en "Run"
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "unaccent";

-- -----------------------------------------------------------------------------
-- 1. TABLAS PRINCIPALES (Migración 00001)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.profiles (
    id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
    full_name TEXT NOT NULL CHECK (char_length(trim(full_name)) >= 2),
    email TEXT NOT NULL UNIQUE CHECK (position('@' in email) > 1),
    account_status TEXT NOT NULL DEFAULT 'active' CHECK (account_status IN ('active', 'suspended')),
    notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    language_code TEXT NOT NULL DEFAULT 'es' CHECK (language_code IN ('es', 'en')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.households (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL CHECK (char_length(trim(name)) BETWEEN 2 AND 80),
    admin_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    max_members INTEGER NOT NULL DEFAULT 5 CHECK (max_members >= 1 AND max_members <= 50),
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.household_members (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    household_id UUID NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    role TEXT NOT NULL CHECK (role IN ('admin', 'member')),
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'removed')),
    joined_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_household_members_household_user UNIQUE (household_id, user_id)
);

CREATE TABLE IF NOT EXISTS public.household_invitations (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    household_id UUID NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
    invitation_code TEXT NOT NULL CHECK (char_length(trim(invitation_code)) BETWEEN 4 AND 16),
    invitation_code_hash TEXT NOT NULL UNIQUE,
    invited_email TEXT NULL,
    created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    expires_at TIMESTAMPTZ NOT NULL,
    accepted_by UUID NULL REFERENCES public.profiles(id) ON DELETE SET NULL,
    accepted_at TIMESTAMPTZ NULL,
    status TEXT NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'accepted', 'expired', 'revoked')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.catalog_items (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL CHECK (char_length(trim(name)) >= 2),
    normalized_name TEXT NOT NULL,
    generic_name TEXT NULL,
    category TEXT NOT NULL CHECK (category IN ('medication', 'first_aid')),
    presentation TEXT NOT NULL CHECK (char_length(trim(presentation)) >= 2),
    concentration TEXT NULL,
    default_unit TEXT NOT NULL CHECK (char_length(trim(default_unit)) >= 1),
    requires_expiration BOOLEAN NOT NULL DEFAULT TRUE,
    created_by UUID NULL REFERENCES public.profiles(id) ON DELETE SET NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.medicine_inventory (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    household_id UUID NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
    catalog_item_id UUID NOT NULL REFERENCES public.catalog_items(id) ON DELETE RESTRICT,
    quantity NUMERIC(10, 2) NOT NULL CHECK (quantity >= 0),
    unit TEXT NOT NULL CHECK (char_length(trim(unit)) >= 1),
    lot_number TEXT NULL,
    expiration_date DATE NULL,
    purchase_date DATE NULL,
    location TEXT NULL,
    observations TEXT NULL,
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'depleted', 'removed')),
    created_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    updated_by UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.device_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    token TEXT NOT NULL UNIQUE,
    platform TEXT NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.notification_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    inventory_id UUID NOT NULL REFERENCES public.medicine_inventory(id) ON DELETE CASCADE,
    household_id UUID NOT NULL REFERENCES public.households(id) ON DELETE CASCADE,
    recipient_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    device_token_id UUID NULL REFERENCES public.device_tokens(id) ON DELETE SET NULL,
    milestone_days INTEGER NOT NULL CHECK (milestone_days IN (120, 30, 7, 0)),
    notification_type TEXT NOT NULL CHECK (notification_type IN ('expiration_120', 'expiration_30', 'expiration_7', 'expiration_0')),
    target_expiration_date DATE NOT NULL,
    scheduled_date DATE NOT NULL,
    sent_at TIMESTAMPTZ NULL,
    delivery_status TEXT NOT NULL DEFAULT 'pending' CHECK (
        delivery_status IN ('pending', 'sent', 'failed', 'cancelled_by_edit', 'cancelled_by_delete', 'skipped_no_permission')
    ),
    message_body TEXT NOT NULL,
    error_message TEXT NULL,
    idempotency_key TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS public.audit_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    household_id UUID NULL REFERENCES public.households(id) ON DELETE CASCADE,
    user_id UUID NULL REFERENCES public.profiles(id) ON DELETE SET NULL,
    table_name TEXT NOT NULL,
    operation TEXT NOT NULL CHECK (operation IN ('INSERT', 'UPDATE', 'DELETE', 'TRANSFER_ADMIN')),
    record_id UUID NOT NULL,
    old_values JSONB NULL,
    new_values JSONB NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

-- -----------------------------------------------------------------------------
-- 2. ÍNDICES ÚNICOS, NORMALIZACIÓN Y TRIGGERS (Migración 00002)
-- -----------------------------------------------------------------------------
CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_active_household_per_user
    ON public.household_members (user_id)
    WHERE status = 'active';

CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_active_admin_per_household
    ON public.household_members (household_id)
    WHERE role = 'admin' AND status = 'active';

CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_pending_invitation_code
    ON public.household_invitations (upper(trim(invitation_code)))
    WHERE status = 'pending';

CREATE OR REPLACE FUNCTION public.normalize_catalog_text(p_input TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_input IS NULL THEN
        RETURN '';
    END IF;
    RETURN regexp_replace(lower(trim(public.unaccent(p_input))), '\s+', ' ', 'g');
END;
$$;

CREATE OR REPLACE FUNCTION public.trg_fn_normalize_catalog_item()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
BEGIN
    NEW.name := regexp_replace(trim(NEW.name), '\s+', ' ', 'g');
    NEW.normalized_name := public.normalize_catalog_text(NEW.name);
    NEW.presentation := regexp_replace(trim(NEW.presentation), '\s+', ' ', 'g');
    IF NEW.concentration IS NOT NULL THEN
        NEW.concentration := NULLIF(regexp_replace(trim(NEW.concentration), '\s+', ' ', 'g'), '');
    END IF;
    NEW.updated_at := now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_normalize_catalog_item ON public.catalog_items;
CREATE TRIGGER trg_normalize_catalog_item
    BEFORE INSERT OR UPDATE ON public.catalog_items
    FOR EACH ROW
    EXECUTE FUNCTION public.trg_fn_normalize_catalog_item();

CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_catalog_item_identity
    ON public.catalog_items (
        normalized_name,
        public.normalize_catalog_text(presentation),
        public.normalize_catalog_text(coalesce(concentration, ''))
    )
    WHERE is_active = TRUE;

CREATE OR REPLACE FUNCTION public.trg_fn_validate_and_handle_inventory()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_requires_exp BOOLEAN;
BEGIN
    SELECT requires_expiration INTO v_requires_exp
    FROM public.catalog_items
    WHERE id = NEW.catalog_item_id;

    IF v_requires_exp IS TRUE AND NEW.expiration_date IS NULL THEN
        RAISE EXCEPTION 'El producto seleccionado requiere fecha de vencimiento obligatoria.';
    END IF;

    NEW.updated_at := now();

    IF TG_OP = 'UPDATE' THEN
        IF OLD.expiration_date IS DISTINCT FROM NEW.expiration_date THEN
            UPDATE public.notification_logs
            SET delivery_status = 'cancelled_by_edit',
                error_message = 'Fecha de vencimiento modificada; hito pendiente invalidado.'
            WHERE inventory_id = NEW.id
              AND delivery_status = 'pending';
        END IF;

        IF OLD.status = 'active' AND NEW.status IN ('removed', 'depleted') THEN
            UPDATE public.notification_logs
            SET delivery_status = 'cancelled_by_delete',
                error_message = 'Registro retirado o agotado; alertas pendientes canceladas.'
            WHERE inventory_id = NEW.id
              AND delivery_status = 'pending';
        END IF;
    END IF;

    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_validate_and_handle_inventory ON public.medicine_inventory;
CREATE TRIGGER trg_validate_and_handle_inventory
    BEFORE INSERT OR UPDATE ON public.medicine_inventory
    FOR EACH ROW
    EXECUTE FUNCTION public.trg_fn_validate_and_handle_inventory();

CREATE OR REPLACE FUNCTION public.handle_new_auth_user()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    INSERT INTO public.profiles (id, full_name, email)
    VALUES (
        NEW.id,
        COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'full_name'), ''), split_part(NEW.email, '@', 1)),
        NEW.email
    )
    ON CONFLICT (id) DO UPDATE
    SET full_name = EXCLUDED.full_name,
        email = EXCLUDED.email,
        updated_at = now();
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;
CREATE TRIGGER on_auth_user_created
    AFTER INSERT ON auth.users
    FOR EACH ROW
    EXECUTE FUNCTION public.handle_new_auth_user();

-- -----------------------------------------------------------------------------
-- 3. FUNCIONES TRANSACCIONALES RPC (Migración 00003 + Acumulación Automática)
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
        RAISE EXCEPTION 'La capacidad del hogar debe ser de al menos 1 persona.';
    END IF;

    SELECT household_id INTO v_existing_household
    FROM public.household_members
    WHERE user_id = v_user_id AND status = 'active'
    FOR UPDATE;

    IF v_existing_household IS NOT NULL THEN
        RAISE EXCEPTION 'Ya perteneces a un hogar activo.';
    END IF;

    INSERT INTO public.households (name, admin_user_id, max_members, status)
    VALUES (trim(p_name), v_user_id, p_max_members, 'active')
    RETURNING id INTO v_new_household_id;

    INSERT INTO public.household_members (household_id, user_id, role, status)
    VALUES (v_new_household_id, v_user_id, 'admin', 'active');

    RETURN v_new_household_id;
END;
$$;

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
        RAISE EXCEPTION 'El hogar ha alcanzado su capacidad máxima.';
    END IF;

    IF p_custom_code IS NOT NULL AND char_length(trim(p_custom_code)) BETWEEN 4 AND 12 THEN
        v_code := upper(trim(p_custom_code));
    ELSE
        v_code := 'FAM' || upper(substring(encode(gen_random_bytes(3), 'hex') from 1 for 3));
    END IF;

    v_code_hash := encode(digest(v_code, 'sha256'), 'hex');

    INSERT INTO public.household_invitations (
        household_id, invitation_code, invitation_code_hash, invited_email, created_by, expires_at, status
    )
    VALUES (
        p_household_id, v_code, v_code_hash, NULLIF(lower(trim(p_invited_email)), ''), v_user_id, v_expires, 'pending'
    )
    RETURNING id INTO v_inv_id;

    RETURN QUERY SELECT v_inv_id, v_code, v_expires;
END;
$$;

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

    IF EXISTS (SELECT 1 FROM public.household_members WHERE user_id = v_user_id AND status = 'active') THEN
        RAISE EXCEPTION 'Ya perteneces a un hogar activo.';
    END IF;

    SELECT * INTO v_invitation
    FROM public.household_invitations
    WHERE (invitation_code_hash = v_code_hash OR upper(invitation_code) = v_clean_code)
      AND status = 'pending'
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'El código de invitación no es válido o ya fue utilizado.';
    END IF;

    IF v_invitation.expires_at < now() THEN
        UPDATE public.household_invitations SET status = 'expired', updated_at = now() WHERE id = v_invitation.id;
        RAISE EXCEPTION 'La invitación ha expirado.';
    END IF;

    SELECT * INTO v_household
    FROM public.households
    WHERE id = v_invitation.household_id AND status = 'active'
    FOR UPDATE;

    SELECT count(*)::INTEGER INTO v_current_members
    FROM public.household_members
    WHERE household_id = v_household.id AND status = 'active';

    IF v_current_members >= v_household.max_members THEN
        RAISE EXCEPTION 'Capacidad máxima alcanzada (% de % personas).', v_current_members, v_household.max_members;
    END IF;

    INSERT INTO public.household_members (household_id, user_id, role, status, joined_at, updated_at)
    VALUES (v_household.id, v_user_id, 'member', 'active', now(), now())
    ON CONFLICT (household_id, user_id) DO UPDATE
    SET role = 'member', status = 'active', joined_at = now(), updated_at = now();

    UPDATE public.household_invitations
    SET status = 'accepted', accepted_by = v_user_id, accepted_at = now(), updated_at = now()
    WHERE id = v_invitation.id;

    RETURN v_household.id;
END;
$$;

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

    UPDATE public.household_members
    SET role = 'member', updated_at = now()
    WHERE household_id = p_household_id AND user_id = v_current_admin AND status = 'active';

    UPDATE public.household_members
    SET role = 'admin', updated_at = now()
    WHERE household_id = p_household_id AND user_id = p_new_admin_user_id AND status = 'active';

    UPDATE public.households
    SET admin_user_id = p_new_admin_user_id, updated_at = now()
    WHERE id = p_household_id;

    RETURN TRUE;
END;
$$;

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
            household_id, catalog_item_id, quantity, unit, lot_number, expiration_date,
            purchase_date, location, observations, status, created_by, updated_by
        )
        VALUES (
            p_household_id, p_catalog_item_id, p_quantity, v_clean_unit, v_clean_lot, p_expiration_date,
            p_purchase_date, NULLIF(trim(p_location), ''), NULLIF(trim(p_observations), ''), 'active', v_user_id, v_user_id
        )
        RETURNING id, quantity INTO v_new_id, v_new_qty;

        RETURN QUERY SELECT v_new_id, v_new_qty, FALSE;
    END IF;
END;
$$;

-- -----------------------------------------------------------------------------
-- 4. POLÍTICAS ROW LEVEL SECURITY (Migración 00004)
-- -----------------------------------------------------------------------------
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.households ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.household_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.household_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.catalog_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.medicine_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "profiles_select_own_or_same_household" ON public.profiles;
CREATE POLICY "profiles_select_own_or_same_household" ON public.profiles FOR SELECT TO authenticated
USING (
    id = auth.uid()
    OR EXISTS (
        SELECT 1 FROM public.household_members hm
        WHERE hm.user_id = public.profiles.id AND hm.status = 'active' AND hm.household_id = public.get_my_active_household_id()
    )
);

DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own" ON public.profiles FOR UPDATE TO authenticated
USING (id = auth.uid()) WITH CHECK (id = auth.uid());

DROP POLICY IF EXISTS "households_select_member_only" ON public.households;
CREATE POLICY "households_select_member_only" ON public.households FOR SELECT TO authenticated
USING (status = 'active' AND id = public.get_my_active_household_id());

DROP POLICY IF EXISTS "household_members_select_same_household" ON public.household_members;
CREATE POLICY "household_members_select_same_household" ON public.household_members FOR SELECT TO authenticated
USING (status = 'active' AND household_id = public.get_my_active_household_id());

DROP POLICY IF EXISTS "catalog_items_select_global" ON public.catalog_items;
CREATE POLICY "catalog_items_select_global" ON public.catalog_items FOR SELECT TO authenticated
USING (is_active = TRUE);

DROP POLICY IF EXISTS "catalog_items_insert_authenticated" ON public.catalog_items;
CREATE POLICY "catalog_items_insert_authenticated" ON public.catalog_items FOR INSERT TO authenticated
WITH CHECK (auth.uid() IS NOT NULL AND is_active = TRUE);

DROP POLICY IF EXISTS "medicine_inventory_select_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_select_household" ON public.medicine_inventory FOR SELECT TO authenticated
USING (household_id = public.get_my_active_household_id());

DROP POLICY IF EXISTS "medicine_inventory_insert_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_insert_household" ON public.medicine_inventory FOR INSERT TO authenticated
WITH CHECK (household_id = public.get_my_active_household_id() AND created_by = auth.uid());

DROP POLICY IF EXISTS "medicine_inventory_update_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_update_household" ON public.medicine_inventory FOR UPDATE TO authenticated
USING (household_id = public.get_my_active_household_id())
WITH CHECK (household_id = public.get_my_active_household_id());

DROP POLICY IF EXISTS "medicine_inventory_delete_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_delete_household" ON public.medicine_inventory FOR DELETE TO authenticated
USING (household_id = public.get_my_active_household_id());

-- -----------------------------------------------------------------------------
-- 5. FUNCIONES DE VENCIMIENTO A 120, 30, 7 Y 0 DÍAS Y CATÁLOGO BASE (Migración 00005)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.bogota_current_date()
RETURNS DATE LANGUAGE sql STABLE AS $$
    SELECT (now() AT TIME ZONE 'America/Bogota')::DATE;
$$;

CREATE OR REPLACE FUNCTION public.compute_expiration_status(p_expiration_date DATE)
RETURNS TEXT LANGUAGE sql STABLE AS $$
    SELECT CASE
        WHEN p_expiration_date IS NULL THEN 'vigente'
        WHEN p_expiration_date < public.bogota_current_date() THEN 'vencido'
        WHEN p_expiration_date = public.bogota_current_date() THEN 'vence_hoy'
        WHEN (p_expiration_date - public.bogota_current_date()) BETWEEN 1 AND 120 THEN 'por_vencer'
        ELSE 'vigente'
    END;
$$;

INSERT INTO public.catalog_items (name, normalized_name, generic_name, category, presentation, concentration, default_unit, requires_expiration, is_active)
VALUES
    ('Acetaminofén', 'acetaminofen', 'Acetaminofén / Paracetamol', 'medication', 'Tabletas', '500 mg', 'Tabletas', TRUE, TRUE),
    ('Ibuprofeno', 'ibuprofeno', 'Ibuprofeno', 'medication', 'Tabletas', '400 mg', 'Tabletas', TRUE, TRUE),
    ('Amoxicilina', 'amoxicilina', 'Amoxicilina trihidrato', 'medication', 'Cápsulas', '500 mg', 'Cápsulas', TRUE, TRUE),
    ('Loratadina', 'loratadina', 'Loratadina', 'medication', 'Tabletas', '10 mg', 'Tabletas', TRUE, TRUE),
    ('Alcohol antiséptico', 'alcohol antiseptico', 'Alcohol etílico al 70%', 'first_aid', 'Solución', '500 ml', 'Frasco', TRUE, TRUE),
    ('Gasas estériles', 'gasas esteriles', 'Gasa quirúrgica estéril', 'first_aid', 'Gasas', '7.5 x 7.5 cm', 'Sobres', TRUE, TRUE)
ON CONFLICT DO NOTHING;
