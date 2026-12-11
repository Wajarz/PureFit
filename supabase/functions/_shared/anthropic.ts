import Anthropic from "npm:@anthropic-ai/sdk@^0.136.0";
import { HttpError } from "./http.ts";

export { Anthropic };

/** Model Claude yang dipakai untuk chat AI Coach (teks saja; foto makanan dikenali di perangkat). */
export const CLAUDE_MODEL = "claude-opus-5-5";

/** Model murah & cepat untuk perkiraan kalori (food-estimate); cukup untuk tugas ekstraksi singkat. */
export const ESTIMATE_MODEL = "claude-haiku-5-5";

/**
 * Beta server-side fallback: jika model menolak (refusal) karena klasifikasi
 * keamanan, API otomatis mencoba ulang di model fallback yang direkomendasikan.
 */
export const FALLBACK_BETA = "server-side-fallback-2026-07-01";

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
