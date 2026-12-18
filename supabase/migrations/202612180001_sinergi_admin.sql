BEGIN;

-- =========================================================
-- 1. PRIVATE SCHEMA
-- =========================================================

CREATE SCHEMA IF NOT EXISTS private;

REVOKE ALL ON SCHEMA private FROM PUBLIC;

GRANT USAGE ON SCHEMA private TO authenticated;


-- =========================================================
-- 2. ADMIN ROLE TABLE
-- =========================================================

CREATE TABLE IF NOT EXISTS public.kite_user_roles (
    user_id UUID PRIMARY KEY
        REFERENCES auth.users(id)
        ON DELETE CASCADE,

    role TEXT NOT NULL,

    CONSTRAINT kite_user_roles_role_check
    CHECK (
        role IN (
            'viewer',
            'editor',
            'admin'
        )
    )
);

CREATE INDEX IF NOT EXISTS idx_kite_user_roles_role
ON public.kite_user_roles(role);


-- =========================================================
-- 3. PROTECT ADMIN ROLE TABLE
-- =========================================================

ALTER TABLE public.kite_user_roles
ENABLE ROW LEVEL SECURITY;

REVOKE ALL
ON TABLE public.kite_user_roles
FROM anon, authenticated;

GRANT SELECT
ON TABLE public.kite_user_roles
TO authenticated;

DROP POLICY IF EXISTS kite_read_own_role
ON public.kite_user_roles;

CREATE POLICY kite_read_own_role
ON public.kite_user_roles
FOR SELECT
TO authenticated
USING (
    user_id = (SELECT auth.uid())
);


-- =========================================================
-- 4. ADMIN ROLE VALIDATION FUNCTION
-- =========================================================

CREATE OR REPLACE FUNCTION private.kite_has_role(
    allowed_roles TEXT[]
)
RETURNS BOOLEAN

LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = ''

AS $$

    SELECT EXISTS (
        SELECT 1
        FROM public.kite_user_roles
        WHERE user_id = (SELECT auth.uid())
          AND role = ANY(allowed_roles)
    );

$$;

REVOKE ALL
ON FUNCTION private.kite_has_role(TEXT[])
FROM PUBLIC;

GRANT EXECUTE
ON FUNCTION private.kite_has_role(TEXT[])
TO authenticated;


-- =========================================================
-- 5. ADMIN ACCESS TO SINERGI USERS
-- =========================================================

-- Pertahankan tabel users yang sudah ada.

ALTER TABLE public.users
ENABLE ROW LEVEL SECURITY;

GRANT SELECT
ON TABLE public.users
TO authenticated;

DROP POLICY IF EXISTS kite_admin_read_users
ON public.users;

CREATE POLICY kite_admin_read_users
ON public.users
FOR SELECT
TO authenticated
USING (
    private.kite_has_role(
        ARRAY[
            'viewer',
            'editor',
            'admin'
        ]
    )
);


-- =========================================================
-- 6. ADMIN ACCESS TO HOUSEHOLDS
-- =========================================================

ALTER TABLE public.households
ENABLE ROW LEVEL SECURITY;

GRANT SELECT
ON TABLE public.households
TO authenticated;

DROP POLICY IF EXISTS kite_admin_read_households
ON public.households;

CREATE POLICY kite_admin_read_households
ON public.households
FOR SELECT
TO authenticated
USING (
    private.kite_has_role(
        ARRAY[
            'viewer',
            'editor',
            'admin'
        ]
    )
);


-- =========================================================
-- 7. ADMIN ACTIVITY LOG
-- =========================================================

CREATE TABLE IF NOT EXISTS public.admin_activity_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),

    actor_id UUID NULL
        REFERENCES auth.users(id)
        ON DELETE SET NULL,

    target_user_id UUID NULL
        REFERENCES auth.users(id)
        ON DELETE SET NULL,

    action TEXT NOT NULL,

    details JSONB NOT NULL DEFAULT '{}'::JSONB,

    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_admin_logs_actor
ON public.admin_activity_logs(actor_id);

CREATE INDEX IF NOT EXISTS idx_admin_logs_target
ON public.admin_activity_logs(target_user_id);

CREATE INDEX IF NOT EXISTS idx_admin_logs_created
ON public.admin_activity_logs(created_at DESC);


-- =========================================================
-- 8. PROTECT ACTIVITY LOGS
-- =========================================================

ALTER TABLE public.admin_activity_logs
ENABLE ROW LEVEL SECURITY;

REVOKE ALL
ON TABLE public.admin_activity_logs
FROM anon, authenticated;

GRANT ALL
ON TABLE public.admin_activity_logs
TO service_role;


COMMIT;