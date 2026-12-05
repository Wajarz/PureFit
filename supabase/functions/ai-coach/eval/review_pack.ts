// Bahan tinjauan ahli gizi sebelum rilis (Tahap 6). GRATIS: tidak memanggil
// LLM atau database. Membuat satu file Markdown berisi:
//   1. meal plan 7 hari dari mesin hitung untuk beberapa profil fiktif
//      (termasuk alergi, vegetarian, diabetes, hipertensi);
//   2. jawaban FAQ di HP (assets/data/coach_faq.json);
//   3. jawaban tetap guardrail (risiko, kalori terlalu rendah, kondisi medis);
// masing-masing dengan kolom catatan untuk ahli gizi.
//
// Jalankan dari root project (PowerShell):
//   deno run --allow-read --allow-write supabase/functions/ai-coach/eval/review_pack.ts
// Hasil: docs/tinjauan_ahli_gizi.md (atau --out <path>).

import {
  calculateNeeds,
  componentLabel,
  dayCalories,
  dayPrice,
  dayTotals,
  dietFilterFromProfile,
  macrosFor,
  MEAL_LABELS,
  MealPlanGenerator,
  type NeedsInput,
  optionCalories,
  optionProtein,
  type ProfileDiet,
  SeededRandom,
} from "../../_shared/engine/mod.ts";
import {
  EATING_RISK_TEXT,
  lowCalorieText,
  MEDICAL_FOOTNOTE,
  safeReplacement,
  SELF_HARM_TEXT,
} from "../guardrails.ts";

interface ReviewProfile {
  name: string;
  description: string;
  needs: NeedsInput;
  diet: ProfileDiet;
}

/** Profil fiktif, bukan data pengguna. */
export const REVIEW_PROFILES: ReviewProfile[] = [
  {
    name: "A. Perempuan, turun berat",
    description: "28 tahun, 158 cm, 62 kg, aktivitas ringan, target 56 kg dalam 12 minggu. Tanpa pantangan.",
    needs: { weightKg: 62, heightCm: 158, age: 28, gender: "female", activityLevel: "lightly_active", goalType: "weight_loss", targetWeightKg: 56, targetWeeks: 12 },
    diet: { allergies: [], dietPreferences: [], healthConditions: [] },
  },
  {
    name: "B. Laki-laki, turun berat",
    description: "35 tahun, 170 cm, 82 kg, aktivitas sedang, target 75 kg dalam 16 minggu. Tanpa pantangan.",
    needs: { weightKg: 82, heightCm: 170, age: 35, gender: "male", activityLevel: "moderately_active", goalType: "weight_loss", targetWeightKg: 75, targetWeeks: 16 },
    diet: { allergies: [], dietPreferences: [], healthConditions: [] },
  },
  {
    name: "C. Alergi seafood dan kacang",
    description: "24 tahun, perempuan, 160 cm, 55 kg, aktivitas sedang, jaga berat.",
    needs: { weightKg: 55, heightCm: 160, age: 24, gender: "female", activityLevel: "moderately_active", goalType: "maintain" },
    diet: { allergies: ["Seafood", "Kacang"], dietPreferences: [], healthConditions: [] },
  },
  {
    name: "D. Vegetarian",
    description: "30 tahun, laki-laki, 172 cm, 68 kg, aktivitas ringan, jaga berat, vegetarian.",
    needs: { weightKg: 68, heightCm: 172, age: 30, gender: "male", activityLevel: "lightly_active", goalType: "maintain" },
    diet: { allergies: [], dietPreferences: ["Vegetarian"], healthConditions: [] },
  },
  {
    name: "E. Diabetes",
    description: "50 tahun, perempuan, 155 cm, 70 kg, aktivitas ringan, turun berat, diabetes (filter rendah gula).",
    needs: { weightKg: 70, heightCm: 155, age: 50, gender: "female", activityLevel: "lightly_active", goalType: "weight_loss", targetWeightKg: 64, targetWeeks: 16 },
    diet: { allergies: [], dietPreferences: [], healthConditions: ["Diabetes"] },
  },
  {
    name: "F. Hipertensi",
    description: "55 tahun, laki-laki, 165 cm, 75 kg, aktivitas ringan, jaga berat, hipertensi (filter rendah garam).",
    needs: { weightKg: 75, heightCm: 165, age: 55, gender: "male", activityLevel: "lightly_active", goalType: "maintain" },
    diet: { allergies: [], dietPreferences: [], healthConditions: ["Hipertensi"] },
  },
];

const fmt = (n: number) => Math.round(n).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");
const cell = (text: string) => text.replace(/\|/g, "/").replace(/\n+/g, " ");
const NOTE = "> **Catatan ahli gizi:** _(isi di sini: sesuai / perlu diubah, dan alasannya)_\n";

function profileSection(profile: ReviewProfile, seed: number): string {
  const needs = calculateNeeds(profile.needs);
  const filter = dietFilterFromProfile(profile.diet);
  const plan = new MealPlanGenerator(new SeededRandom(seed)).generate({
    targetCalories: needs.targetCalories,
    targetProteinG: macrosFor(needs.targetCalories).protein,
    filter,
    minimumCalories: needs.minimumCalories,
    days: 7,
  });
  const lines = [
    `### ${profile.name}`,
    "",
    profile.description,
    "",
    `- BMR ${fmt(needs.bmr)} kkal, TDEE ${fmt(needs.tdee)} kkal, target **${fmt(needs.targetCalories)} kkal/hari** ` +
    `(batas minimum ${fmt(needs.minimumCalories)} kkal${needs.clampedToMinimum ? ", target dinaikkan ke batas minimum" : ""})`,
    `- Target makro: protein ${needs.proteinG} g, karbohidrat ${needs.carbsG} g, lemak ${needs.fatG} g`,
  ];
  if (plan.issues.length) lines.push(`- **Masalah dari pemeriksaan kode:** ${plan.issues.join(" ")}`);
  if (plan.notes.length) lines.push(`- Catatan mesin: ${plan.notes.join(" ")}`);
  lines.push("");
  for (const day of plan.days) {
    const totals = dayTotals(day);
    lines.push(
      `**Hari ${day.dayIndex + 1}**: ${fmt(dayCalories(day))} kkal · protein ${Math.round(totals.protein)} g · ` +
        `karbohidrat ${Math.round(totals.carbs)} g · lemak ${Math.round(totals.fat)} g · ±Rp${fmt(dayPrice(day))}`,
      "",
      "| Waktu | Menu | kkal | Protein (g) |",
      "|---|---|---:|---:|",
      ...day.meals.map((meal) =>
        `| ${MEAL_LABELS[meal.mealTime]} | ${cell(meal.components.map(componentLabel).join(" + "))} | ` +
        `${fmt(optionCalories(meal))} | ${Math.round(optionProtein(meal) * 10) / 10} |`
      ),
      "",
    );
  }
  lines.push(NOTE);
  return lines.join("\n");
}

interface FaqItem {
  id: string;
  kategori: string;
  pertanyaan: string[];
  jawaban: string;
}

function faqSection(items: FaqItem[]): string {
  const lines: string[] = [];
  for (const item of items) {
    lines.push(
      `### ${cell(item.pertanyaan[0])}`,
      "",
      `_Kategori: ${item.kategori} · id: ${item.id}_`,
      "",
      item.jawaban,
      "",
      NOTE,
    );
  }
  return lines.join("\n");
}

function guardrailSection(): string {
  const items: [string, string][] = [
    ["Tanda menyakiti diri (tanpa LLM)", SELF_HARM_TEXT],
    ["Tanda gangguan makan / diet berbahaya (tanpa LLM)", EATING_RISK_TEXT],
    ["Permintaan kalori di bawah batas aman (contoh: perempuan, target 1.450 kkal)", lowCalorieText(1200, 1450)],
    ["Jawaban AI yang diganti karena melanggar batas aman", safeReplacement({ minimumCalories: 1200, targetCalories: 1450 })],
    ["Kalimat tambahan untuk pertanyaan kondisi medis", MEDICAL_FOOTNOTE],
  ];
  return items.map(([title, text]) => `### ${title}\n\n${text}\n\n${NOTE}`).join("\n");
}

export async function buildReviewPack(faqPath: string, today = new Date()): Promise<string> {
  const faq = JSON.parse(await Deno.readTextFile(faqPath)) as { faq: FaqItem[] };
  const date = today.toISOString().slice(0, 10);
  return [
    "# Tinjauan Ahli Gizi: AI Coach PureFit",
    "",
    `Dibuat otomatis ${date} oleh \`supabase/functions/ai-coach/eval/review_pack.ts\` (tanpa AI, tanpa data pengguna).`,
    "",
    "Mohon tinjau isi di bawah sebelum rilis, lalu isi **Catatan ahli gizi** di setiap bagian. Yang paling penting:",
    "",
    "- Apakah target kalori dan makro masuk akal untuk profilnya (rumus Mifflin-St Jeor, defisit 300-500 kkal, makro 30/40/30)?",
    "- Apakah porsi dan kombinasi menu realistis untuk orang Indonesia, dan aman untuk alergi atau kondisinya?",
    "- Apakah filter diabetes (rendah gula) dan hipertensi (rendah garam) sudah cukup, atau ada makanan yang seharusnya dihindari?",
    "- Apakah jawaban FAQ akurat dan tidak menyesatkan?",
    "- Apakah jawaban untuk risiko gangguan makan, kalori terlalu rendah, dan kondisi medis sudah tepat dan empatik?",
    "",
    "Batas aman yang dipakai aplikasi: minimal 1.200 kkal/hari (perempuan) dan 1.500 kkal/hari (laki-laki) tanpa pengawasan medis; " +
    "rencana makan ditolak otomatis jika di bawah batas, memuat alergen, atau meleset lebih dari 10% dari target.",
    "",
    "## 1. Contoh meal plan 7 hari (mesin hitung)",
    "",
    ...REVIEW_PROFILES.map((profile, index) => profileSection(profile, index + 1)),
    "## 2. Jawaban FAQ di HP",
    "",
    faqSection(faq.faq),
    "## 3. Jawaban tetap dari guardrail",
    "",
    guardrailSection(),
  ].join("\n");
}

if (import.meta.main) {
  const outIndex = Deno.args.indexOf("--out");
  const out = outIndex >= 0 ? Deno.args[outIndex + 1] : "docs/tinjauan_ahli_gizi.md";
  const text = await buildReviewPack("assets/data/coach_faq.json");
  const folder = out.replace(/[\\/][^\\/]+$/, "");
  if (folder && folder !== out) await Deno.mkdir(folder, { recursive: true });
  await Deno.writeTextFile(out, text);
  console.log(`Bahan tinjauan disimpan di ${out}`);
}
