import { createClient } from "npm:@supabase/supabase-js@2";

// ========================================================
// ENVIRONMENT
// ========================================================

function getDefaultKey(
  mapName: string,
  singleName: string,
  legacyName: string,
): string {
  const mapValue = Deno.env.get(mapName);

  if (mapValue) {
    try {
      const parsed = JSON.parse(mapValue);
      const key = parsed.default;

      if (typeof key === "string" && key.length > 0) {
        return key;
      }
    } catch {
      throw new Error(`Invalid environment: ${mapName}`);
    }
  }

  const singleValue = Deno.env.get(singleName);

  if (singleValue) {
    return singleValue;
  }

  const legacyValue = Deno.env.get(legacyName);

  if (legacyValue) {
    return legacyValue;
  }

  throw new Error(`Missing required Supabase key: ${mapName}`);
}

const supabaseUrl = Deno.env.get("SUPABASE_URL");

const publishableKey = () =>
  getDefaultKey(
    "SUPABASE_PUBLISHABLE_KEYS",
    "SUPABASE_PUBLISHABLE_KEY",
    "SUPABASE_ANON_KEY",
  );

const secretKey = () =>
  getDefaultKey(
    "SUPABASE_SECRET_KEYS",
    "SUPABASE_SECRET_KEY",
    "SUPABASE_SERVICE_ROLE_KEY",
  );

// ========================================================
// CORS
// ========================================================

const allowedOrigins = new Set(
  (
    Deno.env.get("ADMIN_ALLOWED_ORIGINS") ??
    "http://localhost:8722"
  )
    .split(",")
    .map((origin) => origin.trim())
    .filter(Boolean),
);

function getCorsHeaders(origin: string | null) {
  return {
    ...(origin && allowedOrigins.has(origin)
      ? { "Access-Control-Allow-Origin": origin }
      : {}),

    "Access-Control-Allow-Headers":
      "authorization, x-client-info, apikey, content-type",

    "Access-Control-Allow-Methods": "POST, OPTIONS",

    "Vary": "Origin",
  };
}

// ========================================================
// RESPONSE
// ========================================================

function response(
  data: Record<string, unknown>,
  status = 200,
  origin: string | null = null,
) {
  return new Response(
    JSON.stringify(data),
    {
      status,
      headers: {
        ...getCorsHeaders(origin),
        "Content-Type": "application/json",
      },
    },
  );
}

// ========================================================
// VALIDATION
// ========================================================

function validEmail(email: string): boolean {
  return (
    email.length <= 254 &&
    /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)
  );
}

function validUuid(value: string): boolean {
  return /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i
    .test(value);
}

// ========================================================
// AUDIT LOG
// ========================================================

async function writeAuditLog(
  admin: ReturnType<typeof createClient>,
  actorId: string,
  targetUserId: string | null,
  action: string,
  details: Record<string, unknown> = {},
) {
  const { error } = await admin
    .from("admin_activity_logs")
    .insert({
      actor_id: actorId,
      target_user_id: targetUserId,
      action,
      details,
    });

  if (error) {
    console.error("Audit log insertion failed:", error);
  }
}

// ========================================================
// MAIN HANDLER
// ========================================================

Deno.serve(async (req: Request) => {
  const origin = req.headers.get("origin");

  // ------------------------------------------------------
  // 1. VALIDATE ORIGIN
  // ------------------------------------------------------

  if (origin && !allowedOrigins.has(origin)) {
    return response(
      { error: "Origin not allowed." },
      403,
    );
  }

  // ------------------------------------------------------
  // 2. PREFLIGHT
  // ------------------------------------------------------

  if (req.method === "OPTIONS") {
    return new Response("ok", {
      headers: getCorsHeaders(origin),
    });
  }

  if (req.method !== "POST") {
    return response(
      { error: "Method not allowed." },
      405,
      origin,
    );
  }

  try {
    if (!supabaseUrl) {
      throw new Error("Missing SUPABASE_URL.");
    }

    // ----------------------------------------------------
    // 3. VALIDATE JWT
    // ----------------------------------------------------

    const authorization =
      req.headers.get("Authorization");

    if (!authorization?.startsWith("Bearer ")) {
      return response(
        { error: "Unauthorized." },
        401,
        origin,
      );
    }

    const accessToken = authorization.substring(7);

    // Client with user's identity.
    const callerClient = createClient(
      supabaseUrl,
      publishableKey(),
      {
        auth: {
          persistSession: false,
          autoRefreshToken: false,
        },
      },
    );

    const {
      data: { user: currentUser },
      error: authError,
    } = await callerClient.auth.getUser(accessToken);

    if (authError || !currentUser) {
      return response(
        { error: "Invalid authentication session." },
        401,
        origin,
      );
    }

    // ----------------------------------------------------
    // 4. CREATE PRIVILEGED CLIENT
    // ----------------------------------------------------

    // This client must only exist on the server.
    const admin = createClient(
      supabaseUrl,
      secretKey(),
      {
        auth: {
          persistSession: false,
          autoRefreshToken: false,
        },
      },
    );

    // ----------------------------------------------------
    // 5. CHECK ADMIN ROLE
    // ----------------------------------------------------

    const {
      data: roleData,
      error: roleError,
    } = await admin
      .from("kite_user_roles")
      .select("role")
      .eq("user_id", currentUser.id)
      .maybeSingle();

    if (roleError) {
      console.error("Role verification failed:", roleError);

      return response(
        { error: "Unable to verify administrator role." },
        500,
        origin,
      );
    }

    if (roleData?.role !== "admin") {
      return response(
        { error: "Administrator permission required." },
        403,
        origin,
      );
    }

    // ----------------------------------------------------
    // 6. READ REQUEST
    // ----------------------------------------------------

    let body: Record<string, unknown>;

    try {
      body = await req.json();
    } catch {
      return response(
        { error: "Invalid JSON body." },
        400,
        origin,
      );
    }

    const action = body.action;

    // ====================================================
    // ACTION A: INVITE USER
    // ====================================================

    if (action === "invite_user") {
      const name = String(body.name ?? "").trim();

      const email = String(body.email ?? "")
        .trim()
        .toLowerCase();

      const phone = body.phone
        ? String(body.phone).trim()
        : null;

      if (!name || name.length > 150) {
        return response(
          { error: "Nama pengguna tidak valid." },
          400,
          origin,
        );
      }

      if (!validEmail(email)) {
        return response(
          { error: "Alamat email tidak valid." },
          400,
          origin,
        );
      }

      if (phone && phone.length > 30) {
        return response(
          { error: "Nomor telepon tidak valid." },
          400,
          origin,
        );
      }

      const redirectTo =
        Deno.env.get("ADMIN_INVITE_REDIRECT_URL");

      // --------------------------------------------------
      // Create Auth user and send invitation
      // --------------------------------------------------

      const {
        data: inviteData,
        error: inviteError,
      } = await admin.auth.admin.inviteUserByEmail(
        email,
        {
          data: {
            name,
            full_name: name,
            phone,
          },
          ...(redirectTo ? { redirectTo } : {}),
        },
      );

      if (inviteError || !inviteData.user) {
        console.error("Invitation failed:", inviteError);

        return response(
          {
            error: inviteError?.message ??
              "Gagal mengirim undangan pengguna.",
          },
          400,
          origin,
        );
      }

      const invitedUser = inviteData.user;

      // --------------------------------------------------
      // Synchronize public.users
      // --------------------------------------------------

      const {
        error: profileError,
      } = await admin
        .from("users")
        .upsert(
          {
            id: invitedUser.id,
            name,
            email,
            phone,
            status: "pending",
            updated_at: new Date().toISOString(),
          },
          {
            onConflict: "id",
          },
        );

      if (profileError) {
        // Auth account has been created, so do not claim that
        // the entire operation was rolled back.
        console.error(
          "Profile synchronization failed:",
          profileError,
        );

        return response(
          {
            error:
              "Akun berhasil dibuat, tetapi profil belum tersinkronisasi. Perlu pemeriksaan administrator.",
            user_id: invitedUser.id,
          },
          500,
          origin,
        );
      }

      // --------------------------------------------------
      // Audit
      // --------------------------------------------------

      await writeAuditLog(
        admin,
        currentUser.id,
        invitedUser.id,
        "user.invited",
        {
          email,
        },
      );

      return response(
        {
          success: true,
          message: "Undangan berhasil dikirim.",
          user_id: invitedUser.id,
        },
        201,
        origin,
      );
    }

    // ====================================================
    // ACTION B: SET USER STATUS
    // ====================================================

    if (action === "set_status") {
      const userId = String(body.user_id ?? "");

      const status = String(body.status ?? "");

      if (!validUuid(userId)) {
        return response(
          { error: "User ID tidak valid." },
          400,
          origin,
        );
      }

      if (!["active", "suspended"].includes(status)) {
        return response(
          { error: "Status pengguna tidak valid." },
          400,
          origin,
        );
      }

      if (userId === currentUser.id) {
        return response(
          {
            error: "Anda tidak dapat mengubah status akun sendiri.",
          },
          403,
          origin,
        );
      }

      // --------------------------------------------------
      // Find target profile
      // --------------------------------------------------

      const {
        data: target,
        error: targetError,
      } = await admin
        .from("users")
        .select("id, status")
        .eq("id", userId)
        .maybeSingle();

      if (targetError || !target) {
        return response(
          { error: "Pengguna tidak ditemukan." },
          404,
          origin,
        );
      }

      // Do not suspend administrator from this endpoint.
      const {
        data: targetRole,
        error: targetRoleError,
      } = await admin
        .from("kite_user_roles")
        .select("role")
        .eq("user_id", userId)
        .maybeSingle();

      if (targetRoleError) {
        return response(
          { error: "Gagal memeriksa role pengguna." },
          500,
          origin,
        );
      }

      if (targetRole?.role === "admin") {
        return response(
          {
            error:
              "Akun administrator tidak dapat diubah melalui operasi ini.",
          },
          403,
          origin,
        );
      }

      const previousStatus = target.status;

      // --------------------------------------------------
      // Update profile
      // --------------------------------------------------

      const {
        error: profileUpdateError,
      } = await admin
        .from("users")
        .update({
          status,
          updated_at: new Date().toISOString(),
        })
        .eq("id", userId);

      if (profileUpdateError) {
        console.error(profileUpdateError);

        return response(
          { error: "Gagal memperbarui profil pengguna." },
          500,
          origin,
        );
      }

      // --------------------------------------------------
      // Update Supabase Auth ban state
      // --------------------------------------------------

      const {
        error: authUpdateError,
      } = await admin.auth.admin.updateUserById(
        userId,
        {
          ban_duration:
            status === "suspended"
              ? "876000h"
              : "none",
        },
      );

      if (authUpdateError) {
        console.error(authUpdateError);

        // Roll back profile status.
        const { error: rollbackError } = await admin
          .from("users")
          .update({
            status: previousStatus,
            updated_at: new Date().toISOString(),
          })
          .eq("id", userId);

        if (rollbackError) {
          console.error("Status rollback failed:", rollbackError);
        }

        return response(
          {
            error: "Gagal memperbarui status Authentication.",
          },
          500,
          origin,
        );
      }

      // --------------------------------------------------
      // Audit
      // --------------------------------------------------

      await writeAuditLog(
        admin,
        currentUser.id,
        userId,
        status === "suspended"
          ? "user.suspended"
          : "user.activated",
        {
          previous_status: previousStatus,
          new_status: status,
        },
      );

      return response(
        {
          success: true,
          message: "Status pengguna berhasil diperbarui.",
          user_id: userId,
          status,
        },
        200,
        origin,
      );
    }

    // ====================================================
    // UNKNOWN ACTION
    // ====================================================

    return response(
      { error: "Operasi tidak dikenali." },
      400,
      origin,
    );

  } catch (error) {
    console.error("Admin function error:", error);

    return response(
      { error: "Terjadi kesalahan pada server." },
      500,
      origin,
    );
  }
});