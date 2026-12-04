// Tipe netral untuk adapter LLM. Kode AI Coach hanya memakai tipe ini,
// sehingga provider (Anthropic, Gemini, ...) bisa ditukar lewat konfigurasi.

export type LlmProvider = "anthropic" | "gemini";

export type LlmEffort = "low" | "medium" | "high";

/** Satu blok system prompt. `cache: true` = bagian statis yang boleh di-cache. */
export interface LlmSystemBlock {
  text: string;
  cache?: boolean;
}

/** Definisi tool dalam format netral (JSON Schema untuk masukan). */
export interface LlmTool {
  name: string;
  description: string;
  inputSchema: Record<string, unknown>;
}

export interface LlmToolCall {
  id: string;
  name: string;
  input: Record<string, unknown>;
}

export interface LlmToolResult {
  callId: string;
  name: string;
  content: string;
  isError?: boolean;
}

/**
 * Data asli provider untuk pesan asisten (misalnya blok thinking Claude atau
 * thoughtSignature Gemini) yang wajib dikirim balik apa adanya saat loop tool.
 */
export interface LlmRawContent {
  provider: LlmProvider;
  data: unknown;
}

export type LlmMessage =
  | { role: "user"; content: string }
  | {
    role: "assistant";
    content: string;
    toolCalls?: LlmToolCall[];
    raw?: LlmRawContent;
  }
  | { role: "tool"; results: LlmToolResult[] };

export interface LlmRequest {
  system: LlmSystemBlock[];
  messages: LlmMessage[];
  tools?: LlmTool[];
  /**
   * "none" = tool tetap didefinisikan (wajib jika riwayat memuat pemanggilan
   * tool) tetapi model harus langsung menjawab dengan teks.
   */
  toolChoice?: "auto" | "none";
  maxTokens: number;
  /** Hanya dipakai provider yang mendukung (Anthropic). */
  effort?: LlmEffort;
}

export type LlmStopReason = "end" | "tool_use" | "max_tokens" | "refusal" | "other";

export interface LlmUsage {
  /** Token input yang tidak berasal dari cache. */
  inputTokens: number;
  /** Token output, termasuk token berpikir yang ditagih. */
  outputTokens: number;
  cacheReadTokens: number;
  cacheWriteTokens: number;
}

export interface LlmResult {
  provider: LlmProvider;
  model: string;
  stopReason: LlmStopReason;
  /** Alasan mentah dari provider, untuk log. */
  rawStopReason: string | null;
  text: string;
  toolCalls: LlmToolCall[];
  usage: LlmUsage;
  /** Siap ditambahkan ke `messages` untuk putaran berikutnya (loop tool). */
  assistantMessage: LlmMessage;
}

/** Event stream dari callLLM: potongan teks, lalu satu event `done`. */
export type LlmEvent =
  | { type: "text"; text: string }
  | { type: "done"; result: LlmResult };

export interface LlmTarget {
  provider: LlmProvider;
  model: string;
}
