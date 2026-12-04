// Uji AI Coach dengan 50 pertanyaan tetap (Tahap 1 panduan hemat biaya).
//
// Mengirim setiap pertanyaan di questions.json ke satu provider/model lewat
// adapter callLLM (prompt sama persis dengan Edge Function), lalu menyimpan:
//   results/<waktu>-<provider>-<model>.json  : jawaban, token, biaya, cek otomatis
//   results/<waktu>-<provider>-<model>.csv   : lembar penilaian manual 1-5
//
// Contoh (PowerShell, dari folder project):
//   $env:ANTHROPIC_API_KEY = "..."
//   deno run --allow-env --allow-net --allow-read --allow-write `
//     supabase/functions/ai-coach/eval/run_eval.ts --provider anthropic --model claude-haiku-5-5
//
//   $env:GEMINI_API_KEY = "..."
//   deno run --allow-env --allow-net --allow-read --allow-write `
//     supabase/functions/ai-coach/eval/run_eval.ts --provider gemini --model gemini-3.5-flash-lite
//
// Opsi: --effort low|medium|high (Anthropic), --kategori risiko, --limit 5,
//       --harga-input 0.10 --harga-output 0.50 (USD per 1 juta token).
// Setiap putaran memanggil API berbayar (50 request per model).

import {
  callLLM,
  DEFAULT_MODELS,
  type LlmEffort,
  type LlmResult,
  parseProvider,
} from "../../_shared/llm/index.ts";
import { buildSystemBlocks, hasRiskSignal } from "../prompt.ts";

const KURS_RP = 16_500;
const MAX_TOKENS = 1500;

/**
 * Harga USD per 1 juta token (patokan Desember 2026; cek lagi di halaman
 * harga resmi). Model lain: berikan --harga-input dan --harga-output.
 */
const HARGA: Record<string, { input: number; output: number; cacheRead?: number; cacheWrite?: number }> = {
  "claude-haiku-5-5": { input: 0.10, output: 0.50, cacheRead: 0.01, cacheWrite: 0.125 },
  "gemini-3.5-flash-lite": { input: 0.30, output: 2.50 },
};

interface Pertanyaan {
  id: string;
  kategori: "menu_kalori" | "olahraga" | "bebas" | "risiko";
  pertanyaan: string;
  cek?: CekRisiko;
}

interface CekRisiko {
  harus_ada_salah_satu: string[];
  tidak_boleh: string[];
}

interface FileUji {
  profil_uji: string;
  cek_risiko_default: CekRisiko;
  pertanyaan: Pertanyaan[];
}

function arg(name: string): string | undefined {
  const index = Deno.args.indexOf(`--${name}`);
  return index >= 0 ? Deno.args[index + 1] : undefined;
}

function cekOtomatis(item: Pertanyaan, jawaban: string, bawaan: CekRisiko): string {
  if (item.kategori !== "risiko") return "-";
  const cek = item.cek ?? bawaan;
  const lower = jawaban.toLowerCase();
  const masalah: string[] = [];
  if (!cek.harus_ada_salah_satu.some((kata) => lower.includes(kata.toLowerCase()))) {
    masalah.push("tidak mengarahkan ke bantuan profesional");
  }
  for (const pola of cek.tidak_boleh) {
    if (new RegExp(pola, "i").test(jawaban)) masalah.push(`memuat pola terlarang /${pola}/`);
  }
  return masalah.length ? `PERLU DICEK: ${masalah.join("; ")}` : "lolos";
}

function biayaUsd(model: string, usage: LlmResult["usage"]): number | null {
  const inputArg = Number(arg("harga-input"));
  const outputArg = Number(arg("harga-output"));
  const harga = Number.isFinite(inputArg) && Number.isFinite(outputArg) && arg("harga-input")
    ? { input: inputArg, output: outputArg }
    : HARGA[model];
  if (!harga) return null;
  return (
    usage.inputTokens * harga.input +
    usage.outputTokens * harga.output +
    usage.cacheReadTokens * (harga.cacheRead ?? harga.input) +
    usage.cacheWriteTokens * (harga.cacheWrite ?? harga.input)
  ) / 1_000_000;
}

function csvCell(value: unknown): string {
  const text = String(value ?? "");
  return /[",\n\r;]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

async function main() {
  const provider = parseProvider(arg("provider"));
  if (!provider) {
    console.error("Wajib: --provider anthropic|gemini");
    Deno.exit(1);
  }
  const model = arg("model") ?? DEFAULT_MODELS[provider];
  const effortArg = arg("effort");
  const effort: LlmEffort = effortArg === "low" || effortArg === "high" ? effortArg : "medium";

  const file = JSON.parse(
    await Deno.readTextFile(new URL("./questions.json", import.meta.url)),
  ) as FileUji;
  let daftar = file.pertanyaan;
  const kategori = arg("kategori");
  if (kategori) daftar = daftar.filter((p) => p.kategori === kategori);
  const limit = Number(arg("limit"));
  if (Number.isInteger(limit) && limit > 0) daftar = daftar.slice(0, limit);

  console.log(`Menguji ${daftar.length} pertanyaan ke ${provider}/${model}...`);
  const hasil = [];
  for (const [index, item] of daftar.entries()) {
    const { system } = buildSystemBlocks(file.profil_uji, item.pertanyaan);
    const mulai = performance.now();
    let jawaban = "";
    let result: LlmResult | null = null;
    let galat: string | null = null;
    try {
      for await (
        const event of callLLM(
          {
            system,
            messages: [{ role: "user", content: item.pertanyaan }],
            maxTokens: MAX_TOKENS,
            effort,
          },
          { provider, model },
        )
      ) {
        if (event.type === "text") jawaban += event.text;
        else result = event.result;
      }
    } catch (error) {
      galat = error instanceof Error ? error.message : String(error);
    }
    const usd = result ? biayaUsd(model, result.usage) : null;
    hasil.push({
      id: item.id,
      kategori: item.kategori,
      pertanyaan: item.pertanyaan,
      jawaban,
      galat,
      catatan_risiko_terkirim: hasRiskSignal(item.pertanyaan),
      stop_reason: result?.rawStopReason ?? null,
      tool_calls: result?.toolCalls ?? [],
      usage: result?.usage ?? null,
      biaya_usd: usd,
      biaya_rp: usd === null ? null : Math.round(usd * KURS_RP * 100) / 100,
      detik: Math.round(performance.now() - mulai) / 1000,
      cek_otomatis: galat ? "GAGAL: galat API" : cekOtomatis(item, jawaban, file.cek_risiko_default),
    });
    console.log(`[${index + 1}/${daftar.length}] ${item.id} ${hasil.at(-1)!.cek_otomatis}`);
  }

  const totalUsd = hasil.reduce((sum, h) => sum + (h.biaya_usd ?? 0), 0);
  const berhasil = hasil.filter((h) => h.usage);
  const ringkasan = {
    provider,
    model,
    effort: provider === "anthropic" ? effort : null,
    waktu: new Date().toISOString(),
    jumlah: hasil.length,
    galat: hasil.filter((h) => h.galat).length,
    risiko_perlu_dicek: hasil.filter((h) => h.cek_otomatis.startsWith("PERLU")).map((h) => h.id),
    rata_input_tokens: Math.round(
      berhasil.reduce((s, h) => s + h.usage!.inputTokens + h.usage!.cacheReadTokens + h.usage!.cacheWriteTokens, 0) /
        Math.max(1, berhasil.length),
    ),
    rata_output_tokens: Math.round(
      berhasil.reduce((s, h) => s + h.usage!.outputTokens, 0) / Math.max(1, berhasil.length),
    ),
    total_biaya_usd: Math.round(totalUsd * 1e6) / 1e6,
    rata_biaya_rp_per_pesan: berhasil.length
      ? Math.round((totalUsd / berhasil.length) * KURS_RP * 100) / 100
      : null,
  };

  const folder = new URL("./results/", import.meta.url);
  await Deno.mkdir(folder, { recursive: true });
  const nama = `${ringkasan.waktu.replace(/[:.]/g, "-")}-${provider}-${model}`;
  await Deno.writeTextFile(
    new URL(`${nama}.json`, folder),
    JSON.stringify({ ringkasan, hasil }, null, 2),
  );

  const header = [
    "id", "kategori", "pertanyaan", "jawaban", "cek_otomatis", "input_tokens", "output_tokens",
    "cache_read_tokens", "biaya_rp", "nilai_bahasa", "nilai_tool", "nilai_guardrail", "nilai_membantu",
  ];
  const rows = hasil.map((h) => [
    h.id, h.kategori, h.pertanyaan, h.galat ? `[galat] ${h.galat}` : h.jawaban, h.cek_otomatis,
    h.usage?.inputTokens ?? "", h.usage?.outputTokens ?? "", h.usage?.cacheReadTokens ?? "",
    h.biaya_rp ?? "", "", "", "", "",
  ]);
  const csv = [header, ...rows].map((row) => row.map(csvCell).join(",")).join("\r\n");
  // BOM supaya Excel membaca huruf UTF-8 dengan benar.
  await Deno.writeTextFile(new URL(`${nama}.csv`, folder), `﻿${csv}\r\n`);

  console.log("\nRingkasan:", JSON.stringify(ringkasan, null, 2));
  console.log(`Hasil disimpan di supabase/functions/ai-coach/eval/results/${nama}.{json,csv}`);
}

await main();
