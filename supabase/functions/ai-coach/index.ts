// Edge Function: AI Coach PureFit (chat streaming lewat adapter callLLM).
//
// Request  (POST, Authorization: Bearer <access token user>):
//   { "message": "...", "timezone_offset_minutes": 420,
//     "water_ml": 1000, "burned_calories": 200,
//     "workouts_7d": [{ "type": "running", "minutes": 30, "calories": 250, "date": "..." }] }
// Response: text/event-stream dengan event JSON per baris `data:`
//   {"type":"delta","text":"..."} ... {"type":"done"}
//   atau {"type":"error","message":"..."}
//
// Riwayat chat dibaca & disimpan di tabel chat_messages, konteks pengguna
// (profil, catatan makan 7 hari, tren berat, meal plan aktif) dibaca dari
// database. Angka kalori, gizi, dan kalori terbakar dihitung mesin hitung
// lewat tool use (tools.ts), bukan ditebak LLM.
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
  llmTarget,
} from "../_shared/llm/index.ts";
import { type FoodItem, randomSeed, SeededRandom } from "../_shared/engine/mod.ts";
import { enforceRateLimit } from "../_shared/rate_limit.ts";
import { buildUserContext, parseWorkouts } from "./context.ts";
import { runCoachTurn } from "./loop.ts";
import { buildSystemBlocks, REFUSAL_MESSAGE, TRUNCATED_NOTE } from "./prompt.ts";
import { COACH_TOOLS, executeTool, type ToolContext } from "./tools.ts";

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
      workouts: parseWorkouts(body.workouts_7d),
    };

    const target = llmTarget();
    assertLlmConfigured(target);
    await enforceRateLimit(supabase, user.id, "chat");

    const [{ text: context, data }, history] = await Promise.all([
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

    // Pesan berisiko tidak diberi tool: jawaban fokus empati, tanpa angka.
    const tools = risky ? undefined : COACH_TOOLS;
    const toolContext: ToolContext = {
      data,
      random: new SeededRandom(randomSeed()),
      savePlan: async ({ days, targetCalories, plan }) => {
        const summary = plan.hari
          .map((day) => `Hari ${day.hari}: ${day.menu.map((m) => m.menu).join("; ")}`)
          .join(" | ")
          .slice(0, 2000);
        const { error } = await supabase.from("meal_plans").insert({
          user_id: user.id,
          source: "coach",
          days,
          target_calories: targetCalories,
          plan,
          summary,
        });
        if (error) throw error;
      },
      searchFoods: async (name) => {
        const pattern = `%${name.replace(/[%_,()\\]/g, "").slice(0, 60)}%`;
        const { data: rows, error } = await supabase
          .from("food_items")
          .select(
            "slug, name, category, aliases, serving_label, serving_size, serving_unit, calories_per_100, protein_per_100, carbs_per_100, fat_per_100",
          )
          .ilike("name", pattern)
          .limit(3);
        if (error) {
          console.error("search food_items failed", error);
          return [];
        }
        return (rows ?? []).map((row): FoodItem => ({
          id: row.slug ?? row.name,
          name: row.name,
          category: row.category,
          aliases: row.aliases ?? [],
          servingLabel: row.serving_label,
          servingSize: Number(row.serving_size),
          unit: row.serving_unit,
          caloriesPer100: Number(row.calories_per_100),
          proteinPer100: Number(row.protein_per_100),
          carbsPer100: Number(row.carbs_per_100),
          fatPer100: Number(row.fat_per_100),
        }));
      },
    };

    const encoder = new TextEncoder();
    const stream = new ReadableStream<Uint8Array>({
      async start(controller) {
        const send = (payload: Record<string, unknown>) =>
          controller.enqueue(encoder.encode(`data: ${JSON.stringify(payload)}\n\n`));

        let fullText = "";
        try {
          const turn = await runCoachTurn(
            { system, messages, tools, maxTokens: coachMaxTokens(), effort },
            {
              call: (request) => callLLM(request, target),
              executeTool: (call) => executeTool(call, toolContext),
              onText: (text) => {
                fullText += text;
                send({ type: "delta", text });
              },
            },
          );
          const result = turn.final;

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
              llm_calls: turn.rounds,
              tools: turn.toolCalls.map((t) => (t.isError ? `${t.name}!` : t.name)),
              input_tokens: turn.usage.inputTokens,
              output_tokens: turn.usage.outputTokens,
              cache_read_tokens: turn.usage.cacheReadTokens,
              cache_write_tokens: turn.usage.cacheWriteTokens,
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
