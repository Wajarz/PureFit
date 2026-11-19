import {
  createClient,
  type SupabaseClient,
  type User,
} from "npm:@supabase/supabase-js@2";
import { HttpError } from "./http.ts";

export interface AuthedRequest {
  /** Client Supabase yang bertindak sebagai user (RLS tetap berlaku). */
  supabase: SupabaseClient;
  user: User;
}

/**
 * Validasi JWT user dari header Authorization.
 * Query selanjutnya memakai token user, jadi Row Level Security tetap aktif.
 */
export async function requireUser(req: Request): Promise<AuthedRequest> {
  const authHeader = req.headers.get("Authorization") ?? "";
  if (!authHeader.startsWith("Bearer ")) {
    throw new HttpError(401, "Silakan login terlebih dahulu.");
  }
  const token = authHeader.slice("Bearer ".length).trim();

  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_ANON_KEY") ??
    Deno.env.get("SUPABASE_PUBLISHABLE_KEY");
  if (!url || !key) {
    throw new HttpError(500, "Konfigurasi server belum lengkap.");
  }

  const supabase = createClient(url, key, {
    global: { headers: { Authorization: `Bearer ${token}` } },
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data, error } = await supabase.auth.getUser(token);
  if (error || !data.user) {
    throw new HttpError(401, "Sesi kamu sudah berakhir. Silakan login ulang.");
  }
  return { supabase, user: data.user };
}
