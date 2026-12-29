// Edge Function: hapus akun PureFit (UU PDP: hak penghapusan data).
//
// Request  (POST, Authorization: Bearer <access token user>):
//   { "confirm": "HAPUS" }
// Response: { "ok": true } atau { "error": "..." }
//
// ID user hanya diambil dari JWT, tidak pernah dari body. Semua tabel user
// memakai `on delete cascade` dari auth.users, jadi menghapus user di Auth
// ikut menghapus profil, catatan, chat, dan makanan buatannya.

import { createClient } from "npm:@supabase/supabase-js@2";
import { requireUser } from "../_shared/auth.ts";
import {
  corsHeaders,
  errorResponse,
  HttpError,
  jsonResponse,
  readJson,
} from "../_shared/http.ts";

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Metode tidak didukung." }, 405);
  }

  try {
    const { user } = await requireUser(req);

    const body = await readJson(req, 1024);
    if (body.confirm !== "HAPUS") {
      throw new HttpError(400, "Konfirmasi tidak valid.");
    }

    const url = Deno.env.get("SUPABASE_URL");
    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
    if (!url || !serviceKey) {
      throw new HttpError(500, "Konfigurasi server belum lengkap.");
    }
    const admin = createClient(url, serviceKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { error } = await admin.auth.admin.deleteUser(user.id);
    if (error) {
      console.error("delete user failed", error);
      throw new HttpError(500, "Akun belum bisa dihapus. Coba lagi nanti.");
    }
    return jsonResponse({ ok: true });
  } catch (error) {
    return errorResponse(error);
  }
});
