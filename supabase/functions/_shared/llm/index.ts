// Antarmuka tunggal ke LLM: callLLM({ system, messages, tools, maxTokens }).
// Provider dan model dipilih lewat secret LLM_PROVIDER dan LLM_MODEL,
// jadi berganti model cukup ubah konfigurasi tanpa mengubah kode.

import { hasAnthropicKey } from "../anthropic.ts";
import { HttpError } from "../http.ts";
import { callAnthropic } from "./anthropic.ts";
import { llmTarget } from "./config.ts";
import { callGemini, hasGeminiKey } from "./gemini.ts";
import type { LlmEvent, LlmRequest, LlmTarget } from "./types.ts";

export * from "./types.ts";
export { coachEffort, coachMaxTokens, DEFAULT_MODELS, llmTarget, parseProvider } from "./config.ts";

/**
 * Lempar HttpError 503 jika API key provider aktif belum diset. Dipanggil
 * sebelum rate limit supaya aplikasi bisa beralih ke mode offline.
 */
export function assertLlmConfigured(target: LlmTarget = llmTarget()): void {
  const ok = target.provider === "gemini" ? hasGeminiKey() : hasAnthropicKey();
  if (!ok) {
    const key = target.provider === "gemini" ? "GEMINI_API_KEY" : "ANTHROPIC_API_KEY";
    throw new HttpError(503, `Fitur AI belum dikonfigurasi (${key} belum diset).`);
  }
}

/**
 * Kirim permintaan ke LLM dan terima stream event: `text` (potongan jawaban)
 * lalu satu `done` berisi pemanggilan tool, alasan berhenti, dan jumlah token.
 * Error dilempar sebagai HttpError dengan pesan ramah berbahasa Indonesia.
 */
export function callLLM(
  request: LlmRequest,
  target: LlmTarget = llmTarget(),
): AsyncGenerator<LlmEvent> {
  return target.provider === "gemini"
    ? callGemini(request, target.model)
    : callAnthropic(request, target.model);
}

/** Ubah error apa pun menjadi pesan yang aman ditampilkan ke pengguna. */
export function friendlyLlmError(error: unknown): HttpError {
  if (error instanceof HttpError) return error;
  return new HttpError(500, "Terjadi kesalahan saat memproses permintaan AI.");
}
