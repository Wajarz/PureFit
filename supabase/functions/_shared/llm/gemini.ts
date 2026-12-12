// Adapter Gemini (Google AI Studio / Gemini API) untuk antarmuka callLLM.
// Memakai REST `streamGenerateContent?alt=sse` langsung lewat fetch.
//
// Privasi: data kesehatan pengguna ikut terkirim. Pakai project Gemini API
// berbayar (paid tier), karena data di tier gratis boleh dipakai Google
// untuk peningkatan produk; ini penting untuk prinsip UU PDP.

import { HttpError } from "../http.ts";
import type {
  LlmEvent,
  LlmMessage,
  LlmRequest,
  LlmResult,
  LlmStopReason,
  LlmToolCall,
} from "./types.ts";

const API_BASE = "https://generativelanguage.googleapis.com/v1beta/models";
const TIMEOUT_MS = 60_000;

interface GeminiPart {
  text?: string;
  thought?: boolean;
  thoughtSignature?: string;
  functionCall?: { id?: string; name: string; args?: Record<string, unknown> };
  functionResponse?: { id?: string; name: string; response: Record<string, unknown> };
}

interface GeminiContent {
  role: "user" | "model";
  parts: GeminiPart[];
}

interface GeminiChunk {
  candidates?: { content?: { parts?: GeminiPart[] }; finishReason?: string }[];
  promptFeedback?: { blockReason?: string };
  usageMetadata?: {
    promptTokenCount?: number;
    candidatesTokenCount?: number;
    cachedContentTokenCount?: number;
    thoughtsTokenCount?: number;
  };
  modelVersion?: string;
}

export function hasGeminiKey(): boolean {
  return Boolean(Deno.env.get("GEMINI_API_KEY"));
}

function apiKey(): string {
  const key = Deno.env.get("GEMINI_API_KEY");
  if (!key) {
    throw new HttpError(503, "Fitur AI belum dikonfigurasi (GEMINI_API_KEY belum diset).");
  }
  return key;
}

/** Gemini `parameters` memakai subset OpenAPI; buang kata kunci yang tidak didukung. */
function toGeminiSchema(schema: unknown): unknown {
  if (Array.isArray(schema)) return schema.map(toGeminiSchema);
  if (schema && typeof schema === "object") {
    const out: Record<string, unknown> = {};
    for (const [key, value] of Object.entries(schema as Record<string, unknown>)) {
      if (key === "additionalProperties" || key === "$schema") continue;
      out[key] = toGeminiSchema(value);
    }
    return out;
  }
  return schema;
}

function toContents(messages: LlmMessage[]): GeminiContent[] {
  return messages.map((message): GeminiContent => {
    if (message.role === "user") {
      return { role: "user", parts: [{ text: message.content }] };
    }
    if (message.role === "tool") {
      return {
        role: "user",
        parts: message.results.map((result) => ({
          functionResponse: {
            name: result.name,
            response: result.isError ? { error: result.content } : { content: result.content },
          },
        })),
      };
    }
    // Bagian asli Gemini (termasuk thoughtSignature) wajib dikirim balik utuh.
    if (message.raw?.provider === "gemini") {
      return { role: "model", parts: message.raw.data as GeminiPart[] };
    }
    const parts: GeminiPart[] = [];
    if (message.content.trim()) parts.push({ text: message.content });
    for (const call of message.toolCalls ?? []) {
      parts.push({ functionCall: { name: call.name, args: call.input } });
    }
    return { role: "model", parts: parts.length ? parts : [{ text: message.content }] };
  });
}

function mapStop(reason: string | null, hasToolCalls: boolean): LlmStopReason {
  if (hasToolCalls) return "tool_use";
  switch (reason) {
    case "STOP":
      return "end";
    case "MAX_TOKENS":
      return "max_tokens";
    case "SAFETY":
    case "PROHIBITED_CONTENT":
    case "BLOCKLIST":
    case "SPII":
    case "RECITATION":
      return "refusal";
    default:
      return "other";
  }
}

function httpErrorFor(status: number): HttpError {
  if (status === 400) return new HttpError(400, "Permintaan ke AI tidak valid. Coba dengan data lain.");
  if (status === 401 || status === 403) {
    return new HttpError(503, "Konfigurasi AI di server tidak valid. Hubungi admin.");
  }
  if (status === 404) return new HttpError(503, "Model AI tidak ditemukan. Cek secret LLM_MODEL.");
  if (status === 429) return new HttpError(429, "AI sedang ramai dipakai. Coba lagi beberapa saat lagi.");
  return new HttpError(502, "Layanan AI sedang bermasalah. Coba lagi nanti.");
}

/** Baca stream SSE dan kembalikan objek JSON dari setiap baris `data:`. */
async function* readSse(body: ReadableStream<Uint8Array>): AsyncGenerator<GeminiChunk> {
  const reader = body.pipeThrough(new TextDecoderStream()).getReader();
  let buffer = "";
  while (true) {
    const { value, done } = await reader.read();
    if (value) buffer += value;
    let newline: number;
    while ((newline = buffer.indexOf("\n")) >= 0) {
      const line = buffer.slice(0, newline).trim();
      buffer = buffer.slice(newline + 1);
      if (!line.startsWith("data:")) continue;
      const data = line.slice(5).trim();
      if (!data || data === "[DONE]") continue;
      try {
        yield JSON.parse(data) as GeminiChunk;
      } catch {
        console.warn("gemini: chunk SSE tidak valid diabaikan");
      }
    }
    if (done) break;
  }
}

export async function* callGemini(
  request: LlmRequest,
  model: string,
): AsyncGenerator<LlmEvent> {
  const body: Record<string, unknown> = {
    systemInstruction: { parts: [{ text: request.system.map((b) => b.text).join("\n\n") }] },
    contents: toContents(request.messages),
    generationConfig: { maxOutputTokens: request.maxTokens },
  };
  if (request.tools?.length) {
    body.tools = [{
      functionDeclarations: request.tools.map((tool) => ({
        name: tool.name,
        description: tool.description,
        parameters: toGeminiSchema(tool.inputSchema),
      })),
    }];
    if (request.toolChoice === "none") {
      body.toolConfig = { functionCallingConfig: { mode: "NONE" } };
    }
  }

  let response: Response;
  try {
    response = await fetch(
      `${API_BASE}/${encodeURIComponent(model)}:streamGenerateContent?alt=sse`,
      {
        method: "POST",
        headers: { "Content-Type": "application/json", "x-goog-api-key": apiKey() },
        body: JSON.stringify(body),
        signal: AbortSignal.timeout(TIMEOUT_MS),
      },
    );
  } catch (error) {
    if (error instanceof HttpError) throw error;
    console.error("gemini fetch failed", error);
    throw new HttpError(502, "Server tidak bisa terhubung ke layanan AI. Coba lagi.");
  }

  if (!response.ok || !response.body) {
    const detail = await response.text().catch(() => "");
    console.error("gemini http error", response.status, detail.slice(0, 500));
    throw httpErrorFor(response.status);
  }

  let text = "";
  let finishReason: string | null = null;
  let blockReason: string | null = null;
  let modelVersion = model;
  const rawParts: GeminiPart[] = [];
  const toolCalls: LlmToolCall[] = [];
  const usage = { prompt: 0, output: 0, cached: 0, thoughts: 0 };

  try {
    for await (const chunk of readSse(response.body)) {
      if (chunk.modelVersion) modelVersion = chunk.modelVersion;
      if (chunk.promptFeedback?.blockReason) blockReason = chunk.promptFeedback.blockReason;
      if (chunk.usageMetadata) {
        usage.prompt = chunk.usageMetadata.promptTokenCount ?? usage.prompt;
        usage.output = chunk.usageMetadata.candidatesTokenCount ?? usage.output;
        usage.cached = chunk.usageMetadata.cachedContentTokenCount ?? usage.cached;
        usage.thoughts = chunk.usageMetadata.thoughtsTokenCount ?? usage.thoughts;
      }
      const candidate = chunk.candidates?.[0];
      if (candidate?.finishReason) finishReason = candidate.finishReason;
      for (const part of candidate?.content?.parts ?? []) {
        if (part.thought) continue; // ringkasan berpikir tidak ditampilkan
        rawParts.push(part);
        if (part.functionCall) {
          toolCalls.push({
            id: part.functionCall.id ?? `gemini-${toolCalls.length + 1}`,
            name: part.functionCall.name,
            input: part.functionCall.args ?? {},
          });
        } else if (part.text) {
          text += part.text;
          yield { type: "text", text: part.text };
        }
      }
    }
  } catch (error) {
    console.error("gemini stream failed", error);
    throw new HttpError(502, "Koneksi ke layanan AI terputus. Coba lagi.");
  }

  const rawStop = blockReason ?? finishReason;
  const result: LlmResult = {
    provider: "gemini",
    model: modelVersion,
    stopReason: blockReason ? "refusal" : mapStop(finishReason, toolCalls.length > 0),
    rawStopReason: rawStop,
    text,
    toolCalls,
    usage: {
      inputTokens: Math.max(0, usage.prompt - usage.cached),
      outputTokens: usage.output + usage.thoughts,
      cacheReadTokens: usage.cached,
      cacheWriteTokens: 0,
    },
    assistantMessage: {
      role: "assistant",
      content: text,
      toolCalls,
      raw: { provider: "gemini", data: rawParts },
    },
  };
  yield { type: "done", result };
}
