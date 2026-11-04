// Creates a SPARK account. Only an active super_admin may call it; the service key never leaves the server.
// Errors use the app's `CODE: pesan` convention so AppFailure can show them as-is.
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

  // The gateway already checked the JWT; resolve it to a live user as well (also rejects revoked sessions).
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
  if (!isAdmin) return fail(403, "FORBIDDEN: Hanya super admin yang dapat membuat akun.");

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return fail(400, "VALIDATION: Data tidak valid.");
  }
  const email = String(body.email ?? "").trim().toLowerCase();
  const password = String(body.password ?? "");
  const fullName = String(body.full_name ?? "").trim();
  const employeeCode = String(body.employee_code ?? "").trim() || null;
  const role = String(body.role ?? "employee");

  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email)) return fail(400, "VALIDATION: Email tidak valid.");
  if (password.length < 8) return fail(400, "VALIDATION: Kata sandi minimal 8 karakter.");
  if (!fullName) return fail(400, "VALIDATION: Nama wajib diisi.");
  if (role !== "employee" && role !== "super_admin") return fail(400, "VALIDATION: Peran tidak valid.");

  const { data: created, error } = await admin.auth.admin.createUser({
    email,
    password,
    email_confirm: true,
    user_metadata: { full_name: fullName },
  });
  if (error || !created.user) {
    const taken = error?.code === "email_exists" || /already/i.test(error?.message ?? "");
    return fail(taken ? 409 : 500, taken ? "CONFLICT: Email sudah terdaftar." : "UNKNOWN: Gagal membuat akun.");
  }

  // The auth trigger already created the profile + 'employee' role.
  const id = created.user.id;
  if (employeeCode) {
    const { error: e } = await admin.from("profiles").update({ employee_code: employeeCode }).eq("id", id);
    if (e) {
      await admin.auth.admin.deleteUser(id); // keep it all-or-nothing
      return fail(409, "CONFLICT: Nomor pegawai sudah dipakai.");
    }
  }
  if (role === "super_admin") {
    const { error: e } = await admin.from("user_roles").insert({ user_id: id, role: "super_admin" });
    if (e) {
      await admin.auth.admin.deleteUser(id);
      return fail(500, "UNKNOWN: Gagal membuat akun.");
    }
  }
  return reply(200, { id });
});
