// Edge Function: envía notificaciones push con Firebase Cloud Messaging
// (API HTTP v1). La llama la base de datos (pg_net) cuando se crea una fila
// en `notifications` o un mensaje de chat; no la llama la app.
//
// Deploy:   supabase functions deploy send-push --no-verify-jwt
// Secrets:  supabase secrets set PUSH_WEBHOOK_SECRET=<el mismo de Vault>
//           supabase secrets set FCM_SERVICE_ACCOUNT=<JSON de la cuenta de servicio, o el mismo en base64>
//
// --no-verify-jwt porque quien llama es la base de datos, no un usuario: la
// autorización es el encabezado x-push-secret.
import { createClient, SupabaseClient } from "npm:@supabase/supabase-js@2.45.4";

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

type Push = {
  profileId: string;
  title: { es: string; en: string };
  body: { es: string; en: string };
  data: Record<string, string>;
  /// Agrupa avisos del mismo hilo de chat en uno solo.
  tag?: string;
};

const APP_NAME = "Turnos";
const CHANNEL_ID = "turnos_default";

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

/** Comparación en tiempo constante para el secreto. */
function safeEqual(a: string, b: string): boolean {
  const ea = new TextEncoder().encode(a);
  const eb = new TextEncoder().encode(b);
  if (ea.length !== eb.length) return false;
  let diff = 0;
  for (let i = 0; i < ea.length; i++) diff |= ea[i] ^ eb[i];
  return diff === 0;
}

// ---------------------------------------------------------------------
// Token de acceso de Google (OAuth con la cuenta de servicio)
// ---------------------------------------------------------------------

function b64url(input: Uint8Array | string): string {
  const bytes = typeof input === "string" ? new TextEncoder().encode(input) : input;
  let bin = "";
  for (const b of bytes) bin += String.fromCharCode(b);
  return btoa(bin).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function pemToDer(pem: string): ArrayBuffer {
  const base64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const bin = atob(base64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out.buffer;
}

let cachedToken: { value: string; expiresAt: number } | null = null;

async function googleAccessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cachedToken && cachedToken.expiresAt - 60 > now) return cachedToken.value;

  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToDer(sa.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = new Uint8Array(
    await crypto.subtle.sign(
      "RSASSA-PKCS1-v1_5",
      key,
      new TextEncoder().encode(`${header}.${claims}`),
    ),
  );
  const assertion = `${header}.${claims}.${b64url(signature)}`;

  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!res.ok) throw new Error(`google_oauth_${res.status}: ${await res.text()}`);
  const body = await res.json();
  cachedToken = { value: body.access_token, expiresAt: now + (body.expires_in ?? 3600) };
  return cachedToken.value;
}

// ---------------------------------------------------------------------
// Qué enviar y a quién
// ---------------------------------------------------------------------

async function fromNotification(db: SupabaseClient, id: string): Promise<Push[]> {
  const { data: n } = await db
    .from("notifications")
    .select("id, profile_id, kind, text_es, text_en")
    .eq("id", id)
    .maybeSingle();
  if (!n) return [];
  return [{
    profileId: n.profile_id,
    title: { es: APP_NAME, en: APP_NAME },
    body: { es: n.text_es, en: n.text_en },
    data: { type: "notification", kind: n.kind, notification_id: n.id },
  }];
}

async function fromChatMessage(db: SupabaseClient, id: string): Promise<Push[]> {
  const { data: m } = await db
    .from("chat_messages")
    .select("id, thread_id, sender_id, body")
    .eq("id", id)
    .maybeSingle();
  if (!m) return [];

  const [{ data: thread }, { data: sender }] = await Promise.all([
    db.from("chat_threads").select("id, org_id, is_general, name").eq("id", m.thread_id).single(),
    db.from("profiles").select("full_name").eq("id", m.sender_id).single(),
  ]);
  if (!thread) return [];

  // Destinatarios: en el General, todo el equipo activo; si no, los miembros.
  let recipients: string[];
  if (thread.is_general) {
    const { data } = await db
      .from("profiles")
      .select("id")
      .eq("org_id", thread.org_id)
      .eq("status", "active");
    recipients = (data ?? []).map((p) => p.id);
  } else {
    const { data } = await db
      .from("chat_members")
      .select("profile_id")
      .eq("thread_id", thread.id);
    recipients = (data ?? []).map((p) => p.profile_id);
  }
  recipients = recipients.filter((p) => p !== m.sender_id);
  if (recipients.length === 0) return [];

  // Respeta "Mensajes nuevos" desactivado en las preferencias.
  const { data: muted } = await db
    .from("notification_prefs")
    .select("profile_id")
    .in("profile_id", recipients)
    .eq("new_messages", false);
  const mutedIds = new Set((muted ?? []).map((p) => p.profile_id));

  const name = sender?.full_name ?? APP_NAME;
  const title = thread.is_general ? `${name} · General` : name;
  const text = m.body.length > 180 ? `${m.body.slice(0, 177)}…` : m.body;
  return recipients
    .filter((p) => !mutedIds.has(p))
    .map((profileId) => ({
      profileId,
      title: { es: title, en: title },
      body: { es: text, en: text },
      data: { type: "chat", thread_id: thread.id },
      tag: `chat-${thread.id}`,
    }));
}

// ---------------------------------------------------------------------
// Envío
// ---------------------------------------------------------------------

async function sendAll(db: SupabaseClient, sa: ServiceAccount, pushes: Push[]) {
  const profileIds = [...new Set(pushes.map((p) => p.profileId))];
  const { data: tokens } = await db
    .from("device_tokens")
    .select("token, profile_id, lang")
    .in("profile_id", profileIds);
  if (!tokens || tokens.length === 0) return { sent: 0, failed: 0 };

  const access = await googleAccessToken(sa);
  const url = `https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`;
  const stale: string[] = [];
  let sent = 0;
  let failed = 0;

  await Promise.all(pushes.flatMap((push) =>
    tokens
      .filter((t) => t.profile_id === push.profileId)
      .map(async (t) => {
        const lang = t.lang === "en" ? "en" : "es";
        const res = await fetch(url, {
          method: "POST",
          headers: {
            Authorization: `Bearer ${access}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify({
            message: {
              token: t.token,
              notification: { title: push.title[lang], body: push.body[lang] },
              data: push.data,
              android: {
                priority: "HIGH",
                notification: {
                  channel_id: CHANNEL_ID,
                  icon: "ic_stat_notify",
                  ...(push.tag ? { tag: push.tag } : {}),
                },
              },
              apns: {
                headers: { "apns-priority": "10" },
                payload: {
                  aps: {
                    sound: "default",
                    ...(push.tag ? { "thread-id": push.tag } : {}),
                  },
                },
              },
            },
          }),
        });
        if (res.ok) {
          sent++;
          return;
        }
        failed++;
        const err = await res.text();
        // Token que ya no existe (app desinstalada, sesión cerrada en otro
        // lado): se borra para no volver a intentarlo.
        if (res.status === 404 || err.includes("UNREGISTERED") ||
            (res.status === 400 && err.includes("registration token"))) {
          stale.push(t.token);
        } else {
          console.error("fcm_error", res.status, err);
        }
      })
  ));

  if (stale.length > 0) {
    await db.from("device_tokens").delete().in("token", stale);
  }
  return { sent, failed };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  const secret = Deno.env.get("PUSH_WEBHOOK_SECRET");
  const given = req.headers.get("x-push-secret") ?? "";
  if (!secret || !safeEqual(given, secret)) return json(401, { error: "not_allowed" });

  const rawSa = Deno.env.get("FCM_SERVICE_ACCOUNT");
  if (!rawSa) return json(500, { error: "fcm_not_configured" });
  let sa: ServiceAccount;
  try {
    // Se acepta el JSON tal cual o en base64 (más fácil de pasar por consola).
    const text = rawSa.trim().startsWith("{") ? rawSa : atob(rawSa.trim());
    sa = JSON.parse(text);
  } catch {
    return json(500, { error: "fcm_not_configured" });
  }

  let body: { notification_id?: string; chat_message_id?: string };
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid_body" });
  }

  const db = createClient(
    Deno.env.get("SUPABASE_URL")!,
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!,
    { auth: { autoRefreshToken: false, persistSession: false } },
  );

  try {
    const pushes = body.notification_id
      ? await fromNotification(db, body.notification_id)
      : body.chat_message_id
      ? await fromChatMessage(db, body.chat_message_id)
      : [];
    if (pushes.length === 0) return json(200, { sent: 0, failed: 0 });
    return json(200, await sendAll(db, sa, pushes));
  } catch (e) {
    console.error("send_push_failed", e);
    return json(500, { error: "send_failed" });
  }
});
