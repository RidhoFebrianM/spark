// Sends one in-app notification as a Web Push to every device its recipient enabled.
// Called only by the `notifications_push` database trigger (pg_net), authenticated with a shared secret
// header instead of a user JWT; deploy with --no-verify-jwt.
import { createClient } from "npm:@supabase/supabase-js@2";
import webpush from "npm:web-push@3.6.7";

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json" } });

webpush.setVapidDetails(
  Deno.env.get("VAPID_SUBJECT")!,
  Deno.env.get("VAPID_PUBLIC_KEY")!,
  Deno.env.get("VAPID_PRIVATE_KEY")!,
);

Deno.serve(async (req) => {
  const secret = Deno.env.get("PUSH_WEBHOOK_SECRET");
  if (!secret || req.headers.get("x-push-secret") !== secret) return reply(401, { error: "unauthorized" });

  let notificationId: string;
  try {
    notificationId = String((await req.json()).notification_id ?? "");
  } catch {
    return reply(400, { error: "bad request" });
  }
  if (!notificationId) return reply(400, { error: "bad request" });

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });
  const { data: n } = await admin
    .from("notifications")
    .select("id, user_id, title, body, related_booking_id")
    .eq("id", notificationId)
    .maybeSingle();
  if (!n) return reply(404, { error: "not found" });

  const { data: subs } = await admin.from("push_subscriptions").select("id, endpoint, p256dh, auth").eq("user_id", n.user_id);

  // The app uses hash routes, so links look like /#/booking/<id>.
  const payload = JSON.stringify({
    title: n.title,
    body: n.body,
    tag: n.id,
    url: n.related_booking_id ? `/#/booking/${n.related_booking_id}` : "/#/notifikasi",
  });

  let sent = 0;
  const gone: string[] = [];
  await Promise.all(
    (subs ?? []).map(async (s) => {
      try {
        await webpush.sendNotification(
          { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
          payload,
          { TTL: 24 * 60 * 60, urgency: "high" },
        );
        sent++;
      } catch (e) {
        // 404/410: the browser dropped this subscription (app uninstalled, permission revoked).
        const code = (e as { statusCode?: number }).statusCode;
        if (code === 404 || code === 410) gone.push(s.id);
        else console.error("push failed", code, (e as Error).message);
      }
    }),
  );
  if (gone.length) await admin.from("push_subscriptions").delete().in("id", gone);
  return reply(200, { sent, removed: gone.length });
});
