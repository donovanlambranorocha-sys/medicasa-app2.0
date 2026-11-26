-- =============================================================================
-- MEDICASA v1.1 - MIGRACIÓN 00004: POLÍTICAS ROW LEVEL SECURITY (RLS) RESTRICTIVAS
-- Cumple con Sección 10 del Expediente Técnico v1.1 (CP12, CP13)
-- =============================================================================

-- Habilitar RLS en todas las tablas del dominio
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.households ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.household_members ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.household_invitations ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.catalog_items ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.medicine_inventory ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.device_tokens ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notification_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;

-- Forzar RLS incluso para propietarios de tablas (salvo bypass explícito service_role)
ALTER TABLE public.profiles FORCE ROW LEVEL SECURITY;
ALTER TABLE public.households FORCE ROW LEVEL SECURITY;
ALTER TABLE public.household_members FORCE ROW LEVEL SECURITY;
ALTER TABLE public.household_invitations FORCE ROW LEVEL SECURITY;
ALTER TABLE public.catalog_items FORCE ROW LEVEL SECURITY;
ALTER TABLE public.medicine_inventory FORCE ROW LEVEL SECURITY;
ALTER TABLE public.device_tokens FORCE ROW LEVEL SECURITY;
ALTER TABLE public.notification_logs FORCE ROW LEVEL SECURITY;
ALTER TABLE public.audit_logs FORCE ROW LEVEL SECURITY;

-- -----------------------------------------------------------------------------
-- 1. POLÍTICAS PARA profiles
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "profiles_select_own_or_same_household" ON public.profiles;
CREATE POLICY "profiles_select_own_or_same_household"
    ON public.profiles
    FOR SELECT
    TO authenticated
    USING (
        id = auth.uid()
        OR EXISTS (
            SELECT 1
            FROM public.household_members hm
            WHERE hm.user_id = public.profiles.id
              AND hm.status = 'active'
              AND hm.household_id = public.get_my_active_household_id()
        )
    );

DROP POLICY IF EXISTS "profiles_update_own" ON public.profiles;
CREATE POLICY "profiles_update_own"
    ON public.profiles
    FOR UPDATE
    TO authenticated
    USING (id = auth.uid())
    WITH CHECK (id = auth.uid());

-- -----------------------------------------------------------------------------
-- 2. POLÍTICAS PARA households (Solo consulta hogares a los que pertenece - CP13)
-- Creación, edición, transferencia y eliminación mediante RPCs transaccionales
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "households_select_member_only" ON public.households;
CREATE POLICY "households_select_member_only"
    ON public.households
    FOR SELECT
    TO authenticated
    USING (
        status = 'active'
        AND id = public.get_my_active_household_id()
    );

DROP POLICY IF EXISTS "households_update_admin_only" ON public.households;
CREATE POLICY "households_update_admin_only"
    ON public.households
    FOR UPDATE
    TO authenticated
    USING (public.is_household_admin(id))
    WITH CHECK (public.is_household_admin(id));

-- -----------------------------------------------------------------------------
-- 3. POLÍTICAS PARA household_members
-- Roles y pertenencia NO se modifican libremente desde Flutter (Sección 10)
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "household_members_select_same_household" ON public.household_members;
CREATE POLICY "household_members_select_same_household"
    ON public.household_members
    FOR SELECT
    TO authenticated
    USING (
        status = 'active'
        AND household_id = public.get_my_active_household_id()
    );

-- No se crean políticas INSERT/UPDATE/DELETE directas para authenticated en household_members;
-- toda operación pasa por create_household_with_admin, accept_household_invitation,
-- transfer_household_admin y remove_household_member.

-- -----------------------------------------------------------------------------
-- 4. POLÍTICAS PARA household_invitations
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "household_invitations_select_admin" ON public.household_invitations;
CREATE POLICY "household_invitations_select_admin"
    ON public.household_invitations
    FOR SELECT
    TO authenticated
    USING (public.is_household_admin(household_id));

DROP POLICY IF EXISTS "household_invitations_update_admin_revoke" ON public.household_invitations;
CREATE POLICY "household_invitations_update_admin_revoke"
    ON public.household_invitations
    FOR UPDATE
    TO authenticated
    USING (public.is_household_admin(household_id))
    WITH CHECK (public.is_household_admin(household_id));

-- -----------------------------------------------------------------------------
-- 5. POLÍTICAS PARA catalog_items (Catálogo global compartido - Sección 5)
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "catalog_items_select_global" ON public.catalog_items;
CREATE POLICY "catalog_items_select_global"
    ON public.catalog_items
    FOR SELECT
    TO authenticated
    USING (is_active = TRUE);

DROP POLICY IF EXISTS "catalog_items_insert_authenticated" ON public.catalog_items;
CREATE POLICY "catalog_items_insert_authenticated"
    ON public.catalog_items
    FOR INSERT
    TO authenticated
    WITH CHECK (
        auth.uid() IS NOT NULL
        AND (created_by IS NULL OR created_by = auth.uid())
        AND is_active = TRUE
    );

-- -----------------------------------------------------------------------------
-- 6. POLÍTICAS PARA medicine_inventory (Inventario aislado por hogar - CP12, CP13)
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "medicine_inventory_select_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_select_household"
    ON public.medicine_inventory
    FOR SELECT
    TO authenticated
    USING (household_id = public.get_my_active_household_id());

DROP POLICY IF EXISTS "medicine_inventory_insert_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_insert_household"
    ON public.medicine_inventory
    FOR INSERT
    TO authenticated
    WITH CHECK (
        household_id = public.get_my_active_household_id()
        AND created_by = auth.uid()
        AND updated_by = auth.uid()
    );

DROP POLICY IF EXISTS "medicine_inventory_update_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_update_household"
    ON public.medicine_inventory
    FOR UPDATE
    TO authenticated
    USING (household_id = public.get_my_active_household_id())
    WITH CHECK (
        household_id = public.get_my_active_household_id()
        AND updated_by = auth.uid()
    );

DROP POLICY IF EXISTS "medicine_inventory_delete_household" ON public.medicine_inventory;
CREATE POLICY "medicine_inventory_delete_household"
    ON public.medicine_inventory
    FOR DELETE
    TO authenticated
    USING (household_id = public.get_my_active_household_id());

-- -----------------------------------------------------------------------------
-- 7. POLÍTICAS PARA device_tokens
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "device_tokens_manage_own" ON public.device_tokens;
CREATE POLICY "device_tokens_manage_own"
    ON public.device_tokens
    FOR ALL
    TO authenticated
    USING (user_id = auth.uid())
    WITH CHECK (user_id = auth.uid());

-- -----------------------------------------------------------------------------
-- 8. POLÍTICAS PARA notification_logs y audit_logs
-- -----------------------------------------------------------------------------
DROP POLICY IF EXISTS "notification_logs_select_household" ON public.notification_logs;
CREATE POLICY "notification_logs_select_household"
    ON public.notification_logs
    FOR SELECT
    TO authenticated
    USING (
        household_id = public.get_my_active_household_id()
        OR recipient_user_id = auth.uid()
    );

DROP POLICY IF EXISTS "audit_logs_select_household" ON public.audit_logs;
CREATE POLICY "audit_logs_select_household"
    ON public.audit_logs
    FOR SELECT
    TO authenticated
    USING (household_id = public.get_my_active_household_id());
