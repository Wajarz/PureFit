import Anthropic from "npm:@anthropic-ai/sdk@^0.136.0";
import { HttpError } from "./http.ts";

export { Anthropic };

/**
 * Model Claude default untuk chat AI Coach (teks saja; foto makanan dikenali
 * di perangkat). Provider/model aktif bisa ditukar lewat secret LLM_PROVIDER
 * dan LLM_MODEL (lihat _shared/llm/config.ts).
 * Haiku dipilih karena murah dan cukup untuk menjelaskan hasil hitungan
 * dengan bahasa yang enak dibaca. Angka gizi tetap dihitung kode, bukan LLM.
 */
export const CLAUDE_MODEL = "claude-haiku-5-5";

/** Model murah & cepat untuk perkiraan kalori (food-estimate); cukup untuk tugas ekstraksi singkat. */
export const ESTIMATE_MODEL = "claude-haiku-5-5";

/**
 * Model untuk fitur premium yang berat (misalnya analisis progres bulanan).
 * Belum dipakai oleh chat biasa.
 */
export const CLAUDE_MODEL_PREMIUM = "claude-opus-5-5";

/**
 * Beta server-side fallback untuk model premium: jika model menolak (refusal)
 * karena klasifikasi keamanan, API otomatis mencoba ulang di model fallback.
 * Haiku 5.5 TIDAK punya fallback di server, jadi jangan kirim `fallbacks`
 * pada request Haiku (daftar model fallback akan ditolak dengan 400).
 */
export const FALLBACK_BETA = "server-side-fallback-2026-07-01";

/** True jika API key Anthropic sudah diset. */
export function hasAnthropicKey(): boolean {
  return Boolean(Deno.env.get("ANTHROPIC_API_KEY"));
}

export function createAnthropic(): Anthropic {
  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) {
    throw new HttpError(
      503,
      "Fitur AI belum dikonfigurasi (ANTHROPIC_API_KEY belum diset).",
    );
  }
  return new Anthropic({ apiKey });
}

/** Ubah error SDK menjadi pesan ramah berbahasa Indonesia. */
export function friendlyAnthropicError(error: unknown): HttpError {
  if (error instanceof Anthropic.AuthenticationError) {
    return new HttpError(503, "Konfigurasi AI di server tidak valid. Hubungi admin.");
  }
  if (error instanceof Anthropic.RateLimitError) {
    return new HttpError(429, "AI sedang ramai dipakai. Coba lagi beberapa saat lagi.");
  }
  if (error instanceof Anthropic.BadRequestError) {
    return new HttpError(400, "Permintaan ke AI tidak valid. Coba dengan data lain.");
  }
  if (error instanceof Anthropic.APIConnectionError) {
    return new HttpError(502, "Server tidak bisa terhubung ke layanan AI. Coba lagi.");
  }
  if (error instanceof Anthropic.APIError) {
    return new HttpError(502, "Layanan AI sedang bermasalah. Coba lagi nanti.");
  }
  if (error instanceof HttpError) return error;
  return new HttpError(500, "Terjadi kesalahan saat memproses permintaan AI.");
}
