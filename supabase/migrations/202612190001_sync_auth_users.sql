-- Sinkronkan identitas Supabase Auth ke public.users.
-- Aplikasi mobile mendaftar ke auth.users, sedangkan households.user_id
-- mengarah ke public.users(id). Trigger ini menjaga pasangan record tersedia.

BEGIN;

DO $$
DECLARE
    missing_columns TEXT[];
    unresolved_required_columns TEXT[];
    id_data_type TEXT;
    role_id_needs_default BOOLEAN;
    status_needs_default BOOLEAN;
BEGIN
    IF to_regclass('public.users') IS NULL THEN
        RAISE EXCEPTION
            'Tabel public.users tidak ditemukan. Periksa skema database Sinergi sebelum menerapkan migration ini.';
    END IF;

    SELECT array_agg(required.column_name)
    INTO missing_columns
    FROM (VALUES ('id'), ('name'), ('email'), ('phone')) AS required(column_name)
    WHERE NOT EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'public'
          AND table_name = 'users'
          AND column_name = required.column_name
    );

    IF missing_columns IS NOT NULL THEN
        RAISE EXCEPTION
            'public.users tidak memiliki kolom wajib: %. Sesuaikan migration dengan skema aktual.',
            array_to_string(missing_columns, ', ');
    END IF;

    SELECT data_type
    INTO id_data_type
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'users'
      AND column_name = 'id';

    IF id_data_type <> 'uuid' THEN
        RAISE EXCEPTION
            'public.users.id harus bertipe UUID agar cocok dengan auth.users.id; tipe saat ini: %.',
            id_data_type;
    END IF;

    SELECT column_default IS NULL
    INTO role_id_needs_default
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'users'
      AND column_name = 'role_id';

    IF COALESCE(role_id_needs_default, FALSE) THEN
        -- Mengikuti default role_id = 1 pada model mobile Sinergi.
        ALTER TABLE public.users ALTER COLUMN role_id SET DEFAULT '1';
    END IF;

    SELECT column_default IS NULL
    INTO status_needs_default
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'users'
      AND column_name = 'status';

    IF COALESCE(status_needs_default, FALSE) THEN
        ALTER TABLE public.users ALTER COLUMN status SET DEFAULT 'active';
    END IF;

    -- Hindari backfill/trigger gagal karena kolom NOT NULL lain tanpa default.
    SELECT array_agg(column_name ORDER BY ordinal_position)
    INTO unresolved_required_columns
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = 'users'
      AND is_nullable = 'NO'
      AND column_default IS NULL
      AND is_identity = 'NO'
      AND is_generated = 'NEVER'
      AND column_name NOT IN ('id', 'name', 'email', 'phone');

    IF unresolved_required_columns IS NOT NULL THEN
        RAISE EXCEPTION
            'public.users memiliki kolom wajib tambahan tanpa default: %. Tambahkan default yang benar atau sesuaikan payload trigger sebelum menerapkan migration.',
            array_to_string(unresolved_required_columns, ', ');
    END IF;
END;
$$;

-- Nomor telepon bersifat opsional: registrasi Sinergi saat ini menggunakan email.
-- Unique constraint PostgreSQL mengizinkan banyak NULL, tetapi hanya satu string kosong.
ALTER TABLE public.users ALTER COLUMN phone DROP NOT NULL;
ALTER TABLE public.users ALTER COLUMN phone DROP DEFAULT;
UPDATE public.users
SET phone = NULL
WHERE phone IS NOT NULL
  AND BTRIM(phone) = '';

CREATE OR REPLACE FUNCTION public.sync_auth_user_to_public_users()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
    resolved_name TEXT;
    resolved_email TEXT;
    resolved_phone TEXT;
BEGIN
    resolved_name := COALESCE(
        NULLIF(NEW.raw_user_meta_data ->> 'name', ''),
        NULLIF(NEW.raw_user_meta_data ->> 'full_name', ''),
        'Pengguna'
    );
    resolved_email := NULLIF(NEW.email, '');
    resolved_phone := COALESCE(
        NULLIF(NEW.phone, ''),
        NULLIF(NEW.raw_user_meta_data ->> 'phone', '')
    );

    INSERT INTO public.users AS existing_user (id, name, email, phone)
    VALUES (
        NEW.id,
        resolved_name,
        COALESCE(resolved_email, ''),
        resolved_phone
    )
    ON CONFLICT (id) DO UPDATE
    SET
        name = CASE
            WHEN NULLIF(NEW.raw_user_meta_data ->> 'name', '') IS NOT NULL
              OR NULLIF(NEW.raw_user_meta_data ->> 'full_name', '') IS NOT NULL
            THEN EXCLUDED.name
            ELSE existing_user.name
        END,
        email = COALESCE(NULLIF(EXCLUDED.email, ''), existing_user.email),
        phone = COALESCE(NULLIF(EXCLUDED.phone, ''), NULLIF(existing_user.phone, ''));

    RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.sync_auth_user_to_public_users() FROM PUBLIC;

DROP TRIGGER IF EXISTS on_auth_user_synced_to_public_users ON auth.users;
CREATE TRIGGER on_auth_user_synced_to_public_users
AFTER INSERT OR UPDATE ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.sync_auth_user_to_public_users();

-- Backfill akun Auth yang sudah ada.
-- Pisahkan INSERT dan UPDATE karena alias sumber SELECT (auth_user) tidak
-- tersedia di dalam klausa ON CONFLICT DO UPDATE pada PostgreSQL.
-- INSERT hanya membuat baris yang belum ada; profil lama tidak ditimpa.
INSERT INTO public.users (id, name, email, phone)
SELECT
    auth_user.id,
    COALESCE(
        NULLIF(auth_user.raw_user_meta_data ->> 'name', ''),
        NULLIF(auth_user.raw_user_meta_data ->> 'full_name', ''),
        'Pengguna'
    ),
    COALESCE(auth_user.email, ''),
    COALESCE(
        NULLIF(auth_user.phone, ''),
        NULLIF(auth_user.raw_user_meta_data ->> 'phone', '')
    )
FROM auth.users AS auth_user
ON CONFLICT (id) DO NOTHING;

-- Perbarui data yang memang tersedia dari Auth tanpa menghapus nilai lama
-- ketika metadata/email/nomor telepon Auth kosong.
UPDATE public.users AS existing_user
SET
    name = COALESCE(
        NULLIF(auth_user.raw_user_meta_data ->> 'name', ''),
        NULLIF(auth_user.raw_user_meta_data ->> 'full_name', ''),
        existing_user.name
    ),
    email = COALESCE(NULLIF(auth_user.email, ''), existing_user.email),
    phone = COALESCE(
        NULLIF(auth_user.phone, ''),
        NULLIF(auth_user.raw_user_meta_data ->> 'phone', ''),
        existing_user.phone
    )
FROM auth.users AS auth_user
WHERE existing_user.id = auth_user.id;

COMMIT;
