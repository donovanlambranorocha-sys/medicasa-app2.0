-- =============================================================================
-- MEDICASA v1.1 - MIGRACIÓN 00001: ESQUEMA INICIAL DE BASE DE DATOS
-- Fuente de verdad: PostgreSQL (Supabase)
-- Cumple con Sección 9 del Expediente Técnico v1.1
-- =============================================================================

CREATE EXTENSION IF NOT EXISTS "pgcrypto";
CREATE EXTENSION IF NOT EXISTS "unaccent";

-- -----------------------------------------------------------------------------
-- 1. TABLA: profiles (Usuarios sincronizados con auth.users)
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

COMMENT ON TABLE public.profiles IS 'Perfiles de usuario administrados junto a Supabase Auth.';

-- -----------------------------------------------------------------------------
-- 2. TABLA: households (Hogares)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.households (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    name TEXT NOT NULL CHECK (char_length(trim(name)) BETWEEN 2 AND 80),
    admin_user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
    max_members INTEGER NOT NULL DEFAULT 5 CHECK (max_members >= 1 AND max_members <= 50),
    status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'deleted')),
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.households IS 'Hogares creados por usuarios. La capacidad (max_members) incluye al administrador.';

-- -----------------------------------------------------------------------------
-- 3. TABLA: household_members (Integrantes de cada hogar)
-- -----------------------------------------------------------------------------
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

COMMENT ON TABLE public.household_members IS 'Relación entre usuarios y hogares. Un usuario solo puede pertenecer a un hogar activo.';

-- -----------------------------------------------------------------------------
-- 4. TABLA: household_invitations (Invitaciones mediante código o enlace)
-- -----------------------------------------------------------------------------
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

COMMENT ON TABLE public.household_invitations IS 'Invitaciones con código único y expiración para unirse a un hogar.';

-- -----------------------------------------------------------------------------
-- 5. TABLA: catalog_items (Catálogo global compartido entre todos los hogares)
-- -----------------------------------------------------------------------------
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

COMMENT ON TABLE public.catalog_items IS 'Catálogo global compartido de medicamentos y productos de botiquín.';

-- -----------------------------------------------------------------------------
-- 6. TABLA: medicine_inventory (Inventario de lotes por hogar)
-- -----------------------------------------------------------------------------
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

COMMENT ON TABLE public.medicine_inventory IS 'Inventario del hogar por lote. No agrupa automáticamente lotes con distinto vencimiento.';

-- -----------------------------------------------------------------------------
-- 7. TABLA: device_tokens (Tokens FCM por dispositivo y usuario)
-- -----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.device_tokens (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
    token TEXT NOT NULL UNIQUE,
    platform TEXT NOT NULL CHECK (platform IN ('android', 'ios', 'web')),
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.device_tokens IS 'Tokens FCM autorizados para recibir notificaciones push en los dispositivos de cada integrante.';

-- -----------------------------------------------------------------------------
-- 8. TABLA: notification_logs (Historial y control de idempotencia de alertas)
-- Hitos aprobados en v1.1: 120, 30, 7 y 0 días.
-- -----------------------------------------------------------------------------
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
        delivery_status IN (
            'pending',
            'sent',
            'failed',
            'cancelled_by_edit',
            'cancelled_by_delete',
            'skipped_no_permission'
        )
    ),
    message_body TEXT NOT NULL,
    error_message TEXT NULL,
    idempotency_key TEXT NOT NULL UNIQUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

COMMENT ON TABLE public.notification_logs IS 'Historial de alertas de vencimiento (120, 30, 7 y 0 días) con clave de idempotencia.';

-- -----------------------------------------------------------------------------
-- 9. TABLA: audit_logs (Auditoría de operaciones sobre inventario y hogar)
-- Cumple con Sección 9, página 13 del Expediente Técnico
-- -----------------------------------------------------------------------------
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

COMMENT ON TABLE public.audit_logs IS 'Registro de auditoría de usuario, operación, registro afectado, fecha y valores anteriores/nuevos.';
