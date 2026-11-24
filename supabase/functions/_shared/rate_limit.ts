import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { HttpError } from "./http.ts";

/** Jenis pemakaian AI di server. Hanya chat AI Coach (teks); pengenalan foto
 * makanan berjalan di perangkat (model D-FINE), tidak memakai AI di server. */
export type AiUsageKind = "chat";

/** Batas default per jam; bisa diubah lewat Supabase secrets. */
export function hourlyLimit(_kind: AiUsageKind): number {
  const value = Number(Deno.env.get("AI_CHAT_HOURLY_LIMIT"));
  return Number.isFinite(value) && value > 0 ? value : 30;
}

/**
 * Rate limit sederhana per user berdasarkan tabel ai_usage_logs.
 * Melempar HttpError 429 jika batas per jam sudah tercapai.
 */
export async function enforceRateLimit(
  supabase: SupabaseClient,
  userId: string,
  kind: AiUsageKind,
): Promise<void> {
  const limit = hourlyLimit(kind);
  const since = new Date(Date.now() - 60 * 60 * 1000).toISOString();

  const { count, error } = await supabase
    .from("ai_usage_logs")
    .select("id", { count: "exact", head: true })
    .eq("user_id", userId)
    .eq("kind", kind)
    .gte("created_at", since);

  if (error) {
    console.error("rate limit check failed", error);
    throw new HttpError(500, "Gagal memeriksa kuota AI. Coba lagi nanti.");
  }
  if ((count ?? 0) >= limit) {
    throw new HttpError(
      429,
      `Kamu sudah mencapai batas ${limit} permintaan AI per jam. Istirahat sebentar, lalu coba lagi ya.`,
    );
  }

  const { error: insertError } = await supabase
    .from("ai_usage_logs")
    .insert({ user_id: userId, kind });
  if (insertError) {
    console.error("rate limit insert failed", insertError);
    throw new HttpError(500, "Gagal mencatat pemakaian AI. Coba lagi nanti.");
  }
}
