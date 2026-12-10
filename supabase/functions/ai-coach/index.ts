// Edge Function: AI Coach PureFit (chat streaming dengan Claude).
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

import {
  Anthropic,
  CLAUDE_MODEL,
  createAnthropic,
  FALLBACK_BETA,
  friendlyAnthropicError,
} from "../_shared/anthropic.ts";
import { requireUser } from "../_shared/auth.ts";
import {
  clampNumber,
  corsHeaders,
  errorResponse,
  HttpError,
  readJson,
  sanitizeText,
} from "../_shared/http.ts";
import { enforceRateLimit } from "../_shared/rate_limit.ts";
import { buildUserContext } from "./context.ts";
import {
  COACH_SYSTEM_PROMPT,
  DIET_RISK_NOTE,
  REFUSAL_MESSAGE,
  RISK_SYSTEM_NOTE,
  riskKind,
} from "./prompt.ts";

const MAX_MESSAGE_LENGTH = 1000;
const HISTORY_LIMIT = 12;

type MessageParam = Anthropic.Beta.BetaMessageParam;

async function loadHistory(
  supabase: Parameters<typeof buildUserContext>[0],
  userId: string,
): Promise<MessageParam[]> {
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
  return rows.map((row) => ({
    role: row.role === "assistant" ? "assistant" : "user",
    content: row.content.slice(0, 4000),
  }));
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

    const anthropic = createAnthropic();
    await enforceRateLimit(supabase, user.id, "chat");

    const [context, history] = await Promise.all([
      buildUserContext(supabase, user.id, snapshot),
      loadHistory(supabase, user.id),
    ]);

    const { error: saveUserError } = await supabase
      .from("chat_messages")
      .insert({ user_id: user.id, role: "user", content: message });
    if (saveUserError) console.error("save user message failed", saveUserError);

    const messages: MessageParam[] = [
      ...history,
      { role: "user", content: message },
    ];
    const kind = riskKind(message);
    if (kind) {
      // Pesan sistem di tengah percakapan: instruksi operator tambahan
      // tanpa mengubah system prompt utama.
      messages.push({ role: "system", content: kind === "diet_risk" ? DIET_RISK_NOTE : RISK_SYSTEM_NOTE });
    }

    const encoder = new TextEncoder();
    const stream = new ReadableStream<Uint8Array>({
      async start(controller) {
        const send = (payload: Record<string, unknown>) =>
          controller.enqueue(encoder.encode(`data: ${JSON.stringify(payload)}\n\n`));

        let fullText = "";
        try {
          const claudeStream = anthropic.beta.messages.stream({
            model: CLAUDE_MODEL,
            max_tokens: 16000,
            betas: [FALLBACK_BETA],
            fallbacks: "default",
            // Chat santai: effort rendah agar respons cepat.
            output_config: { effort: "low" },
            system: [
              { type: "text", text: COACH_SYSTEM_PROMPT },
              { type: "text", text: context },
            ],
            messages,
          });

          for await (const event of claudeStream) {
            if (
              event.type === "content_block_delta" &&
              event.delta.type === "text_delta"
            ) {
              fullText += event.delta.text;
              send({ type: "delta", text: event.delta.text });
            }
          }

          const finalMessage = await claudeStream.finalMessage();
          if (finalMessage.stop_reason === "refusal") {
            console.warn("refusal", finalMessage.stop_details);
            const note = fullText.trim() ? `\n\n${REFUSAL_MESSAGE}` : REFUSAL_MESSAGE;
            fullText += note;
            send({ type: "delta", text: note });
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
          console.error("claude stream failed", error);
          send({ type: "error", message: friendlyAnthropicError(error).message });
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
