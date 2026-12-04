import { CLAUDE_MODEL } from "../anthropic.ts";
import type { LlmEffort, LlmProvider, LlmTarget } from "./types.ts";

/**
 * Model default per provider. Model aktif dipilih lewat secret:
 *   npx supabase secrets set LLM_PROVIDER=gemini LLM_MODEL=gemini-3.5-flash-lite
 * Cek nama model Gemini yang tepat di Google AI Studio sebelum dipakai.
 */
export const DEFAULT_MODELS: Record<LlmProvider, string> = {
  anthropic: CLAUDE_MODEL,
  gemini: "gemini-3.5-flash-lite",
};

const MODEL_ID = /^[a-z0-9][a-z0-9.\-]{1,80}$/i;

export function parseProvider(value: string | undefined | null): LlmProvider | null {
  const v = value?.trim().toLowerCase();
  return v === "anthropic" || v === "gemini" ? v : null;
}

/** Provider & model dari secret LLM_PROVIDER dan LLM_MODEL. */
export function llmTarget(): LlmTarget {
  const rawProvider = Deno.env.get("LLM_PROVIDER");
  const provider = parseProvider(rawProvider) ?? "anthropic";
  if (rawProvider && !parseProvider(rawProvider)) {
    console.warn(`LLM_PROVIDER "${rawProvider}" tidak dikenal, memakai anthropic`);
  }
  const model = Deno.env.get("LLM_MODEL")?.trim();
  if (model && !MODEL_ID.test(model)) {
    console.warn(`LLM_MODEL "${model}" tidak valid, memakai model default`);
  }
  return {
    provider,
    model: model && MODEL_ID.test(model) ? model : DEFAULT_MODELS[provider],
  };
}

/**
 * Batas token jawaban chat. Jawaban coaching biasanya 2-5 kalimat; batas ini
 * mencegah jawaban kepanjangan yang mahal. Ubah lewat secret
 * AI_COACH_MAX_TOKENS bila jawaban sering terpotong.
 */
export function coachMaxTokens(): number {
  const value = Number(Deno.env.get("AI_COACH_MAX_TOKENS"));
  return Number.isInteger(value) && value >= 256 && value <= 8000 ? value : 1500;
}

/**
 * Effort chat (seberapa dalam model berpikir; hanya Anthropic). Default
 * "medium"; bandingkan dengan "low" tanpa deploy ulang:
 *   npx supabase secrets set AI_COACH_EFFORT=low
 */
export function coachEffort(): LlmEffort {
  const value = Deno.env.get("AI_COACH_EFFORT")?.trim().toLowerCase();
  return value === "low" || value === "high" ? value : "medium";
}
