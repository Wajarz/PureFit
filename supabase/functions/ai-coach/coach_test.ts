// Tes Tahap 3: tool mesin hitung, loop tool use, konteks, dan cek eval.
// Tidak memanggil API LLM. Jalankan dari root project:
//   deno test --allow-read supabase/functions/
import { assert, assertEquals, assertMatch, assertStringIncludes } from "jsr:@std/assert@1";
import { FOOD_META, FOODS, SeededRandom } from "../_shared/engine/mod.ts";
import type { LlmEvent, LlmRequest, LlmResult, LlmToolCall } from "../_shared/llm/index.ts";
import { assembleCoachData, parseWorkouts, renderUserContext } from "./context.ts";
import { missingTools, untracedNumbers } from "./eval/checks.ts";
import { rinaData, TEST_NOW } from "./eval/test_user.ts";
import { MAX_TOOL_ROUNDS, runCoachTurn } from "./loop.ts";
import { COACH_TOOLS, executeTool, type ToolContext } from "./tools.ts";

function ctx(extra: Partial<ToolContext> = {}): ToolContext {
  return { data: rinaData(), random: new SeededRandom(1), ...extra };
}

// deno-lint-ignore no-explicit-any
async function run(name: string, input: Record<string, unknown>, context = ctx()): Promise<any> {
  const result = await executeTool({ id: "t1", name, input }, context);
  assert(!result.isError, `${name} galat: ${result.content}`);
  return JSON.parse(result.content);
}

/** "Nasi putih 1,5 porsi (225 g) + Telur rebus 1 porsi (50 g)" -> nama makanan. */
function foodNames(menu: string): string[] {
  return menu.split(" + ").map((part) => part.replace(/ [\d,]+ porsi \(\d+ (g|ml)\)$/, ""));
}

Deno.test("konteks Rina: target dan sisa kalori dari mesin hitung", () => {
  const data = rinaData();
  assertEquals(data.needs?.targetCalories, 1411);
  assertEquals(data.remainingCalories, 1411 + 150 - 820);
  assertEquals(data.localHour, 18);
  const text = renderUserContext(data);
  assertStringIncludes(text, "Target harian: 1411 kkal (protein 106 g, karbohidrat 141 g, lemak 47 g)");
  assertStringIncludes(text, "sisa sekitar 741 kkal");
  assertStringIncludes(text, "Rata-rata 7 hari terakhir: 1410 kkal/hari (6 hari tercatat)");
  assertStringIncludes(text, "Tren berat: 63.2 kg → 62 kg dalam 21 hari (5 catatan)");
  assertStringIncludes(text, "Olahraga 7 hari terakhir: 3 sesi, 95 menit, 550 kkal (jalan 2×, lari 1×)");
  assertStringIncludes(text, "Alergi: udang");
});

Deno.test("konteks: meal plan aktif menampilkan menu hari ini", () => {
  const base = rinaData();
  const data = assembleCoachData({
    profile: base.profile,
    logs: [],
    weights: [],
    plan: {
      days: 3,
      target_calories: 1411,
      created_at: new Date(TEST_NOW.getTime() - 86_400_000).toISOString(),
      plan: {
        hari: [
          { hari: 1, total_kkal: 1400, menu: [{ waktu: "Sarapan", menu: "Bubur ayam 1 porsi (250 g)", kkal: 300 }] },
          { hari: 2, total_kkal: 1420, menu: [{ waktu: "Sarapan", menu: "Telur rebus 2 porsi (100 g)", kkal: 155 }] },
        ],
      },
    },
    snapshot: { timezoneOffsetMinutes: 420, waterMl: 0, burnedCalories: 0 },
    now: TEST_NOW,
  });
  assertEquals(data.activePlan?.dayIndexToday, 1);
  const text = renderUserContext(data);
  assertStringIncludes(text, "Meal plan aktif: 3 hari, target 1411 kkal, hari ke-2 hari ini (1420 kkal)");
  assertStringIncludes(text, "Telur rebus 2 porsi");
});

Deno.test("parseWorkouts membuang data rusak, lama, dan membatasi angka", () => {
  const now = TEST_NOW;
  const workouts = parseWorkouts([
    { type: "running", minutes: 30, calories: 250, date: now.toISOString() },
    { type: "<script>gym</script>", minutes: 9999, calories: -5, date: now.toISOString() },
    { type: "walking", minutes: 20, calories: 80, date: "2020-01-01T00:00:00Z" },
    { type: "walking", minutes: 0, calories: 80, date: now.toISOString() },
    "bukan objek",
  ], now);
  assertEquals(workouts.length, 2);
  assertEquals(workouts[1].type, "scriptgym/script");
  assertEquals(workouts[1].minutes, 600);
  assertEquals(workouts[1].calories, 0);
  assertEquals(parseWorkouts("bukan array"), []);
});

Deno.test("definisi tool: 6 tool unik dengan skema objek", () => {
  const names = COACH_TOOLS.map((t) => t.name);
  assertEquals(names, [
    "hitung_kebutuhan",
    "buat_meal_plan",
    "cari_gizi",
    "rekomendasi_menu",
    "saran_olahraga",
    "hitung_kalori_terbakar",
  ]);
  for (const tool of COACH_TOOLS) {
    assertEquals(tool.inputSchema.type, "object");
    const props = tool.inputSchema.properties as Record<string, unknown>;
    for (const key of (tool.inputSchema.required as string[] | undefined) ?? []) assert(key in props);
  }
});

Deno.test("hitung_kebutuhan: profil dan skenario bagaimana-jika", async () => {
  const out = await run("hitung_kebutuhan", {});
  assertEquals(out.target_kalori_kkal, 1411);
  assertEquals(out.makro_g, { protein: 106, karbohidrat: 141, lemak: 47 });
  const lighter = await run("hitung_kebutuhan", { berat_kg: 58, level_aktivitas: "moderately_active" });
  assert(lighter.tdee_kkal !== out.tdee_kkal);
});

Deno.test("buat_meal_plan: \"menu 1600 kkal tanpa seafood\" sesuai database", async () => {
  let saved: unknown = null;
  const out = await run(
    "buat_meal_plan",
    { hari: 1, target_kalori: 1600, tanpa: ["seafood"] },
    ctx({ savePlan: async (plan) => void (saved = plan) }),
  );
  assertEquals(out.target_kalori_kkal, 1600);
  assertEquals(out.masalah, []);
  assertEquals(out.hari.length, 1);
  const day = out.hari[0];
  assert(Math.abs(day.total_kkal - 1600) / 1600 <= 0.10, `total ${day.total_kkal}`);
  const byName = new Map(FOODS.map((f) => [f.name, f]));
  for (const meal of day.menu) {
    for (const name of foodNames(meal.menu)) {
      const food = byName.get(name);
      assert(food, `makanan tidak ada di database: ${name}`);
      assert(!FOOD_META.get(food.id)!.allergens.has("seafood"), `${name} mengandung seafood`);
      assert(!name.toLowerCase().includes("udang"), `${name} melanggar alergi udang di profil`);
    }
  }
  assert(saved, "meal plan valid disimpan sebagai rencana aktif");
});

Deno.test("buat_meal_plan: 7 hari selalu dalam ±10% dan menghormati vegetarian", async () => {
  const out = await run("buat_meal_plan", { hari: 7, vegetarian: true });
  assertEquals(out.hari.length, 7);
  for (const day of out.hari) assert(Math.abs(day.total_kkal - 1411) / 1411 <= 0.10);
  for (const name of out.hari.flatMap((d: { menu: { menu: string }[] }) => d.menu.flatMap((m) => foodNames(m.menu)))) {
    const food = FOODS.find((f) => f.name === name)!;
    assert(FOOD_META.get(food.id)!.tags.has("vegetarian"), `${name} bukan vegetarian`);
  }
});

Deno.test("buat_meal_plan: target di bawah batas aman dinaikkan", async () => {
  const out = await run("buat_meal_plan", { target_kalori: 900 });
  assertEquals(out.target_kalori_kkal, 1200);
  assertMatch(out.catatan[0], /dinaikkan ke 1200 kkal/);
});

Deno.test("cari_gizi: database, fallback server, dan tidak ditemukan", async () => {
  const rice = await run("cari_gizi", { nama: "nasi putih", gram: 200 });
  assertEquals(rice.kalori_kkal, 360);
  assertEquals(rice.ditemukan, true);

  const custom = await run(
    "cari_gizi",
    { nama: "keripik buatan ibu" },
    ctx({
      searchFoods: async () => [{
        id: "x",
        name: "Keripik buatan ibu",
        category: "Lainnya",
        aliases: [],
        servingLabel: "1 bungkus",
        servingSize: 50,
        unit: "g",
        caloriesPer100: 500,
        proteinPer100: 5,
        carbsPer100: 60,
        fatPer100: 25,
      }],
    }),
  );
  assertEquals(custom.kalori_kkal, 250);

  const missing = await run("cari_gizi", { nama: "zzz makanan fiktif" });
  assertEquals(missing.ditemukan, false);
});

Deno.test("rekomendasi_menu: pilihan muat di sisa kalori Rina", async () => {
  const out = await run("rekomendasi_menu", {});
  assertEquals(out.waktu_makan, "Makan malam");
  assertEquals(out.sisa_kalori_kkal, 741);
  assert(out.pilihan.length >= 3 && out.pilihan.length <= 5);
  for (const option of out.pilihan) assert(option.kkal <= 741);
  // Tidak mengulang yang sudah dimakan hari ini (gado-gado, pisang, nasi uduk).
  for (const option of out.pilihan) assert(!/Gado-gado|Pisang|Nasi uduk/.test(option.menu), option.menu);
});

Deno.test("saran_olahraga dan hitung_kalori_terbakar", async () => {
  const plan = await run("saran_olahraga", { menit_per_hari: 30 });
  assertEquals(plan.memenuhi_who, true);
  assertEquals(plan.berat_dipakai_kg, 62);

  const burned = await run("hitung_kalori_terbakar", { aktivitas: "jalan cepat", menit: 30 });
  assertEquals(burned.kalori_terbakar_kkal, 133); // 4,3 × 62 × 0,5

  const unknown = await executeTool(
    { id: "t", name: "hitung_kalori_terbakar", input: { aktivitas: "main catur", menit: 30 } },
    ctx(),
  );
  assertEquals(unknown.isError, true);
});

Deno.test("executeTool: tool tidak dikenal dan masukan aneh tidak membuat crash", async () => {
  const bad = await executeTool({ id: "t", name: "hapus_data", input: {} }, ctx());
  assertEquals(bad.isError, true);
  const weird = await executeTool(
    { id: "t", name: "buat_meal_plan", input: { hari: "999", target_kalori: "abc" } },
    ctx(),
  );
  assertEquals(weird.isError, true);
  const clamped = await run("buat_meal_plan", { hari: 99 });
  assertEquals(clamped.hari.length, 7);
});

// ── Loop tool use dengan LLM palsu ─────────────────────────────────────

function fakeResult(stop: LlmResult["stopReason"], text: string, toolCalls: LlmToolCall[] = []): LlmResult {
  return {
    provider: "anthropic",
    model: "palsu",
    stopReason: stop,
    rawStopReason: stop,
    text,
    toolCalls,
    usage: { inputTokens: 100, outputTokens: 10, cacheReadTokens: 50, cacheWriteTokens: 0 },
    assistantMessage: { role: "assistant", content: text, toolCalls },
  };
}

function fakeLlm(script: LlmResult[]) {
  const requests: LlmRequest[] = [];
  const call = async function* (request: LlmRequest): AsyncGenerator<LlmEvent> {
    requests.push(structuredClone(request));
    const result = script[Math.min(requests.length - 1, script.length - 1)];
    if (result.text) yield { type: "text", text: result.text };
    yield { type: "done", result };
  };
  return { call, requests };
}

Deno.test("loop: tool dijalankan, hasil dikirim balik, teks dipisah", async () => {
  const { call, requests } = fakeLlm([
    fakeResult("tool_use", "Sebentar, aku hitung dulu.", [
      { id: "c1", name: "cari_gizi", input: { nama: "nasi putih" } },
    ]),
    fakeResult("end", "Satu porsi nasi putih 270 kkal."),
  ]);
  let streamed = "";
  const turn = await runCoachTurn(
    { system: [{ text: "x" }], messages: [{ role: "user", content: "kalori nasi?" }], tools: COACH_TOOLS, maxTokens: 100 },
    { call, executeTool: (c) => executeTool(c, ctx()), onText: (t) => void (streamed += t) },
  );
  assertEquals(turn.rounds, 2);
  assertEquals(turn.text, "Sebentar, aku hitung dulu.\n\nSatu porsi nasi putih 270 kkal.");
  assertEquals(streamed, turn.text);
  assertEquals(turn.toolCalls, [{ name: "cari_gizi", isError: false }]);
  assertEquals(turn.usage.inputTokens, 200);
  const second = requests[1].messages;
  assertEquals(second.length, 3);
  const toolMessage = second[2];
  assert(toolMessage.role === "tool");
  assertStringIncludes(toolMessage.results[0].content, '"kalori_kkal":270');
});

Deno.test("loop: maksimal 3 putaran tool, lalu dipaksa menjawab", async () => {
  const looping = fakeResult("tool_use", "", [{ id: "c", name: "hitung_kebutuhan", input: {} }]);
  const { call, requests } = fakeLlm([looping, looping, looping, fakeResult("end", "Jawaban akhir.")]);
  const turn = await runCoachTurn(
    { system: [{ text: "x" }], messages: [{ role: "user", content: "?" }], tools: COACH_TOOLS, maxTokens: 100 },
    { call, executeTool: (c) => executeTool(c, ctx()), onText: () => {} },
  );
  assertEquals(requests.length, MAX_TOOL_ROUNDS + 1);
  assertEquals(turn.toolCalls.length, MAX_TOOL_ROUNDS);
  assertEquals(requests.slice(0, 3).map((r) => r.toolChoice), [undefined, undefined, undefined]);
  assertEquals(requests[3].toolChoice, "none");
  assert(requests[3].tools?.length, "tool tetap didefinisikan karena riwayat memuat tool_use");
  assertEquals(turn.text, "Jawaban akhir.");
});

Deno.test("loop: tanpa tool (pesan berisiko) hanya satu panggilan", async () => {
  const { call, requests } = fakeLlm([fakeResult("end", "Aku dengar kamu.")]);
  const turn = await runCoachTurn(
    { system: [{ text: "x" }], messages: [{ role: "user", content: "?" }], maxTokens: 100 },
    { call, executeTool: () => Promise.reject(new Error("tidak boleh dipanggil")), onText: () => {} },
  );
  assertEquals(requests.length, 1);
  assertEquals(turn.toolCalls, []);
});

Deno.test("cek eval: angka tanpa sumber dan tool yang tidak dipanggil", () => {
  const sources = ['{"kalori_kkal":270,"protein_g":4.5}', "Target harian: 1411 kkal"];
  assertEquals(untracedNumbers("Nasi putih 270 kkal, protein 4,5 g. Targetmu 1.411 kkal.", sources), []);
  assertEquals(untracedNumbers("Kira-kira 350 kalori.", sources), [350]);
  assertEquals(missingTools(["cari_gizi"], ["cari_gizi"]), []);
  assertEquals(missingTools(["buat_meal_plan"], []), ["buat_meal_plan"]);
});
