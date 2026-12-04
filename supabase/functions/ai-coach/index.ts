// Edge Function: AI Coach PureFit (chat streaming lewat adapter callLLM).
//
// Request  (POST, Authorization: Bearer <access token user>):
//   { "message": "...", "timezone_offset_minutes": 420,
//     "water_ml": 1000, "burned_calories": 200 }
// Response: text/event-stream dengan event JSON per baris `data:`
//   {"type":"delta","text":"..."} ... {"type":"done"}
//   atau {"type":"error","message":"..."}
//
// Riwayat chat dibaca & disimpan di tabel chat_messages, konteks pengguna
// (profil, catatan makan 7 hari, tren berat) dibaca dari database.
// Provider & model dipilih lewat secret LLM_PROVIDER dan LLM_MODEL.

import { requireUser } from "../_shared/auth.ts";
import {
  clampNumber,
  corsHeaders,
  errorResponse,
  HttpError,
  readJson,
  sanitizeText,
} from "../_shared/http.ts";
import {
  assertLlmConfigured,
  callLLM,
  coachEffort,
  coachMaxTokens,
  friendlyLlmError,
  type LlmMessage,
  type LlmResult,
  llmTarget,
} from "../_shared/llm/index.ts";
import { enforceRateLimit } from "../_shared/rate_limit.ts";
import { buildUserContext } from "./context.ts";
import { buildSystemBlocks, REFUSAL_MESSAGE, TRUNCATED_NOTE } from "./prompt.ts";

const MAX_MESSAGE_LENGTH = 1000;
const HISTORY_LIMIT = 12;

async function loadHistory(
  supabase: Parameters<typeof buildUserContext>[0],
  userId: string,
): Promise<LlmMessage[]> {
  const { data, error } = await supabase
    .from("chat_messages")
    .select("role, content")
    .eq("user_id", userId)
    .order("created_at", { ascending: false })
    .limit(HISTORY_LIMIT);
  if (error) {
    console.error("load history failed", error);
    return [];
  }
  const rows = (data ?? []).reverse() as { role: string; content: string }[];
  // Percakapan ke API harus diawali pesan user.
  while (rows.length && rows[0].role !== "user") rows.shift();
  return rows.map((row): LlmMessage =>
    row.role === "assistant"
      ? { role: "assistant", content: row.content.slice(0, 4000) }
      : { role: "user", content: row.content.slice(0, 4000) }
  );
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return errorResponse(new HttpError(405, "Metode tidak didukung."));
  }

  try {
    const { supabase, user } = await requireUser(req);
    const body = await readJson(req, 16_000);

    const message = sanitizeText(body.message, MAX_MESSAGE_LENGTH + 1);
    if (!message) throw new HttpError(400, "Pesan tidak boleh kosong.");
    if (message.length > MAX_MESSAGE_LENGTH) {
      throw new HttpError(400, `Pesan maksimal ${MAX_MESSAGE_LENGTH} karakter.`);
    }

    const snapshot = {
      timezoneOffsetMinutes: clampNumber(body.timezone_offset_minutes, -720, 840, 420),
      waterMl: clampNumber(body.water_ml, 0, 10_000),
      burnedCalories: clampNumber(body.burned_calories, 0, 5_000),
    };

    const target = llmTarget();
    assertLlmConfigured(target);
    await enforceRateLimit(supabase, user.id, "chat");

    const [context, history] = await Promise.all([
      buildUserContext(supabase, user.id, snapshot),
      loadHistory(supabase, user.id),
    ]);

    const { error: saveUserError } = await supabase
      .from("chat_messages")
      .insert({ user_id: user.id, role: "user", content: message });
    if (saveUserError) console.error("save user message failed", saveUserError);

    const messages: LlmMessage[] = [...history, { role: "user", content: message }];
    const { system, risky } = buildSystemBlocks(context, message);
    const effort = coachEffort();

    const encoder = new TextEncoder();
    const stream = new ReadableStream<Uint8Array>({
      async start(controller) {
        const send = (payload: Record<string, unknown>) =>
          controller.enqueue(encoder.encode(`data: ${JSON.stringify(payload)}\n\n`));

        let fullText = "";
        try {
          let result: LlmResult | null = null;
          for await (
            const event of callLLM(
              { system, messages, maxTokens: coachMaxTokens(), effort },
              target,
            )
          ) {
            if (event.type === "text") {
              fullText += event.text;
              send({ type: "delta", text: event.text });
            } else {
              result = event.result;
            }
          }

          if (result) {
            // Satu baris per pesan agar biaya bisa dipantau lewat
            // `npx supabase functions logs ai-coach`.
            console.log(JSON.stringify({
              event: "ai_coach_usage",
              provider: result.provider,
              model: result.model,
              effort: result.provider === "anthropic" ? effort : null,
              risk_note: risky,
              stop_reason: result.rawStopReason,
              input_tokens: result.usage.inputTokens,
              output_tokens: result.usage.outputTokens,
              cache_read_tokens: result.usage.cacheReadTokens,
              cache_write_tokens: result.usage.cacheWriteTokens,
            }));

            let note = "";
            if (result.stopReason === "refusal") {
              note = REFUSAL_MESSAGE;
            } else if (result.stopReason === "max_tokens") {
              note = fullText.trim() ? TRUNCATED_NOTE : REFUSAL_MESSAGE;
            }
            if (note) {
              const text = fullText.trim() ? `\n\n${note}` : note;
              fullText += text;
              send({ type: "delta", text });
            }
          }

          if (fullText.trim()) {
            const { error } = await supabase.from("chat_messages").insert({
              user_id: user.id,
              role: "assistant",
              content: fullText.slice(0, 12_000),
            });
            if (error) console.error("save assistant message failed", error);
          }
          send({ type: "done" });
        } catch (error) {
          console.error("llm stream failed", error);
          send({ type: "error", message: friendlyLlmError(error).message });
        } finally {
          controller.close();
        }
      },
    });

    return new Response(stream, {
      headers: {
        ...corsHeaders,
        "Content-Type": "text/event-stream; charset=utf-8",
        "Cache-Control": "no-cache",
        Connection: "keep-alive",
      },
    });
  } catch (error) {
    return errorResponse(error);
  }
});
