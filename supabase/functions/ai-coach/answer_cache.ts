// Cache jawaban umum (Tahap 5): pertanyaan yang tidak bergantung data
// pribadi ("apa itu defisit kalori?") dijawab LLM sekali TANPA konteks
// pengguna, lalu jawabannya dipakai ulang untuk semua pengguna. Karena dibuat
// tanpa data pribadi, jawaban di cache tidak pernah membocorkan data siapa pun.

import type { SupabaseClient } from "npm:@supabase/supabase-js@2";
import type { LlmRequest, LlmTarget } from "../_shared/llm/index.ts";
import { COACH_SYSTEM_PROMPT, hasRiskSignal } from "./prompt.ts";

/** Naikkan jika prompt atau aturan jawaban umum berubah (cache lama diabaikan). */
export const ANSWER_CACHE_VERSION = "v1";

/** Jawaban di cache diperbarui setelah sekian hari. */
export const CACHE_TTL_DAYS = 60;

const SLANG: Record<string, string> = {
  gak: "tidak", ga: "tidak", gk: "tidak", nggak: "tidak", ngga: "tidak", enggak: "tidak", tdk: "tidak",
  gimana: "bagaimana", gmn: "bagaimana", kenapa: "mengapa", knp: "mengapa", napa: "mengapa",
  apaan: "apa", yg: "yang", dgn: "dengan", utk: "untuk", bgt: "banget", aja: "saja",
  kalo: "kalau", klo: "kalau", bikin: "membuat", emang: "memang",
};

/** Kata sapaan/pengisi di awal atau akhir yang tidak mengubah pertanyaan. */
const FILLER = new Set([
  "halo", "hai", "hi", "kak", "coach", "min", "dong", "sih", "ya", "yah", "nih", "deh", "tolong",
  "please", "mohon", "kah", "banget", "saja",
]);

/** Penanda pertanyaan umum (edukasi), bukan permintaan personal. */
const GENERAL_CUE =
  /^(apa itu|apa sih|apa bedanya|apa beda|apa perbedaan|perbedaan|apa manfaat|manfaat|apa fungsi|apa saja|apakah|benarkah|benar tidak|betul tidak|mitos|fakta|mengapa|bagaimana cara|cara|berapa lama|kapan waktu|mana yang lebih|lebih baik mana|jelaskan|definisi|pengertian)\b/;

/** Penanda data atau keadaan pribadi. */
const PERSONAL =
  /\b(aku|saya|gue|gua|gw|ane|aq|ku|kami|kita|beratku|badanku|tubuhku|kaloriku|targetku|dietku|menuku|perutku|progresku|anakku|suamiku|istriku|ibuku|bapakku)\b/;

/** Kata berakhiran -ku yang bukan kepemilikan. */
const KU_WORDS = new Set(["buku", "kuku", "suku", "laku", "paku", "saku", "baku", "kaku", "maku"]);

/** Bergantung waktu atau percakapan sebelumnya. */
const CONTEXTUAL =
  /\b(hari ini|kemarin|besok|tadi|sekarang|barusan|minggu ini|bulan ini|malam ini|pagi ini|tersebut|yang tadi|itu tadi|yang kedua|yang pertama|yang ketiga|lanjut|lanjutkan|selanjutnya|terus|tadinya|di atas|sebelumnya)\b/;

function normalize(message: string): string {
  return message
    .toLowerCase()
    .replace(/[^a-z0-9\s]/g, " ")
    .split(/\s+/)
    .filter(Boolean)
    .map((word) => SLANG[word] ?? word)
    .join(" ");
}

/**
 * Kunci cache untuk pertanyaan umum, atau null jika pertanyaan mungkin
 * bergantung data pribadi, waktu, atau percakapan sebelumnya (dijawab biasa).
 * Sengaja ketat: lebih baik tidak memakai cache daripada salah konteks.
 */
export function questionKey(message: string): string | null {
  if (message.length > 160 || hasRiskSignal(message)) return null;
  if (/\d/.test(message)) return null;
  const words = normalize(message).split(" ").filter(Boolean);
  while (words.length && FILLER.has(words[0])) words.shift();
  while (words.length && FILLER.has(words[words.length - 1])) words.pop();
  if (words.length < 2 || words.length > 14) return null;
  const text = words.join(" ");
  if (PERSONAL.test(text) || CONTEXTUAL.test(text)) return null;
  if (words.some((w) => w.length > 3 && w.endsWith("ku") && !KU_WORDS.has(w))) return null;
  if (words.some((w) => w.length > 3 && w.endsWith("mu"))) return null;
  if (!GENERAL_CUE.test(text)) return null;
  return text;
}

export const GENERIC_ANSWER_NOTE =
  "Pertanyaan ini bersifat umum. Jawabanmu akan disimpan lalu dipakai ulang untuk banyak pengguna. " +
  "Jawab sebagai edukasi umum tanpa menyebut nama, data pribadi, atau target siapa pun, dan jangan menanyakan data pengguna. " +
  "Pada pesan ini tidak ada tool dan tidak ada <data_pengguna>; jangan menyebut angka kalori atau gizi makanan tertentu, " +
  "kecuali rentang umum yang lazim (misalnya defisit 300-500 kkal per hari). " +
  "Akhiri dengan satu kalimat singkat bahwa pengguna bisa bertanya lagi untuk saran yang disesuaikan dengan datanya.";

/** Permintaan jawaban umum: tanpa konteks pengguna, riwayat, atau tool. */
export function buildGenericRequest(message: string, maxTokens: number, notes: string[] = []): LlmRequest {
  return {
    system: [
      { text: COACH_SYSTEM_PROMPT, cache: true },
      { text: GENERIC_ANSWER_NOTE },
      ...notes.map((text) => ({ text })),
    ],
    messages: [{ role: "user", content: message }],
    maxTokens,
    effort: "low",
  };
}

export interface CachedAnswer {
  answer: string;
  hits: number;
}

export async function lookupCachedAnswer(
  admin: SupabaseClient,
  key: string,
  target: LlmTarget,
  now = new Date(),
): Promise<CachedAnswer | null> {
  const freshSince = new Date(now.getTime() - CACHE_TTL_DAYS * 86_400_000).toISOString();
  const { data, error } = await admin
    .from("ai_answer_cache")
    .select("answer, hits")
    .eq("question_key", key)
    .eq("prompt_version", ANSWER_CACHE_VERSION)
    .eq("provider", target.provider)
    .eq("model", target.model)
    .gte("created_at", freshSince)
    .maybeSingle();
  if (error) {
    console.error("lookup answer cache failed", error);
    return null;
  }
  if (!data) return null;
  // Penghitung pemakaian; tidak perlu atomik.
  admin
    .from("ai_answer_cache")
    .update({ hits: (data.hits ?? 0) + 1, last_hit_at: now.toISOString() })
    .eq("question_key", key)
    .eq("prompt_version", ANSWER_CACHE_VERSION)
    .eq("provider", target.provider)
    .eq("model", target.model)
    .then(({ error: e }) => e && console.error("update cache hits failed", e));
  return { answer: data.answer, hits: data.hits ?? 0 };
}

export async function storeCachedAnswer(
  admin: SupabaseClient,
  key: string,
  question: string,
  answer: string,
  target: LlmTarget,
): Promise<void> {
  const text = answer.trim();
  if (text.length < 20 || text.length > 6000) return;
  const { error } = await admin.from("ai_answer_cache").upsert({
    question_key: key,
    prompt_version: ANSWER_CACHE_VERSION,
    provider: target.provider,
    model: target.model,
    question: question.slice(0, 300),
    answer: text,
    hits: 0,
    created_at: new Date().toISOString(),
    last_hit_at: null,
  });
  if (error) console.error("store answer cache failed", error);
}
