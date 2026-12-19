BEGIN;

-- Role admin terpisah dari metadata user yang bisa diubah oleh client.
CREATE TABLE IF NOT EXISTS public.sinergi_user_roles (
    user_id UUID PRIMARY KEY
        REFERENCES auth.users(id)
        ON DELETE CASCADE,
    role TEXT NOT NULL,
    CONSTRAINT sinergi_user_roles_role_check
        CHECK (role IN ('viewer', 'editor', 'admin'))
);

CREATE INDEX IF NOT EXISTS idx_sinergi_user_roles_role
    ON public.sinergi_user_roles(role);

ALTER TABLE public.sinergi_user_roles ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.sinergi_user_roles FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.sinergi_user_roles TO authenticated;
GRANT SELECT ON TABLE public.sinergi_user_roles TO service_role;

DROP POLICY IF EXISTS sinergi_read_own_role ON public.sinergi_user_roles;
CREATE POLICY sinergi_read_own_role
    ON public.sinergi_user_roles
    FOR SELECT
    TO authenticated
    USING (user_id = (SELECT auth.uid()));

-- Audit log hanya dapat ditulis oleh backend tepercaya.
CREATE TABLE IF NOT EXISTS public.admin_activity_logs (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    actor_id UUID NULL REFERENCES auth.users(id) ON DELETE SET NULL,
    target_user_id UUID NULL REFERENCES auth.users(id) ON DELETE SET NULL,
    action TEXT NOT NULL,
    details JSONB NOT NULL DEFAULT '{}'::JSONB,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_admin_logs_actor
<<<<<<< HEAD
    ON public.admin_activity_logs(actor_id);
CREATE INDEX IF NOT EXISTS idx_admin_logs_target
    ON public.admin_activity_logs(target_user_id);
CREATE INDEX IF NOT EXISTS idx_admin_logs_created
    ON public.admin_activity_logs(created_at DESC);

ALTER TABLE public.admin_activity_logs ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.admin_activity_logs FROM PUBLIC, anon, authenticated;
GRANT INSERT ON TABLE public.admin_activity_logs TO service_role;

COMMIT;
=======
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
>>>>>>> cf30c6ca483b576f8db76b50a1d2af7f0a77fcd8
