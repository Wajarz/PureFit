import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import { HttpError } from "./http.ts";

/** Jenis pemakaian AI di server. Hanya chat AI Coach (teks); pengenalan foto
 * makanan berjalan di perangkat (model D-FINE), tidak memakai AI di server. */
export type AiUsageKind = "chat";

export type UserPlan = "free" | "premium";

/** Sisa kuota harian, dikirim ke aplikasi di event `done`. */
export interface QuotaStatus {
  plan: UserPlan;
  used: number;
  limit: number;
}

/** Bilangan bulat positif dari secret, atau nilai bawaan. */
export function parseLimit(raw: string | undefined | null, fallback: number): number {
  const value = Number(raw);
  return Number.isInteger(value) && value > 0 ? value : fallback;
}

/** Batas default per jam (rem untuk lonjakan); secret AI_CHAT_HOURLY_LIMIT. */
export function hourlyLimit(_kind: AiUsageKind): number {
  return parseLimit(Deno.env.get("AI_CHAT_HOURLY_LIMIT"), 30);
}

/**
 * Kuota pesan LLM per hari. Pertanyaan yang dijawab router di HP atau dari
 * cache jawaban umum tidak dihitung. Ubah lewat secret:
 *   npx supabase secrets set AI_CHAT_DAILY_FREE=10 AI_CHAT_DAILY_PREMIUM=60
 */
export function dailyLimit(plan: UserPlan): number {
  return plan === "premium"
    ? parseLimit(Deno.env.get("AI_CHAT_DAILY_PREMIUM"), 60)
    : parseLimit(Deno.env.get("AI_CHAT_DAILY_FREE"), 10);
}

/** Awal hari lokal pengguna (UTC offset dalam menit, WIB = 420). */
export function localDayStart(now: Date, offsetMinutes: number): Date {
  const local = new Date(now.getTime() + offsetMinutes * 60_000);
  const midnightLocalAsUtc = Date.UTC(local.getUTCFullYear(), local.getUTCMonth(), local.getUTCDate());
  return new Date(midnightLocalAsUtc - offsetMinutes * 60_000);
}

/** Paket aktif dari baris user_plans (null = gratis). */
export function planFromRow(
  row: { plan?: string | null; premium_until?: string | null } | null,
  now = new Date(),
): UserPlan {
  if (row?.plan !== "premium") return "free";
  if (!row.premium_until) return "premium";
  const until = new Date(row.premium_until);
  return Number.isNaN(until.getTime()) || until > now ? "premium" : "free";
}

export async function userPlan(supabase: SupabaseClient, userId: string): Promise<UserPlan> {
  const { data, error } = await supabase
    .from("user_plans")
    .select("plan, premium_until")
    .eq("user_id", userId)
    .maybeSingle();
  if (error) {
    console.error("load user plan failed", error);
    return "free";
  }
  return planFromRow(data);
}

/** Pesan 429 untuk kuota harian habis. */
export function dailyQuotaMessage(plan: UserPlan, limit: number): string {
  const paket = plan === "premium" ? "akun premium" : "akun gratis";
  return `Kuota chat AI hari ini sudah habis (${limit} pesan untuk ${paket}). ` +
    "Sisa kalori, ide menu, gizi makanan, meal plan, dan kalori olahraga tetap bisa ditanyakan karena dijawab langsung di aplikasi. " +
    "Kuota terisi lagi besok.";
}

/**
 * Rate limit per user berdasarkan tabel ai_usage_logs: batas per jam dan
 * kuota harian sesuai paket. Melempar HttpError 429 jika salah satu habis;
 * jika lolos, mencatat satu pemakaian dan mengembalikan status kuota.
 */
export async function enforceRateLimit(
  supabase: SupabaseClient,
  userId: string,
  kind: AiUsageKind,
  options: { timezoneOffsetMinutes?: number; now?: Date } = {},
): Promise<QuotaStatus> {
  const now = options.now ?? new Date();
  const plan = await userPlan(supabase, userId);
  const limitHour = hourlyLimit(kind);
  const limitDay = dailyLimit(plan);
  const hourAgo = new Date(now.getTime() - 60 * 60 * 1000).toISOString();
  const dayStart = localDayStart(now, options.timezoneOffsetMinutes ?? 420).toISOString();

  const countSince = (since: string) =>
    supabase
      .from("ai_usage_logs")
      .select("id", { count: "exact", head: true })
      .eq("user_id", userId)
      .eq("kind", kind)
      .gte("created_at", since);
  const [hour, day] = await Promise.all([countSince(hourAgo), countSince(dayStart)]);

  if (hour.error || day.error) {
    console.error("rate limit check failed", hour.error ?? day.error);
    throw new HttpError(500, "Gagal memeriksa kuota AI. Coba lagi nanti.");
  }
  const usedToday = day.count ?? 0;
  if (usedToday >= limitDay) {
    throw new HttpError(429, dailyQuotaMessage(plan, limitDay));
  }
  if ((hour.count ?? 0) >= limitHour) {
    throw new HttpError(
      429,
      `Kamu sudah mencapai batas ${limitHour} permintaan AI per jam. Istirahat sebentar, lalu coba lagi ya.`,
    );
  }

  const { error: insertError } = await supabase
    .from("ai_usage_logs")
    .insert({ user_id: userId, kind });
  if (insertError) {
    console.error("rate limit insert failed", insertError);
    throw new HttpError(500, "Gagal mencatat pemakaian AI. Coba lagi nanti.");
  }
  return { plan, used: usedToday + 1, limit: limitDay };
}
