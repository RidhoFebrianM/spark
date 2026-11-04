// Deletes a SPARK account. Only an active super_admin may call it; the service key never leaves the server.
// An account with booking history can't be removed without losing that history (bookings.organizer_id),
// so it is deactivated and banned from signing in instead; its name stays in reports.
import { createClient } from "npm:@supabase/supabase-js@2";

const cors = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const reply = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { ...cors, "Content-Type": "application/json" } });
const fail = (status: number, message: string) => reply(status, { error: message });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return fail(405, "VALIDATION: Metode tidak didukung.");

  const admin = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });

  // Same caller check as create-user.
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  const { data: caller } = await admin.auth.getUser(token);
  if (!caller?.user) return fail(401, "SESSION_EXPIRED: Sesi login berakhir. Silakan masuk kembali.");

  const { data: isAdmin } = await admin
    .from("user_roles")
    .select("user_id, profiles!inner(is_active)")
    .eq("user_id", caller.user.id)
    .eq("role", "super_admin")
    .eq("profiles.is_active", true)
    .maybeSingle();
  if (!isAdmin) return fail(403, "FORBIDDEN: Hanya super admin yang dapat menghapus akun.");

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail(400, "VALIDATION: Data tidak valid.");
  }
  const id = String(body.user_id ?? "");
  if (!/^[0-9a-f-]{36}$/i.test(id)) return fail(400, "VALIDATION: Akun tidak valid.");
  if (id === caller.user.id) return fail(400, "VALIDATION: Anda tidak dapat menghapus akun sendiri.");

  const { count, error: countError } = await admin
    .from("bookings")
    .select("id", { count: "exact", head: true })
    .eq("organizer_id", id);
  if (countError) return fail(500, "UNKNOWN: Gagal menghapus akun.");

  if (!count) {
    // Profile, roles and push devices cascade from auth.users.
    const { error } = await admin.auth.admin.deleteUser(id);
    if (!error) return reply(200, { result: "deleted" });
    if (error.status === 404) return fail(404, "NOT_FOUND: Akun tidak ditemukan.");
    // Still referenced elsewhere (e.g. as approver): fall through and deactivate.
  }

  const { error: banError } = await admin.auth.admin.updateUserById(id, { ban_duration: "876000h" });
  if (banError?.status === 404) return fail(404, "NOT_FOUND: Akun tidak ditemukan.");
  if (banError) return fail(500, "UNKNOWN: Gagal menghapus akun.");
  const { error: profileError } = await admin.from("profiles").update({ is_active: false }).eq("id", id);
  if (profileError) return fail(500, "UNKNOWN: Gagal menonaktifkan akun.");
  await admin.from("push_subscriptions").delete().eq("user_id", id);
  return reply(200, { result: "deactivated" });
});
