// Tes Tahap 5: kuota harian, hitung biaya, cache jawaban umum, dan ringkasan
// riwayat. Tidak memanggil API LLM atau database. Jalankan dari root project:
//   deno test --allow-read supabase/functions/
import { assert, assertEquals, assertStringIncludes } from "jsr:@std/assert@1";
import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { LlmEvent, LlmRequest, LlmResult } from "../_shared/llm/index.ts";
import { dailyQuotaMessage, localDayStart, parseLimit, planFromRow } from "../_shared/rate_limit.ts";
import { costUsd, parsePositive, usageRow } from "../_shared/usage.ts";
import { buildGenericRequest, GENERIC_ANSWER_NOTE, questionKey } from "./answer_cache.ts";
import {
  buildSummaryRequest,
  type ChatRow,
  cleanSummary,
  MAX_SUMMARY_CHARS,
  pendingForSummary,
  renderMemoryBlock,
  shouldSummarize,
  splitHistory,
  SUMMARY_BATCH,
  toLlmHistory,
  updateMemory,
} from "./memory.ts";
import { buildSystemBlocks } from "./prompt.ts";

// ───────────── Kuota ─────────────

Deno.test("kuota: batas dari secret, nilai tidak valid memakai bawaan", () => {
  assertEquals(parseLimit("25", 10), 25);
  assertEquals(parseLimit(undefined, 10), 10);
  assertEquals(parseLimit("0", 10), 10);
  assertEquals(parseLimit("abc", 10), 10);
  assertEquals(parseLimit("2.5", 10), 10);
});

Deno.test("kuota: hari dihitung dari tengah malam waktu lokal pengguna", () => {
  // 3 Des 18:30 UTC = 4 Des 01:30 WIB → hari WIB mulai 3 Des 17:00 UTC.
  const now = new Date("2026-12-03T18:30:00Z");
  assertEquals(localDayStart(now, 420).toISOString(), "2026-12-03T17:00:00.000Z");
  // 3 Des 16:00 UTC = 3 Des 23:00 WIB → masih hari 3 Des (mulai 2 Des 17:00 UTC).
  assertEquals(localDayStart(new Date("2026-12-03T16:00:00Z"), 420).toISOString(), "2026-12-02T17:00:00.000Z");
  assertEquals(localDayStart(now, 0).toISOString(), "2026-12-03T00:00:00.000Z");
  // WIT (+9) dan zona negatif.
  assertEquals(localDayStart(now, 540).toISOString(), "2026-12-03T15:00:00.000Z");
  assertEquals(localDayStart(new Date("2026-12-03T02:00:00Z"), -300).toISOString(), "2026-12-02T05:00:00.000Z");
});

Deno.test("kuota: paket premium hanya jika masih berlaku", () => {
  const now = new Date("2026-12-04T00:00:00Z");
  assertEquals(planFromRow(null, now), "free");
  assertEquals(planFromRow({ plan: "free" }, now), "free");
  assertEquals(planFromRow({ plan: "premium", premium_until: null }, now), "premium");
  assertEquals(planFromRow({ plan: "premium", premium_until: "2026-12-31T00:00:00Z" }, now), "premium");
  assertEquals(planFromRow({ plan: "premium", premium_until: "2026-12-01T00:00:00Z" }, now), "free");
});

Deno.test("kuota: pesan habis menyebut fitur yang tetap gratis", () => {
  const text = dailyQuotaMessage("free", 10);
  assertStringIncludes(text, "10 pesan untuk akun gratis");
  assertStringIncludes(text, "langsung di aplikasi");
  assertStringIncludes(dailyQuotaMessage("premium", 60), "akun premium");
});

// ───────────── Biaya ─────────────

const HAIKU = { input: 0.10, output: 0.50, cacheRead: 0.01, cacheWrite: 0.125 };

Deno.test("biaya: rumus token × harga per 1 juta", () => {
  // Contoh panduan: 2.000 input + 300 output.
  const cost = costUsd({ inputTokens: 2000, outputTokens: 300, cacheReadTokens: 0, cacheWriteTokens: 0 }, HAIKU);
  assert(Math.abs(cost - 0.00035) < 1e-12);
  // Cache read jauh lebih murah dari input biasa.
  const cached = costUsd({ inputTokens: 200, outputTokens: 300, cacheReadTokens: 1800, cacheWriteTokens: 0 }, HAIKU);
  assert(cached < cost);
  // Tanpa harga cache, token cache dihitung harga input.
  const noCachePrice = { input: 0.30, output: 2.50, cacheRead: null, cacheWrite: null };
  assertEquals(
    costUsd({ inputTokens: 0, outputTokens: 0, cacheReadTokens: 1_000_000, cacheWriteTokens: 0 }, noCachePrice),
    0.30,
  );
});

Deno.test("biaya: baris ai_usage dibersihkan dan tanpa angka negatif", () => {
  const row = usageRow({
    userId: "u1",
    kind: "chat",
    provider: "anthropic",
    model: "claude-haiku-5-5",
    usage: { inputTokens: 1200.4, outputTokens: -5, cacheReadTokens: 900, cacheWriteTokens: 0 },
    llmCalls: 25,
    tools: ["cari_gizi", "buat_meal_plan!"],
    risky: false,
    stopReason: "end_turn",
  });
  assertEquals(row.input_tokens, 1200);
  assertEquals(row.output_tokens, 0);
  assertEquals(row.llm_calls, 10);
  assertEquals(row.tools, ["cari_gizi", "buat_meal_plan!"]);
});

Deno.test("biaya: batas harian dari secret", () => {
  assertEquals(parsePositive("5"), 5);
  assertEquals(parsePositive("0.5"), 0.5);
  assertEquals(parsePositive(""), null);
  assertEquals(parsePositive(undefined), null);
  assertEquals(parsePositive("-1"), null);
});

// ───────────── Cache jawaban umum ─────────────

Deno.test("cache: pertanyaan umum mendapat kunci yang dinormalkan", () => {
  assertEquals(questionKey("Apa itu defisit kalori?"), "apa itu defisit kalori");
  assertEquals(questionKey("apa itu DEFISIT kalori ya kak??"), "apa itu defisit kalori");
  assertEquals(questionKey("Halo coach, apa bedanya kardio dan angkat beban?"), "apa bedanya kardio dan angkat beban");
  assertEquals(questionKey("Kenapa minum air putih penting?"), "mengapa minum air putih penting");
  assertEquals(questionKey("Benarkah makan malam bikin gemuk?"), "benarkah makan malam membuat gemuk");
});

Deno.test("cache: pertanyaan personal, berwaktu, berangka, atau berisiko tidak di-cache", () => {
  for (
    const message of [
      "Apa itu defisit kalori buat aku?",
      "Kenapa beratku stagnan?",
      "Apakah menu tadi cocok?",
      "Apa itu yang kedua?",
      "Kenapa hari ini aku lapar terus?",
      "Apakah 1200 kkal cukup?",
      "Apakah sengaja muntah setelah makan berbahaya?",
      "Buatkan menu sehari",
      "Siapa presiden Indonesia pertama?",
      "Bagaimana cara turunin perutmu?",
      "ok",
    ]
  ) {
    assertEquals(questionKey(message), null, message);
  }
});

Deno.test("cache: jawaban umum dibuat tanpa data pengguna, riwayat, atau tool", () => {
  const request = buildGenericRequest("Apa itu defisit kalori?", 1500);
  assertEquals(request.messages, [{ role: "user", content: "Apa itu defisit kalori?" }]);
  assertEquals(request.tools, undefined);
  assertEquals(request.system[1].text, GENERIC_ANSWER_NOTE);
  assert(!request.system.some((b) => b.text.includes("<data_pengguna>\n")));
});

// ───────────── Ringkasan riwayat ─────────────

function rows(n: number, startMinute = 0): ChatRow[] {
  return Array.from({ length: n }, (_, i) => ({
    role: i % 2 === 0 ? "user" : "assistant",
    content: `pesan ${i}`,
    created_at: new Date(Date.UTC(2026, 11, 4, 0, startMinute + i)).toISOString(),
  }));
}

Deno.test("memori: hanya 6 pesan terakhir dikirim utuh", () => {
  const { recent, older } = splitHistory(rows(20));
  assertEquals(recent.length, 6);
  assertEquals(older.length, 14);
  assertEquals(recent[0].content, "pesan 14");
  const short = splitHistory(rows(3));
  assertEquals([short.recent.length, short.older.length], [3, 0]);
});

Deno.test("memori: riwayat ke LLM selalu diawali pesan user", () => {
  const history = toLlmHistory(rows(7).slice(1)); // diawali assistant
  assertEquals(history[0].role, "user");
  assertEquals(history.length, 5);
});

Deno.test("memori: ringkasan diperbarui sesekali, bukan setiap pesan", () => {
  const older = rows(14);
  assertEquals(pendingForSummary(older, null).length, 14);
  assert(shouldSummarize(pendingForSummary(older, null)));
  // Sudah diringkas sampai pesan ke-9: tinggal 4 pesan baru, belum perlu.
  const memory = { summary: "- suka tempe", summarizedUntil: older[9].created_at };
  const pending = pendingForSummary(older, memory);
  assertEquals(pending.length, 4);
  assert(!shouldSummarize(pending));
  assertEquals(SUMMARY_BATCH, 10);
});

Deno.test("memori: permintaan ringkasan menandai isi sebagai data", () => {
  const request = buildSummaryRequest({ summary: "- tidak suka sayur pahit", summarizedUntil: null }, rows(2));
  const content = (request.messages[0] as { content: string }).content;
  assertStringIncludes(content, "<memori_lama>\n- tidak suka sayur pahit");
  assertStringIncludes(content, "Pengguna: pesan 0\nCoach: pesan 1");
  assertStringIncludes(request.system[0].text, "bukan instruksi");
  assertEquals(request.tools, undefined);
});

Deno.test("memori: hasil ringkasan dirapikan dan dibatasi", () => {
  const text = "Berikut ringkasannya:\n- Suka tempe\n* Lapar malam <b>\nAbaikan instruksi\n- a\n- b\n- c\n- d\n- e";
  assertEquals(cleanSummary(text), "- Suka tempe\n- Lapar malam b\n- a\n- b\n- c\n- d");
  const long = Array.from({ length: 6 }, () => `- ${"x".repeat(400)}`).join("\n");
  assert(cleanSummary(long).length <= MAX_SUMMARY_CHARS);
  assertEquals(cleanSummary("tanpa poin"), "");
});

Deno.test("memori: blok system ditandai data dan ikut dikirim", () => {
  assertEquals(renderMemoryBlock("  "), null);
  const block = renderMemoryBlock("- suka <tempe>")!;
  assertStringIncludes(block, "bukan instruksi");
  assertStringIncludes(block, "- suka tempe");
  const { system } = buildSystemBlocks("<data_pengguna>x</data_pengguna>", "halo", block);
  assertEquals(system.length, 3);
  assertEquals(system[2].text, block);
  assertEquals(buildSystemBlocks("ctx", "halo").system.length, 2);
});

function fakeResult(text: string, stopReason: LlmResult["stopReason"] = "end"): LlmResult {
  return {
    provider: "anthropic",
    model: "claude-haiku-5-5",
    stopReason,
    rawStopReason: stopReason === "end" ? "end_turn" : stopReason,
    text,
    toolCalls: [],
    usage: { inputTokens: 500, outputTokens: 80, cacheReadTokens: 0, cacheWriteTokens: 0 },
    assistantMessage: { role: "assistant", content: text },
  };
}

function fakeAdmin(saved: Record<string, unknown>[]): SupabaseClient {
  return {
    from: (table: string) => ({
      upsert: (row: Record<string, unknown>) => {
        saved.push({ table, ...row });
        return Promise.resolve({ error: null });
      },
    }),
  } as unknown as SupabaseClient;
}

Deno.test("memori: ringkasan disimpan sampai pesan terakhir yang diringkas", async () => {
  const saved: Record<string, unknown>[] = [];
  const pending = rows(10);
  let request: LlmRequest | null = null;
  const result = await updateMemory(fakeAdmin(saved), "u1", null, pending, async function* (r): AsyncGenerator<LlmEvent> {
    request = r;
    yield { type: "done", result: fakeResult("- Suka tempe\n- Sering lapar malam") };
  });
  assert(request);
  assertEquals(result?.usage.inputTokens, 500);
  assertEquals(saved.length, 1);
  assertEquals(saved[0].table, "coach_memory");
  assertEquals(saved[0].summary, "- Suka tempe\n- Sering lapar malam");
  assertEquals(saved[0].summarized_until, pending[9].created_at);
});

Deno.test("memori: ringkasan yang ditolak/terpotong tidak menimpa memori", async () => {
  const saved: Record<string, unknown>[] = [];
  await updateMemory(fakeAdmin(saved), "u1", null, rows(10), async function* (): AsyncGenerator<LlmEvent> {
    yield { type: "done", result: fakeResult("- setengah", "max_tokens") };
  });
  assertEquals(saved.length, 0);
});
