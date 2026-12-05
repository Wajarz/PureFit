// Pencatatan pemakaian AI (Tahap 5): token setiap request disimpan di tabel
// ai_usage lewat client service_role, supaya pengguna tidak bisa memalsukan
// atau menghapus catatan biaya. Laporan biaya ada di SQL (ai_cost_report).

import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";
import { HttpError } from "./http.ts";
import type { LlmUsage } from "./llm/index.ts";

/** guardrail: jawaban tetap dari kode (Tahap 6), tanpa LLM dan tanpa token. */
export type UsageKind = "chat" | "cache_fill" | "cache_hit" | "summary" | "guardrail";

export interface UsageRecord {
  userId: string;
  kind: UsageKind;
  provider: string;
  model: string;
  usage: LlmUsage;
  llmCalls: number;
  tools?: string[];
  risky?: boolean;
  /** Keputusan guardrail, mis. "medical", "replaced:low_calorie". */
  guardrails?: string[];
  stopReason?: string | null;
}

let warned = false;

/**
 * Client service_role untuk tabel yang tidak boleh ditulis aplikasi
 * (ai_usage, coach_memory, ai_answer_cache). Null jika secret tidak ada;
 * fitur yang membutuhkannya lalu dilewati tanpa menggagalkan chat.
 */
export function serviceClient(): SupabaseClient | null {
  const url = Deno.env.get("SUPABASE_URL");
  const key = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY");
  if (!url || !key) {
    if (!warned) console.warn("SUPABASE_SERVICE_ROLE_KEY tidak ada: ai_usage, memori, dan cache dilewati");
    warned = true;
    return null;
  }
  return createClient(url, key, { auth: { persistSession: false, autoRefreshToken: false } });
}

export const EMPTY_USAGE: LlmUsage = { inputTokens: 0, outputTokens: 0, cacheReadTokens: 0, cacheWriteTokens: 0 };

/** Baris tabel ai_usage dari satu catatan pemakaian. */
export function usageRow(record: UsageRecord): Record<string, unknown> {
  const int = (n: number) => Math.max(0, Math.round(n || 0));
  return {
    user_id: record.userId,
    kind: record.kind,
    provider: record.provider.slice(0, 40),
    model: record.model.slice(0, 80),
    input_tokens: int(record.usage.inputTokens),
    output_tokens: int(record.usage.outputTokens),
    cache_read_tokens: int(record.usage.cacheReadTokens),
    cache_write_tokens: int(record.usage.cacheWriteTokens),
    llm_calls: Math.min(10, int(record.llmCalls)),
    tools: (record.tools ?? []).slice(0, 20).map((t) => t.slice(0, 40)),
    risky: !!record.risky,
    guardrails: (record.guardrails ?? []).slice(0, 10).map((g) => g.slice(0, 40)),
    stop_reason: record.stopReason?.slice(0, 40) ?? null,
  };
}

/** Simpan pemakaian; kegagalan hanya dicatat di log (chat tetap jalan). */
export async function recordUsage(admin: SupabaseClient | null, record: UsageRecord): Promise<void> {
  // Tetap satu baris log per request untuk `npx supabase functions logs ai-coach`.
  console.log(JSON.stringify({ event: "ai_coach_usage", ...usageRow(record), user_id: undefined }));
  if (!admin) return;
  const { error } = await admin.from("ai_usage").insert(usageRow(record));
  if (error) console.error("save ai_usage failed", error);
}

/** Harga USD per 1 juta token (sama dengan tabel ai_model_prices). */
export interface ModelPrice {
  input: number;
  output: number;
  /** null = pakai harga input. */
  cacheRead: number | null;
  cacheWrite: number | null;
}

/** Biaya satu request dalam USD; rumusnya sama dengan view ai_usage_costed. */
export function costUsd(usage: LlmUsage, price: ModelPrice): number {
  return (
    usage.inputTokens * price.input +
    usage.outputTokens * price.output +
    usage.cacheReadTokens * (price.cacheRead ?? price.input) +
    usage.cacheWriteTokens * (price.cacheWrite ?? price.input)
  ) / 1_000_000;
}

/** Angka positif dari secret, atau null jika kosong/tidak valid. */
export function parsePositive(raw: string | undefined | null): number | null {
  if (raw == null || raw.trim() === "") return null;
  const value = Number(raw);
  return Number.isFinite(value) && value > 0 ? value : null;
}

/**
 * Rem darurat: jika secret AI_DAILY_BUDGET_USD diisi dan biaya hari ini
 * (UTC, semua pengguna) sudah mencapainya, chat LLM ditolak dengan 503 supaya
 * aplikasi beralih ke jawaban offline. Batas bulanan tetap diatur di Console
 * Anthropic; ini pengaman tambahan jika biaya harian melonjak.
 */
export async function enforceDailyBudget(admin: SupabaseClient | null): Promise<void> {
  const budget = parsePositive(Deno.env.get("AI_DAILY_BUDGET_USD"));
  if (budget == null || !admin) return;
  const { data, error } = await admin.rpc("ai_cost_today_usd");
  if (error) {
    console.error("daily budget check failed", error);
    return; // Jangan matikan chat hanya karena pemeriksaan gagal.
  }
  const spent = Number(data ?? 0);
  if (spent >= budget) {
    console.error(JSON.stringify({ event: "ai_daily_budget_reached", spent_usd: spent, budget_usd: budget }));
    throw new HttpError(
      503,
      "AI Coach sedang istirahat sebentar karena banyak dipakai hari ini. Pertanyaan sederhana tetap bisa dijawab di aplikasi.",
    );
  }
}
