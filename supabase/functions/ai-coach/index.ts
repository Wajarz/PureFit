// Edge Function: AI Coach PureFit (chat streaming lewat adapter callLLM).
//
// Request  (POST, Authorization: Bearer <access token user>):
//   { "message": "...", "timezone_offset_minutes": 420,
//     "water_ml": 1000, "burned_calories": 200,
//     "workouts_7d": [{ "type": "running", "minutes": 30, "calories": 250, "date": "..." }] }
// Response: text/event-stream dengan event JSON per baris `data:`
//   {"type":"delta","text":"..."} ...
//   {"type":"done","quota":{"plan":"free","used":3,"limit":10}}
//   atau {"type":"error","message":"..."}
//
// Riwayat chat dibaca & disimpan di tabel chat_messages, konteks pengguna
// (profil, catatan makan 7 hari, tren berat, meal plan aktif) dibaca dari
// database. Angka kalori, gizi, dan kalori terbakar dihitung mesin hitung
// lewat tool use (tools.ts), bukan ditebak LLM.
//
// Kontrol biaya (Tahap 5): token setiap request dicatat di ai_usage, kuota
// harian per paket (rate_limit.ts), hanya 6 pesan terakhir dikirim utuh dan
// sisanya diringkas (memory.ts), pertanyaan umum memakai cache jawaban
// (answer_cache.ts), dan batas biaya harian opsional (AI_DAILY_BUDGET_USD).
// Provider & model dipilih lewat secret LLM_PROVIDER dan LLM_MODEL.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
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
import { type FoodItem, randomSeed, SeededRandom } from "../_shared/engine/mod.ts";
import { enforceRateLimit } from "../_shared/rate_limit.ts";
import { EMPTY_USAGE, enforceDailyBudget, recordUsage, serviceClient } from "../_shared/usage.ts";
import { buildGenericRequest, lookupCachedAnswer, questionKey, storeCachedAnswer } from "./answer_cache.ts";
import { buildUserContext, parseWorkouts } from "./context.ts";
import { runCoachTurn } from "./loop.ts";
import {
  type ChatRow,
  HISTORY_WINDOW,
  loadMemory,
  pendingForSummary,
  renderMemoryBlock,
  shouldSummarize,
  splitHistory,
  toLlmHistory,
  updateMemory,
} from "./memory.ts";
import { buildSystemBlocks, REFUSAL_MESSAGE, TRUNCATED_NOTE } from "./prompt.ts";
import { COACH_TOOLS, executeTool, type ToolContext } from "./tools.ts";

const MAX_MESSAGE_LENGTH = 1000;

type Send = (payload: Record<string, unknown>) => void;

async function loadHistoryRows(supabase: SupabaseClient, userId: string): Promise<ChatRow[]> {
  const { data, error } = await supabase
    .from("chat_messages")
    .select("role, content, created_at")
    .eq("user_id", userId)
    .order("created_at", { ascending: false })
    .limit(HISTORY_WINDOW);
  if (error) {
    console.error("load history failed", error);
    return [];
  }
  return ((data ?? []) as ChatRow[]).reverse();
}

async function saveChat(
  supabase: SupabaseClient,
  userId: string,
  role: "user" | "assistant",
  content: string,
): Promise<void> {
  const { error } = await supabase
    .from("chat_messages")
    .insert({ user_id: userId, role, content: content.slice(0, 12_000) });
  if (error) console.error(`save ${role} message failed`, error);
}

/** Catatan untuk jawaban yang ditolak atau terpotong (null jika normal). */
function finishNote(result: LlmResult | null, text: string): string | null {
  if (result?.stopReason === "refusal") return REFUSAL_MESSAGE;
  if (result?.stopReason === "max_tokens") return text.trim() ? TRUNCATED_NOTE : REFUSAL_MESSAGE;
  return null;
}

/** Respons SSE; galat di tengah stream dikirim sebagai event `error`. */
function sseResponse(run: (send: Send) => Promise<void>): Response {
  const encoder = new TextEncoder();
  const stream = new ReadableStream<Uint8Array>({
    async start(controller) {
      const send: Send = (payload) => controller.enqueue(encoder.encode(`data: ${JSON.stringify(payload)}\n\n`));
      try {
        await run(send);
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
}

const noTools = () => Promise.reject(new Error("tool tidak tersedia"));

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
    const admin = serviceClient();
    await enforceDailyBudget(admin);

    // 1. Pertanyaan umum yang sudah ada di cache: tanpa LLM, tanpa kuota.
    const cacheKey = admin ? questionKey(message) : null;
    if (admin && cacheKey) {
      const cached = await lookupCachedAnswer(admin, cacheKey, target);
      if (cached) {
        return sseResponse(async (send) => {
          await saveChat(supabase, user.id, "user", message);
          send({ type: "delta", text: cached.answer });
          await saveChat(supabase, user.id, "assistant", cached.answer);
          await recordUsage(admin, {
            userId: user.id,
            kind: "cache_hit",
            provider: target.provider,
            model: target.model,
            usage: EMPTY_USAGE,
            llmCalls: 0,
          });
          send({ type: "done", cached: true });
        });
      }
    }

    const quota = await enforceRateLimit(supabase, user.id, "chat", {
      timezoneOffsetMinutes: snapshot.timezoneOffsetMinutes,
    });
    const call = (request: Parameters<typeof callLLM>[0]) => callLLM(request, target);

    // 2. Pertanyaan umum baru: dijawab tanpa data pribadi lalu disimpan ke cache.
    if (admin && cacheKey) {
      await saveChat(supabase, user.id, "user", message);
      return sseResponse(async (send) => {
        let fullText = "";
        const turn = await runCoachTurn(buildGenericRequest(message, coachMaxTokens()), {
          call,
          executeTool: noTools,
          onText: (text) => {
            fullText += text;
            send({ type: "delta", text });
          },
        });
        const note = finishNote(turn.final, fullText);
        if (note) {
          const text = fullText.trim() ? `\n\n${note}` : note;
          fullText += text;
          send({ type: "delta", text });
        } else if (turn.final?.stopReason === "end" && fullText.trim()) {
          await storeCachedAnswer(admin, cacheKey, message, fullText, target);
        }
        if (fullText.trim()) await saveChat(supabase, user.id, "assistant", fullText);
        await recordUsage(admin, {
          userId: user.id,
          kind: "cache_fill",
          provider: target.provider,
          model: turn.final?.model ?? target.model,
          usage: turn.usage,
          llmCalls: turn.rounds,
          stopReason: turn.final?.rawStopReason,
        });
        send({ type: "done", quota });
      });
    }

    // 3. Pertanyaan personal: konteks pengguna, memori, 6 pesan terakhir, tool.
    const [{ text: context, data }, rows, memory] = await Promise.all([
      buildUserContext(supabase, user.id, snapshot),
      loadHistoryRows(supabase, user.id),
      loadMemory(supabase, user.id),
    ]);
    const { recent, older } = splitHistory(rows);
    const pending = pendingForSummary(older, memory);

    await saveChat(supabase, user.id, "user", message);

    const messages: LlmMessage[] = [...toLlmHistory(recent), { role: "user", content: message }];
    const { system, risky } = buildSystemBlocks(context, message, renderMemoryBlock(memory?.summary ?? ""));
    const effort = coachEffort();

    // Pesan berisiko tidak diberi tool: jawaban fokus empati, tanpa angka.
    const tools = risky ? undefined : COACH_TOOLS;
    let savedPlanId: string | null = null;
    const toolContext: ToolContext = {
      data,
      random: new SeededRandom(randomSeed()),
      savePlan: async ({ days, targetCalories, plan }) => {
        const summary = plan.hari
          .map((day) => `Hari ${day.hari}: ${day.menu.map((m) => m.menu).join("; ")}`)
          .join(" | ")
          .slice(0, 2000);
        const { data: row, error } = await supabase
          .from("meal_plans")
          .insert({
            user_id: user.id,
            source: "coach",
            days,
            target_calories: targetCalories,
            plan,
            summary,
          })
          .select("id")
          .single();
        if (error) throw error;
        savedPlanId = row?.id ?? null;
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

    return sseResponse(async (send) => {
      let fullText = "";
      const turn = await runCoachTurn(
        { system, messages, tools, maxTokens: coachMaxTokens(), effort },
        {
          call,
          executeTool: (toolCall) => executeTool(toolCall, toolContext),
          onText: (text) => {
            fullText += text;
            send({ type: "delta", text });
          },
        },
      );

      const note = finishNote(turn.final, fullText);
      if (note) {
        const text = fullText.trim() ? `\n\n${note}` : note;
        fullText += text;
        send({ type: "delta", text });
      }
      if (fullText.trim()) {
        await saveChat(supabase, user.id, "assistant", fullText);
        // Penjelasan meal plan disimpan bersama rencananya, tidak dibuat ulang.
        if (savedPlanId && admin && !note) {
          const { error } = await admin
            .from("meal_plans")
            .update({ explanation: fullText.slice(0, 6000) })
            .eq("id", savedPlanId);
          if (error) console.error("save meal plan explanation failed", error);
        }
      }
      if (turn.final) {
        await recordUsage(admin, {
          userId: user.id,
          kind: "chat",
          provider: turn.final.provider,
          model: turn.final.model,
          usage: turn.usage,
          llmCalls: turn.rounds,
          tools: turn.toolCalls.map((t) => (t.isError ? `${t.name}!` : t.name)),
          risky,
          stopReason: turn.final.rawStopReason,
        });
      }
      send({ type: "done", quota });

      // Ringkasan riwayat sesekali, setelah jawaban selesai dikirim.
      if (admin && shouldSummarize(pending)) {
        try {
          const result = await updateMemory(admin, user.id, memory, pending, call);
          if (result) {
            await recordUsage(admin, {
              userId: user.id,
              kind: "summary",
              provider: result.provider,
              model: result.model,
              usage: result.usage,
              llmCalls: 1,
              stopReason: result.rawStopReason,
            });
          }
        } catch (error) {
          console.error("update coach memory failed", error);
        }
      }
    });
  } catch (error) {
    return errorResponse(error);
  }
});
