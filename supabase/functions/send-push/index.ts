// ============================================================
// send-push — إشعارات البوث عبر Firebase Cloud Messaging
// ============================================================
// يُستدعى:
//   1) عبر Database Webhook في Supabase عند إدراج سجل إشعار،
//   2) مباشرة بأمر curl أو من وظيفة مجدولة.
//
// لا يُخزَّن مطلقًا service_role داخل التطبيق؛ هذا الملف يعيش على السيرفر.
// أسرار مطلوبة:
//   SUPABASE_URL
//   SUPABASE_SERVICE_ROLE_KEY
//   FCM_SERVICE_ACCOUNT_JSON   (نص JSON لحساب خدمة Firebase)
//   أو FCM_SERVER_KEY          (البديل القديم؛ يُفضَّل حساب الخدمة)
//   FCM_PROJECT_ID             (اختياري إذا كان داخل حساب الخدمة)

import { createClient } from "@supabase/supabase-js";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_ROLE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const FCM_PROJECT_ID = Deno.env.get("FCM_PROJECT_ID") ?? "";
const LEGACY_SERVER_KEY = Deno.env.get("FCM_SERVER_KEY") ?? "";

const supabase = createClient(SUPABASE_URL, SERVICE_ROLE_KEY, {
  auth: { persistSession: false, autoRefreshToken: false },
});

type NotificationRow = {
  id: string;
  household_id: string;
  recipient_id: string;
  kind: string;
  title: string;
  body: string;
  entry_id: string | null;
  silent: boolean;
  delivered_at: string | null;
};

type DeviceRow = {
  id: string;
  fcm_token: string;
};

function log(message: string, error?: unknown) {
  if (error) {
    console.error(message, error);
    return;
  }
  console.log(message);
}

function pemToArrayBuffer(pem: string): ArrayBuffer {
  const b64 = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const binary = atob(b64);
  const bytes = new Uint8Array(binary.length);
  for (let i = 0; i < binary.length; i++) bytes[i] = binary.charCodeAt(i);
  return bytes.buffer;
}

function base64UrlEncode(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function utf8Bytes(text: string): Uint8Array {
  return new TextEncoder().encode(text);
}

async function accessTokenFromServiceAccount(): Promise<string | null> {
  const raw = Deno.env.get("FCM_SERVICE_ACCOUNT_JSON");
  if (!raw) return null;
  let account: {
    client_email?: string;
    private_key?: string;
    project_id?: string;
  };
  try {
    account = JSON.parse(raw);
  } catch {
    log("FCM_SERVICE_ACCOUNT_JSON is not valid JSON");
    return null;
  }
  if (!account.client_email || !account.private_key) return null;

  const now = Math.floor(Date.now() / 1000);
  const header = { alg: "RS256", typ: "JWT" };
  const claims = {
    iss: account.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  };
  const unsigned = `${base64UrlEncode(utf8Bytes(JSON.stringify(header)))}.${base64UrlEncode(
    utf8Bytes(JSON.stringify(claims)),
  )}`;

  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToArrayBuffer(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    utf8Bytes(unsigned),
  );
  const jwt = `${unsigned}.${base64UrlEncode(new Uint8Array(signature))}`;

  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: jwt,
    }),
  });
  if (!response.ok) {
    log(`Google token exchange failed: ${response.status} ${await response.text()}`);
    return null;
  }
  const json = await response.json();
  return typeof json.access_token === "string" ? json.access_token : null;
}

async function sendV1(token: string, payload: Record<string, unknown>): Promise<Response> {
  const projectId = FCM_PROJECT_ID || "";
  const url = projectId
    ? `https://fcm.googleapis.com/v1/projects/${projectId}/messages:send`
    : "https://fcm.googleapis.com/v1/projects/-/messages:send";
  return fetch(url, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
  });
}

async function sendLegacy(token: string, payload: Record<string, unknown>): Promise<Response> {
  return fetch("https://fcm.googleapis.com/fcm/send", {
    method: "POST",
    headers: {
      Authorization: `key=${LEGACY_SERVER_KEY}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify(payload),
  });
}

type SendOutcome = "sent" | "gone" | "retry";

async function deliverToDevice(device: DeviceRow, notification: NotificationRow): Promise<SendOutcome> {
  const data: Record<string, string> = {
    notification_id: notification.id,
    kind: notification.kind,
    url: notification.entry_id ? `/feed?entry=${notification.entry_id}` : "/notifications",
  };

  const fcmPayload = {
    message: {
      token: device.fcm_token,
      notification: {
        title: notification.title,
        body: notification.body,
      },
      data,
      android: { priority: "high", notification: { channel_id: "baytna_activity" } },
    },
  };

  const legacyPayload = {
    to: device.fcm_token,
    notification: { title: notification.title, body: notification.body },
    data,
  };

  const token = await accessTokenFromServiceAccount();
  if (token) {
    const response = await sendV1(token, fcmPayload);
    if (response.status === 200 || response.status === 201) return "sent";
    if (response.status === 404 || response.status === 410) return "gone";
    if (response.status === 401 || response.status === 403) {
      // رمز انتهت صلاحيته؛ حاوية جديدة قد تعمل.
      return "retry";
    }
    log(`FCM v1 error ${response.status} for device ${device.id}`);
    return "retry";
  }

  if (!LEGACY_SERVER_KEY) {
    log("لا يوجد حساب خدمة FCM ولا مفتاح قديم؛ أُتخطَّت الإرسال.");
    return "retry";
  }
  const response = await sendLegacy(device.fcm_token, legacyPayload);
  const json = await response.json().catch(() => ({}));
  if (response.ok) return "sent";
  if (json.error === "NotRegistered" || json.error === "InvalidRegistration") return "gone";
  log(`FCM legacy error ${response.status} for device ${device.id}`);
  return "retry";
}

async function markDelivered(id: string) {
  await supabase
    .from("notifications")
    .update({ delivered_at: new Date().toISOString() })
    .eq("id", id);
}

async function markDeviceRevoked(id: string) {
  await supabase.from("devices").update({ revoked_at: new Date().toISOString() }).eq("id", id);
}

async function handleNotification(notification: NotificationRow) {
  if (!notification || !notification.recipient_id) return;
  const { data: devices, error } = await supabase
    .from("devices")
    .select("id, fcm_token")
    .eq("user_id", notification.recipient_id)
    .eq("revoked_at", null)
    .neq("fcm_token", null);
  if (error) {
    log("تعذّر قراءة الأجهزة", error);
    return;
  }
  if (!devices || devices.length === 0) return;

  let delivered = false;
  for (const device of devices as DeviceRow[]) {
    const outcome = await deliverToDevice(device, notification);
    if (outcome === "sent") delivered = true;
    if (outcome === "gone") await markDeviceRevoked(device.id);
  }
  if (delivered) await markDelivered(notification.id);
}

function extractNotification(payload: unknown): NotificationRow | null {
  const body = payload as Record<string, unknown>;
  if (body && body.notification && typeof body.notification === "object") {
    return body.notification as NotificationRow;
  }
  if (body && body.record && typeof body.record === "object") {
    return body.record as NotificationRow;
  }
  if (body && typeof body.id === "string" && typeof body.body === "string") {
    return body as unknown as NotificationRow;
  }
  return null;
}

async function handleRequest(request: Request) {
  const raw = await request.text();
  if (!raw) {
    return new Response("مرحبًا — أرسل حمولة إشعار أو معرّف إشعار.", {
      status: 200,
      headers: { "Content-Type": "text/plain; charset=utf-8" },
    });
  }

  let payload: unknown;
  try {
    payload = JSON.parse(raw);
  } catch {
    return new Response("الحمولة ليست JSON.", { status: 400 });
  }

  // شكل مباشر: {"id": "..."}
  const directId = (payload as Record<string, unknown>)?.id;
  if (typeof directId === "string" && !(payload as Record<string, unknown>).notification) {
    const { data, error } = await supabase
      .from("notifications")
      .select("*")
      .eq("id", directId)
      .maybeSingle();
    if (error || !data) {
      return new Response(JSON.stringify({ ok: false, error: error?.message ?? "not_found" }), {
        status: 404,
        headers: { "Content-Type": "application/json" },
      });
    }
    await handleNotification(data as NotificationRow);
    return Response.json({ ok: true, delivered: true });
  }

  const notification = extractNotification(payload);
  if (!notification) {
    return new Response(JSON.stringify({ ok: false, error: "invalid_payload" }), {
      status: 400,
      headers: { "Content-Type": "application/json" },
    });
  }

  // تجاهل الإشعار إن سبق تسليمه.
  if (notification.delivered_at) {
    return Response.json({ ok: true, skipped: "already_delivered" });
  }
  await handleNotification(notification);
  return Response.json({ ok: true });
}

Deno.serve({ port: 8000 }, handleRequest);
export default { fetch: handleRequest };
