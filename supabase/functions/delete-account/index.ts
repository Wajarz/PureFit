// =====================================================================
// Edge Function: delete-account
//
// Menghapus akun user yang sedang login beserta SEMUA datanya:
//   1. file miliknya di Storage (avatars & food-photos)
//   2. akun di Supabase Auth -> data di tabel public ikut terhapus
//      otomatis (on delete cascade)
//
// Kenapa perlu Edge Function? Menghapus akun butuh "secret key"
// (service role) yang TIDAK BOLEH ada di aplikasi. Fungsi ini berjalan
// di server Supabase, jadi secret key aman.
//
// Google Play mewajibkan aplikasi yang punya fitur daftar akun
// menyediakan fitur hapus akun dari dalam aplikasi.
//
// Cara panggil dari Flutter:
//   await supabase.functions.invoke('delete-account', body: {'confirm': true});
//   await supabase.auth.signOut();
// =====================================================================

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

const BUCKETS = ["avatars", "food-photos"];

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

// Kumpulkan semua path file di dalam sebuah folder (termasuk subfolder).
async function listFiles(admin: SupabaseClient, bucket: string, folder: string): Promise<string[]> {
  const paths: string[] = [];
  const pageSize = 100;
  for (let offset = 0; ; offset += pageSize) {
    const { data, error } = await admin.storage.from(bucket).list(folder, { limit: pageSize, offset });
    if (error) throw new Error(`Gagal membaca bucket ${bucket}: ${error.message}`);
    if (!data || data.length === 0) break;
    for (const item of data) {
      const path = `${folder}/${item.name}`;
      // item.id null berarti subfolder
      if (item.id === null) paths.push(...(await listFiles(admin, bucket, path)));
      else paths.push(path);
    }
    if (data.length < pageSize) break;
  }
  return paths;
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: corsHeaders });
  if (req.method !== "POST") return json({ error: "Gunakan method POST" }, 405);

  // 1. Pastikan yang memanggil adalah user yang login
  const token = req.headers.get("Authorization")?.replace(/^Bearer\s+/i, "");
  if (!token) return json({ error: "Harus login" }, 401);

  const supabaseUrl = Deno.env.get("SUPABASE_URL");
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!supabaseUrl || !serviceRoleKey) {
    console.error("SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY tidak tersedia");
    return json({ error: "Konfigurasi server belum lengkap" }, 500);
  }

  const admin = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: userData, error: userError } = await admin.auth.getUser(token);
  if (userError || !userData?.user) return json({ error: "Sesi login tidak valid" }, 401);
  const userId = userData.user.id;

  // 2. Wajib konfirmasi eksplisit supaya tidak terhapus tanpa sengaja
  let body: { confirm?: unknown } = {};
  try {
    body = await req.json();
  } catch {
    // body kosong / bukan JSON
  }
  if (body.confirm !== true) {
    return json({ error: 'Kirim {"confirm": true} untuk menghapus akun' }, 400);
  }

  try {
    // 3. Hapus semua file milik user di Storage
    for (const bucket of BUCKETS) {
      const files = await listFiles(admin, bucket, userId);
      for (let i = 0; i < files.length; i += 100) {
        const { error } = await admin.storage.from(bucket).remove(files.slice(i, i + 100));
        if (error) throw new Error(`Gagal menghapus file di ${bucket}: ${error.message}`);
      }
    }

    // 4. Hapus akun -> data tabel ikut terhapus (cascade)
    const { error: deleteError } = await admin.auth.admin.deleteUser(userId);
    if (deleteError) throw new Error(`Gagal menghapus akun: ${deleteError.message}`);
  } catch (err) {
    console.error(`delete-account gagal untuk user ${userId}:`, err);
    return json({ error: "Gagal menghapus akun, coba lagi nanti" }, 500);
  }

  return json({ success: true });
});
