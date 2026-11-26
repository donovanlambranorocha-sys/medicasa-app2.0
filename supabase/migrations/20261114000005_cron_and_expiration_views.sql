-- =============================================================================
-- MEDICASA v1.1 - MIGRACIÓN 00005: CÁLCULO DINÁMICO DE VENCIMIENTOS (120, 30, 7, 0 DÍAS),
-- VISTAS DEL DASHBOARD, CATÁLOGO SEMILLA OFICIAL Y CRON DIARIO
-- Cumple con Secciones 6.1, 6.2, 7.3, 11.3, 20 y 22 del Expediente Técnico v1.1
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. FUNCIÓN DE FECHA ACTUAL EN ZONA HORARIA America/Bogota (Sección 6.1 y 20)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.bogota_current_date()
RETURNS DATE
LANGUAGE sql
STABLE
AS $$
    SELECT (now() AT TIME ZONE 'America/Bogota')::DATE;
$$;

-- -----------------------------------------------------------------------------
-- 2. FUNCIÓN DE CLASIFICACIÓN DINÁMICA DE VENCIMIENTO (Sección 6.2 y 20)
-- Regla v1.1:
-- - 'vigente': faltan > 120 días (o no requiere vencimiento)
-- - 'por_vencer': faltan entre 1 y 120 días
-- - 'vence_hoy': faltan 0 días (expiration_date = bogota_current_date())
-- - 'vencido': la fecha ya pasó (< 0 días)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.compute_expiration_status(p_expiration_date DATE)
RETURNS TEXT
LANGUAGE sql
STABLE
AS $$
    SELECT CASE
        WHEN p_expiration_date IS NULL THEN 'vigente'
        WHEN p_expiration_date < public.bogota_current_date() THEN 'vencido'
        WHEN p_expiration_date = public.bogota_current_date() THEN 'vence_hoy'
        WHEN (p_expiration_date - public.bogota_current_date()) BETWEEN 1 AND 120 THEN 'por_vencer'
        ELSE 'vigente'
    END;
$$;

CREATE OR REPLACE FUNCTION public.compute_days_until_expiration(p_expiration_date DATE)
RETURNS INTEGER
LANGUAGE sql
STABLE
AS $$
    SELECT CASE
        WHEN p_expiration_date IS NULL THEN NULL
        ELSE (p_expiration_date - public.bogota_current_date())::INTEGER
    END;
$$;

-- -----------------------------------------------------------------------------
-- 3. FUNCIÓN GENERADORA DE MENSAJES OFICIALES DE ALERTA (Sección 7.3 y 20)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.build_expiration_alert_message(
    p_product_name TEXT,
    p_milestone_days INTEGER
)
RETURNS TEXT
LANGUAGE sql
IMMUTABLE
AS $$
    SELECT CASE p_milestone_days
        WHEN 120 THEN format('MEDICASA: %s vencerá dentro de 120 días. Revisa el inventario de tu hogar.', p_product_name)
        WHEN 30  THEN format('MEDICASA: %s está próximo a vencer. Faltan 30 días.', p_product_name)
        WHEN 7   THEN format('MEDICASA: Atención. %s vencerá dentro de 7 días.', p_product_name)
        WHEN 0   THEN format('MEDICASA: %s vence hoy. Verifica su estado y evita utilizar productos vencidos.', p_product_name)
        ELSE format('MEDICASA: Revisión de vencimiento para %s.', p_product_name)
    END;
$$;

-- -----------------------------------------------------------------------------
-- 4. VISTA DINÁMICA DE INVENTARIO CON CLASIFICACIÓN EN TIEMPO REAL
-- -----------------------------------------------------------------------------
CREATE OR REPLACE VIEW public.v_household_inventory_status
WITH (security_invoker = true)
AS
SELECT
    mi.id,
    mi.household_id,
    mi.catalog_item_id,
    ci.name AS product_name,
    ci.generic_name,
    ci.category,
    ci.presentation,
    ci.concentration,
    mi.quantity,
    mi.unit,
    mi.lot_number,
    mi.expiration_date,
    mi.purchase_date,
    mi.location,
    mi.observations,
    mi.status,
    public.compute_days_until_expiration(mi.expiration_date) AS days_remaining,
    public.compute_expiration_status(mi.expiration_date) AS expiration_status,
    mi.created_by,
    mi.updated_by,
    mi.created_at,
    mi.updated_at
FROM public.medicine_inventory mi
JOIN public.catalog_items ci ON ci.id = mi.catalog_item_id
WHERE mi.status = 'active';

-- -----------------------------------------------------------------------------
-- 5. FUNCIÓN RPC PARA INDICADORES DEL DASHBOARD (Sección 11.3)
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_household_dashboard_summary(p_household_id UUID)
RETURNS JSONB
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_result JSONB;
BEGIN
    IF p_household_id IS DISTINCT FROM public.get_my_active_household_id() THEN
        RAISE EXCEPTION 'Acceso denegado a indicadores de otro hogar.';
    END IF;

    SELECT jsonb_build_object(
        'total_products', count(*),
        'total_medications', count(*) FILTER (WHERE category = 'medication'),
        'total_first_aid', count(*) FILTER (WHERE category = 'first_aid'),
        'vigentes', count(*) FILTER (WHERE expiration_status = 'vigente'),
        'por_vencer', count(*) FILTER (WHERE expiration_status IN ('por_vencer', 'vence_hoy')),
        'vence_hoy', count(*) FILTER (WHERE expiration_status = 'vence_hoy'),
        'vencidos', count(*) FILTER (WHERE expiration_status = 'vencido')
    )
    INTO v_result
    FROM public.v_household_inventory_status
    WHERE household_id = p_household_id;

    RETURN COALESCE(v_result, jsonb_build_object(
        'total_products', 0,
        'total_medications', 0,
        'total_first_aid', 0,
        'vigentes', 0,
        'por_vencer', 0,
        'vence_hoy', 0,
        'vencidos', 0
    ));
END;
$$;

-- -----------------------------------------------------------------------------
-- 6. FUNCIÓN IDENTIFICADORA DE HITOS DIARIOS PARA EDGE FUNCTION / CRON
-- Respeta Sección 6.3 (no alertas históricas en registros tardíos) e idempotencia
-- -----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.get_due_expiration_milestones()
RETURNS TABLE (
    inventory_id UUID,
    household_id UUID,
    product_display_name TEXT,
    expiration_date DATE,
    milestone_days INTEGER,
    notification_type TEXT,
    message_body TEXT,
    recipient_user_id UUID,
    device_token_id UUID,
    fcm_token TEXT,
    platform TEXT,
    notifications_enabled BOOLEAN,
    idempotency_key TEXT
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
    WITH active_lots AS (
        SELECT
            mi.id AS inventory_id,
            mi.household_id,
            trim(ci.name || COALESCE(' ' || ci.concentration, '')) AS product_display_name,
            mi.expiration_date,
            (mi.expiration_date - public.bogota_current_date())::INTEGER AS days_left
        FROM public.medicine_inventory mi
        JOIN public.catalog_items ci ON ci.id = mi.catalog_item_id
        JOIN public.households h ON h.id = mi.household_id
        WHERE mi.status = 'active'
          AND h.status = 'active'
          AND mi.expiration_date IS NOT NULL
          AND (mi.expiration_date - public.bogota_current_date())::INTEGER IN (120, 30, 7, 0)
    )
    SELECT
        al.inventory_id,
        al.household_id,
        al.product_display_name,
        al.expiration_date,
        al.days_left AS milestone_days,
        'expiration_' || al.days_left::TEXT AS notification_type,
        public.build_expiration_alert_message(al.product_display_name, al.days_left) AS message_body,
        hm.user_id AS recipient_user_id,
        dt.id AS device_token_id,
        dt.token AS fcm_token,
        dt.platform,
        p.notifications_enabled,
        format('%s:%s:%s:%s', al.inventory_id, al.expiration_date, al.days_left, hm.user_id) AS idempotency_key
    FROM active_lots al
    JOIN public.household_members hm
        ON hm.household_id = al.household_id AND hm.status = 'active'
    JOIN public.profiles p
        ON p.id = hm.user_id AND p.account_status = 'active'
    LEFT JOIN public.device_tokens dt
        ON dt.user_id = hm.user_id AND dt.is_active = TRUE
    WHERE NOT EXISTS (
        SELECT 1
        FROM public.notification_logs nl
        WHERE nl.idempotency_key = format('%s:%s:%s:%s', al.inventory_id, al.expiration_date, al.days_left, hm.user_id)
          AND nl.delivery_status IN ('sent', 'skipped_no_permission')
    );
$$;

-- -----------------------------------------------------------------------------
-- 7. CATÁLOGO GLOBAL INICIAL BASE (Medicamentos y Botiquín comunes)
-- -----------------------------------------------------------------------------
INSERT INTO public.catalog_items (name, normalized_name, generic_name, category, presentation, concentration, default_unit, requires_expiration, is_active)
VALUES
    ('Acetaminofén', 'acetaminofen', 'Acetaminofén / Paracetamol', 'medication', 'Tabletas', '500 mg', 'Tabletas', TRUE, TRUE),
    ('Ibuprofeno', 'ibuprofeno', 'Ibuprofeno', 'medication', 'Tabletas', '400 mg', 'Tabletas', TRUE, TRUE),
    ('Amoxicilina', 'amoxicilina', 'Amoxicilina trihidrato', 'medication', 'Cápsulas', '500 mg', 'Cápsulas', TRUE, TRUE),
    ('Loratadina', 'loratadina', 'Loratadina', 'medication', 'Tabletas', '10 mg', 'Tabletas', TRUE, TRUE),
    ('Omeprazol', 'omeprazol', 'Omeprazol', 'medication', 'Cápsulas', '20 mg', 'Cápsulas', TRUE, TRUE),
    ('Suero Oral', 'suero oral', 'Sales de rehidratación oral', 'medication', 'Solución', '75 mEq/L', 'Sobres', TRUE, TRUE),
    ('Alcohol antiséptico', 'alcohol antiseptico', 'Alcohol etílico al 70%', 'first_aid', 'Solución', '70%', 'Frasco', TRUE, TRUE),
    ('Gasas estériles', 'gasas esteriles', 'Gasa quirúrgica estéril', 'first_aid', 'Gasas', '7.5 x 7.5 cm', 'Sobres', TRUE, TRUE),
    ('Venda elástica', 'venda elastica', 'Venda elástica médica', 'first_aid', 'Vendas', '4 pulgadas', 'Unidades', FALSE, TRUE),
    ('Algodón laminado', 'algodon laminado', 'Algodón hidrófilo', 'first_aid', 'Algodón', '50 g', 'Paquetes', FALSE, TRUE),
    ('Esparadrapo hipoalergénico', 'esparadrapo hipoalergenico', 'Cinta adhesiva médica', 'first_aid', 'Esparadrapo', '2.5 cm x 5 m', 'Rollos', TRUE, TRUE),
    ('Guantes de nitrilo', 'guantes de nitrilo', 'Guantes de examen sin polvo', 'first_aid', 'Guantes', 'Talla M', 'Pares', TRUE, TRUE)
ON CONFLICT DO NOTHING;
