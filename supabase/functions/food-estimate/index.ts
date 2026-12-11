// Edge Function: perkiraan kalori & makro dari nama makanan + porsi (Claude).
//
// Request  (POST, Authorization: Bearer <access token user>):
//   { "name": "seblak", "grams": 300 }   // grams opsional
// Response: { "name", "portion_label", "grams", "calories", "protein", "carbs", "fat" }
//   atau { "error": "..." } dengan status 4xx/5xx.

import { createAnthropic, ESTIMATE_MODEL, friendlyAnthropicError } from "../_shared/anthropic.ts";
import { requireUser } from "../_shared/auth.ts";
import {
  corsHeaders,
  errorResponse,
  HttpError,
  jsonResponse,
  readJson,
  sanitizeText,
} from "../_shared/http.ts";
import { enforceRateLimit } from "../_shared/rate_limit.ts";
import {
  checkEstimate,
  ESTIMATE_SCHEMA,
  ESTIMATE_SYSTEM_PROMPT,
  estimateUserText,
} from "./estimate.ts";

const NOT_RECOGNIZED = "AI belum bisa memperkirakan makanan ini. Coba tulis nama yang lebih jelas, atau isi kalorinya sendiri.";

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }
  if (req.method !== "POST") {
    return errorResponse(new HttpError(405, "Metode tidak didukung."));
  }

  try {
    const { supabase, user } = await requireUser(req);
    const body = await readJson(req, 4_000);

    const name = sanitizeText(body.name, 101).replace(/\s+/g, " ");
    if (name.length < 2) throw new HttpError(400, "Nama makanan terlalu pendek.");
    if (name.length > 100) throw new HttpError(400, "Nama makanan maksimal 100 karakter.");
    const g = typeof body.grams === "number" ? body.grams : NaN;
    const grams = g >= 1 && g <= 3000 ? g : null;

    const anthropic = createAnthropic();
    // Berbagi kuota per jam dengan chat AI Coach (kind 'chat', tanpa migrasi baru).
    await enforceRateLimit(supabase, user.id, "chat");

    let response;
    try {
      response = await anthropic.messages.create({
        model: ESTIMATE_MODEL,
        max_tokens: 4000,
        output_config: {
          effort: "low",
          format: { type: "json_schema", schema: ESTIMATE_SCHEMA },
        },
        system: ESTIMATE_SYSTEM_PROMPT,
        messages: [{ role: "user", content: estimateUserText(name, grams) }],
      });
    } catch (error) {
      console.error("food estimate failed", error);
      throw friendlyAnthropicError(error);
    }

    if (response.stop_reason !== "end_turn") {
      console.warn("food estimate stop", response.stop_reason);
      throw new HttpError(422, NOT_RECOGNIZED);
    }
    const text = response.content
      .map((block) => (block.type === "text" ? block.text : ""))
      .join("");
    let raw: unknown;
    try {
      raw = JSON.parse(text);
    } catch {
      throw new HttpError(422, NOT_RECOGNIZED);
    }
    const estimate = checkEstimate(raw, name, grams);
    if (!estimate) throw new HttpError(422, NOT_RECOGNIZED);
    return jsonResponse(estimate);
  } catch (error) {
    return errorResponse(error);
  }
});
