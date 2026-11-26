-- =============================================================================
-- MEDICASA v1.1 - MIGRACIÓN 00002: RESTRICCIONES, ÍNDICES, NORMALIZACIÓN Y TRIGGERS
-- Cumple con Secciones 5.3, 6.4, 9.1 del Expediente Técnico v1.1
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. ÍNDICES ÚNICOS DE INTEGRIDAD DE NEGOCIO (Sección 9.1)
-- -----------------------------------------------------------------------------

-- Cada usuario puede pertenecer como máximo a un único hogar activo (CP06)
CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_active_household_per_user
    ON public.household_members (user_id)
    WHERE status = 'active';

-- Un único administrador activo por hogar (CP07)
CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_active_admin_per_household
    ON public.household_members (household_id)
    WHERE role = 'admin' AND status = 'active';

-- Un código de invitación pendiente no puede repetirse
CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_pending_invitation_code
    ON public.household_invitations (upper(trim(invitation_code)))
    WHERE status = 'pending';

-- -----------------------------------------------------------------------------
-- 2. NORMALIZACIÓN DE CATÁLOGO Y CONTROL DE DUPLICADOS (Sección 5.3)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.normalize_catalog_text(p_input TEXT)
RETURNS TEXT
LANGUAGE plpgsql
IMMUTABLE
AS $$
BEGIN
    IF p_input IS NULL THEN
        RETURN '';
    END IF;
    -- Normaliza: sin tildes, minúsculas, sin espacios iniciales/finales, colapsa espacios repetidos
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

-- Índice único que diferencia por nombre normalizado, presentación y concentración
CREATE UNIQUE INDEX IF NOT EXISTS idx_unique_catalog_item_identity
    ON public.catalog_items (
        normalized_name,
        public.normalize_catalog_text(presentation),
        public.normalize_catalog_text(coalesce(concentration, ''))
    )
    WHERE is_active = TRUE;

CREATE INDEX IF NOT EXISTS idx_catalog_items_search
    ON public.catalog_items (normalized_name text_pattern_ops);

-- -----------------------------------------------------------------------------
-- 3. VALIDACIÓN DE INVENTARIO, RECÁLCULO DE ALERTAS Y AUDITORÍA (Sección 6.4 y 9)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.trg_fn_validate_and_handle_inventory()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_requires_exp BOOLEAN;
BEGIN
    -- Validar si el producto del catálogo requiere fecha de vencimiento
    SELECT requires_expiration INTO v_requires_exp
    FROM public.catalog_items
    WHERE id = NEW.catalog_item_id;

    IF v_requires_exp IS TRUE AND NEW.expiration_date IS NULL THEN
        RAISE EXCEPTION 'El producto seleccionado requiere fecha de vencimiento obligatoria.';
    END IF;

    NEW.updated_at := now();

    -- En UPDATE: si cambia la fecha de vencimiento o se elimina/inactiva el lote (Sección 6.4 / CP18 / CP19)
    IF TG_OP = 'UPDATE' THEN
        IF OLD.expiration_date IS DISTINCT FROM NEW.expiration_date THEN
            -- Invalidar alertas futuras pendientes; conservar historial de alertas ya enviadas ('sent')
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

-- Trigger de auditoría automática en medicine_inventory
CREATE OR REPLACE FUNCTION public.trg_fn_audit_medicine_inventory()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
    IF TG_OP = 'INSERT' THEN
        INSERT INTO public.audit_logs (household_id, user_id, table_name, operation, record_id, old_values, new_values)
        VALUES (NEW.household_id, COALESCE(auth.uid(), NEW.created_by), 'medicine_inventory', 'INSERT', NEW.id, NULL, to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'UPDATE' THEN
        INSERT INTO public.audit_logs (household_id, user_id, table_name, operation, record_id, old_values, new_values)
        VALUES (NEW.household_id, COALESCE(auth.uid(), NEW.updated_by), 'medicine_inventory', 'UPDATE', NEW.id, to_jsonb(OLD), to_jsonb(NEW));
        RETURN NEW;
    ELSIF TG_OP = 'DELETE' THEN
        INSERT INTO public.audit_logs (household_id, user_id, table_name, operation, record_id, old_values, new_values)
        VALUES (OLD.household_id, auth.uid(), 'medicine_inventory', 'DELETE', OLD.id, to_jsonb(OLD), NULL);
        RETURN OLD;
    END IF;
    RETURN NULL;
END;
$$;

DROP TRIGGER IF EXISTS trg_audit_medicine_inventory ON public.medicine_inventory;
CREATE TRIGGER trg_audit_medicine_inventory
    AFTER INSERT OR UPDATE OR DELETE ON public.medicine_inventory
    FOR EACH ROW
    EXECUTE FUNCTION public.trg_fn_audit_medicine_inventory();

-- -----------------------------------------------------------------------------
-- 4. SINCRONIZACIÓN AUTOMÁTICA DE PERFIL AL REGISTRARSE EN SUPABASE AUTH
-- -----------------------------------------------------------------------------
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
