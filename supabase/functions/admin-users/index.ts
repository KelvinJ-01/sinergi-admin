import { createClient, type SupabaseClient, type User } from 'npm:@supabase/supabase-js@2';

type JsonObject = Record<string, unknown>;

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers': 'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
  'Content-Type': 'application/json',
};

const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

function jsonResponse(body: JsonObject, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: corsHeaders,
  });
}

function requiredEnvironment(name: string): string {
  const value = Deno.env.get(name);
  if (!value) throw new Error(`Required Supabase environment variable is unavailable: ${name}`);
  return value;
}

function getPublishableKey(): string {
  const legacyKey = Deno.env.get('SUPABASE_ANON_KEY');
  if (legacyKey) return legacyKey;

  const encoded = requiredEnvironment('SUPABASE_PUBLISHABLE_KEYS');
  const keys = JSON.parse(encoded) as Record<string, string>;
  const key = keys.default;
  if (!key) throw new Error('Default Supabase publishable key is unavailable.');
  return key;
}

function requireUserId(value: unknown): string {
  if (typeof value !== 'string' || !uuidPattern.test(value)) {
    throw new Error('ID pengguna tidak valid.');
  }
  return value;
}

function mapAuthUser(user: User): JsonObject {
  const metadata = user.user_metadata ?? {};
  return {
    id: user.id,
    name: metadata.name ?? metadata.full_name ?? '',
    email: user.email ?? '',
    phone: user.phone ?? metadata.phone ?? '',
    created_at: user.created_at,
    last_sign_in_at: user.last_sign_in_at,
    email_confirmed_at: user.email_confirmed_at,
    banned_until: user.banned_until,
  };
}

async function writeAudit(
  adminClient: SupabaseClient,
  actorId: string,
  targetUserId: string,
  action: string,
  details: JsonObject = {},
): Promise<void> {
  const { error } = await adminClient.from('admin_activity_logs').insert({
    actor_id: actorId,
    target_user_id: targetUserId,
    action,
    details,
  });

  if (error) {
    // The user operation has already succeeded. Keep the action result intact,
    // but leave a server-side trace so audit persistence can be investigated.
    console.error('Unable to persist admin activity log:', error.message);
  }
}

Deno.serve(async (request: Request) => {
  if (request.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (request.method !== 'POST') {
    return jsonResponse({ error: 'Method not allowed.' }, 405);
  }

  try {
    const authorization = request.headers.get('Authorization');
    if (!authorization?.startsWith('Bearer ')) {
      return jsonResponse({ error: 'Authentication required.' }, 401);
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL');
    if (!supabaseUrl) throw new Error('SUPABASE_URL is unavailable.');

    const publishableKey = getPublishableKey();
    // Supabase injects this legacy JWT server key into Edge Functions.
    // Never expose it to Flutter, browser code, or client-side configuration.
    const serviceRoleKey = requiredEnvironment('SUPABASE_SERVICE_ROLE_KEY');

    // Validate the caller's JWT with the publishable client. The privileged
    // client is used only by this server function to read the role and execute
    // the allowlisted admin actions after the role has been verified.
    const authClient = createClient(supabaseUrl, publishableKey, {
      auth: { autoRefreshToken: false, persistSession: false },
      global: { headers: { Authorization: authorization } },
    });
    const { data: authData, error: authError } = await authClient.auth.getUser();
    if (authError || !authData.user) {
      return jsonResponse({ error: 'Sesi login tidak valid atau telah berakhir.' }, 401);
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });

    const { data: roleRow, error: roleError } = await adminClient
      .from('sinergi_user_roles')
      .select('role')
      .eq('user_id', authData.user.id)
      .maybeSingle();

    if (roleError) {
      console.error('Unable to read administrator role:', roleError.message);
      return jsonResponse({ error: 'Role administrator tidak dapat diverifikasi.' }, 500);
    }
    if (roleRow?.role !== 'admin') {
      return jsonResponse({ error: 'Akses hanya diberikan kepada administrator.' }, 403);
    }

    const body = await request.json() as JsonObject;
    const action = body.action;

    if (action === 'list') {
      const users: User[] = [];
      const perPage = 1000;
      const maxPages = 10;
      let reachedEnd = false;

      for (let page = 1; page <= maxPages; page += 1) {
        const { data, error } = await adminClient.auth.admin.listUsers({ page, perPage });
        if (error) {
          console.error('Unable to list Auth users:', error.message);
          return jsonResponse({ error: 'Daftar pengguna gagal dimuat.' }, 502);
        }

        const pageUsers = data.users ?? [];
        users.push(...pageUsers);
        if (pageUsers.length < perPage) {
          reachedEnd = true;
          break;
        }
      }

      users.sort((first, second) =>
        new Date(second.created_at).getTime() - new Date(first.created_at).getTime()
      );

      return jsonResponse({
        users: users.map(mapAuthUser),
        total: users.length,
        truncated: !reachedEnd,
      });
    }

    if (action === 'update_name') {
      const userId = requireUserId(body.user_id);
      const name = typeof body.name === 'string' ? body.name.trim() : '';
      if (name.length < 2 || name.length > 80) {
        return jsonResponse({ error: 'Nama harus terdiri dari 2 sampai 80 karakter.' }, 400);
      }

      const { data: current, error: getError } = await adminClient.auth.admin.getUserById(userId);
      if (getError || !current.user) {
        return jsonResponse({ error: 'Pengguna tidak ditemukan.' }, 404);
      }

      const existingMetadata = current.user.user_metadata ?? {};
      const { error } = await adminClient.auth.admin.updateUserById(userId, {
        user_metadata: {
          ...existingMetadata,
          name,
          full_name: name,
        },
      });
      if (error) {
        console.error('Unable to update user name:', error.message);
        return jsonResponse({ error: 'Nama pengguna gagal diperbarui.' }, 502);
      }

      await writeAudit(adminClient, authData.user.id, userId, 'user_name_updated', {
        updated_fields: ['name'],
      });
      return jsonResponse({ success: true });
    }

    if (action === 'set_status') {
      const userId = requireUserId(body.user_id);
      const suspended = body.suspended;
      if (typeof suspended !== 'boolean') {
        return jsonResponse({ error: 'Status akun tidak valid.' }, 400);
      }
      if (userId === authData.user.id && suspended) {
        return jsonResponse({ error: 'Administrator tidak dapat menangguhkan akunnya sendiri.' }, 400);
      }

      const { error } = await adminClient.auth.admin.updateUserById(userId, {
        ban_duration: suspended ? '876000h' : 'none',
      });
      if (error) {
        console.error('Unable to change account status:', error.message);
        return jsonResponse({ error: 'Status akun gagal diperbarui.' }, 502);
      }

      await writeAudit(
        adminClient,
        authData.user.id,
        userId,
        suspended ? 'user_suspended' : 'user_reactivated',
        { suspended },
      );
      return jsonResponse({ success: true });
    }

    return jsonResponse({ error: 'Action tidak dikenali.' }, 400);
  } catch (error) {
    console.error('admin-users function failed:', error);
    const message = error instanceof Error ? error.message : 'Internal server error.';
    return jsonResponse({ error: message }, 500);
  }
});
