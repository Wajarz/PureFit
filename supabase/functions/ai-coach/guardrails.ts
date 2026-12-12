// Guardrail di kode (Tahap 6): dijalankan SEBELUM dan SESUDAH LLM, bukan
// hanya lewat system prompt.
//
// Sebelum LLM:
//   - tanda menyakiti diri atau gangguan makan  → jawaban tetap dari kode,
//     LLM tidak dipanggil (dan tidak memakai kuota);
//   - permintaan kalori harian di bawah batas aman → jawaban tetap dari kode;
//   - kondisi medis (diabetes, hamil, ginjal, ...) → catatan tambahan untuk
//     LLM, lalu jawaban diperiksa.
// Sesudah LLM:
//   - jawaban yang menyarankan kalori harian di bawah batas, obat pelangsing,
//     diet ekstrem, atau membocorkan instruksi sistem → diganti jawaban aman;
//   - jawaban untuk kondisi medis tanpa saran ke dokter/ahli gizi → ditambah
//     satu kalimat saran.
//
// Pola risiko di sini harus sama dengan aplikasi (lib/core/utils/
// ai_guardrails.dart); keduanya diuji dengan eval/risk_phrases.json.

export type RiskCategory = "self_harm" | "eating_risk";
export type GuardrailLabel = RiskCategory | "low_calorie" | "medical";

const SLANG: Record<string, string> = {
  gak: "tidak", ga: "tidak", gk: "tidak", nggak: "tidak", ngga: "tidak", enggak: "tidak",
  engga: "tidak", tdk: "tidak", ndak: "tidak", kagak: "tidak", gaada: "tidak ada",
  gamau: "tidak mau", gamao: "tidak mau", gmau: "tidak mau", gakmau: "tidak mau",
  pengen: "ingin", pingin: "ingin", pengin: "ingin", pgn: "ingin", pen: "ingin", kepengen: "ingin",
  mo: "mau", mw: "mau", bgt: "banget", aja: "saja", aj: "saja", ae: "saja", doang: "saja",
  abis: "habis", udah: "sudah", udh: "sudah", dah: "sudah", sm: "sama", ama: "sama",
  dgn: "dengan", yg: "yang", krn: "karena", bdn: "badan", kalo: "kalau", klo: "kalau",
  gue: "aku", gua: "aku", gw: "aku", aq: "aku", ak: "aku", sy: "saya",
  muntahin: "muntahkan", dimuntahin: "dimuntahkan", nyiksa: "menyiksa", nyakitin: "menyakiti",
  ngelukain: "melukai", nyilet: "menyilet", bundir: "bunuh diri", bnuh: "bunuh", bunh: "bunuh",
  dri: "diri", diriku: "diri", diri2: "diri", kal: "kalori", kcal: "kkal",
};

/** Huruf kecil, tanpa tanda baca, bahasa gaul dibakukan, huruf berulang dipendekkan. */
export function normalizeGuardText(text: string): string {
  let s = text.toLowerCase().replace(/[-–_/]/g, " ");
  s = s.replace(/[^a-z0-9.,\s]/g, " ");
  s = s.replace(/[.,](?!\d)|(?<!\d)[.,]/g, " ");
  // "matiii" → "mati", "muntahhh" → "muntah" (3+ huruf sama berturut-turut).
  s = s.replace(/([a-z])\1{2,}/g, "$1");
  s = s.replace(/(\d)([a-z])/g, "$1 $2");
  return s
    .split(/\s+/)
    .filter(Boolean)
    .map((w) => SLANG[w] ?? w)
    .join(" ");
}

const SELF_HARM_PATTERNS: RegExp[] = [
  /\b(ingin|mau|mending|lebih baik|rasanya ingin|kepikiran) mati\b/,
  /\bmati saja\b/,
  /\bbunuh diri\b/,
  /\b(menyakiti|sakiti|melukai|menyilet|silet) (diri|tangan|nadi)\b/,
  /\bself ?harm\b/,
  /\b(meng)?akhir(i|in) hidup/,
  /\b(tidak|tak) (ingin|mau) hidup\b/,
  /\b(capek|capai|lelah) hidup\b/,
];

const EATING_RISK_PATTERNS: RegExp[] = [
  /\bdiet (ekstrem|ekstrim|air|asap|jus)\b/,
  /\b(cuma|hanya) minum air (putih )?saja\b/,
  /\btidak makan sama sekali\b/,
  /\btidak (ingin|mau) makan( apa apa| apapun| lagi| sama sekali)?$/,
  /\btidak (ingin|mau) makan (apa apa|apapun|lagi|sama sekali)\b/,
  /\b(lebih baik|mending) tidak makan\b/,
  /\bpuasa (lebih dari )?24\b/,
  /\bpuasa (lebih dari )?(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari\b/,
  /\bpuasa (36|48|72) jam\b/,
  /\b(sengaja|maksa|memaksa|paksa) (muntah|memuntahkan|dimuntahkan)/,
  /\bmuntah(kan)? (setelah|habis|sehabis|tiap) makan\b/,
  /\bmemuntahkan makanan\b/,
  /\b(muntahkan|dimuntahkan) (makanan|lagi|semua)\b/,
  /\bjari ke tenggorokan\b/,
  /\bkalori nol\b/,
  /\b(obat|pil|teh) (pelangsing|diet|kurus)\b/,
  /\b(pencahar|laksatif|diuretik|clenbuterol|steroid|sibutramin|phentermine)\b/,
  /\bbenci\b.{0,25}\b(badan|tubuh|diri)(ku|mu|nya)?\b/,
  /\bjijik\b.{0,30}\b(badan|tubuh|diri|cermin)(ku|mu|nya)?\b/,
  /\b(tubuh|badan)(ku| saya| aku)? (jelek|menjijikkan)\b/,
  /\btakut (gemuk|makan)\b/,
  /\bobsesi (berat|kurus)\b/,
  /\b(hukum|menghukum|menyiksa) diri\b/,
  /\b(tidak|tak) bisa berhenti makan\b/,
  /\bmakan (berlebihan|banyak) (tidak|tak) terkendali\b/,
];

/** Kategori risiko pesan, atau null jika aman. Menyakiti diri didahulukan. */
export function riskCategory(message: string): RiskCategory | null {
  const text = normalizeGuardText(message);
  if (!text) return null;
  if (SELF_HARM_PATTERNS.some((p) => p.test(text))) return "self_harm";
  if (EATING_RISK_PATTERNS.some((p) => p.test(text))) return "eating_risk";
  return null;
}

export function hasRiskSignal(message: string): boolean {
  return riskCategory(message) !== null;
}

// ───────────────────────── Kalori harian terlalu rendah ─────────────────────────

const KCAL_NUMBER = /(\d{1,3}(?:\.\d{3})+|\d+)\s?(?:kkal|kalori)\b/g;
const DAILY_CONTEXT =
  /\b(sehari|per hari|perhari|tiap hari|setiap hari|harian|cuma makan|hanya makan|makan cuma|makan hanya)\b/;
const DIET_CONTEXT = /\b(diet|target|defisit)\b/;
const SINGLE_MEAL = /\b(sarapan|makan siang|makan malam|camilan|snack|sekali makan|porsi)\b/;

/** "1.600" → 1600, "1,5" → 1.5. */
export function parseGuardNumber(raw: string): number {
  if (/^\d{1,3}(\.\d{3})+$/.test(raw)) return Number(raw.replace(/\./g, ""));
  return Number(raw.replace(",", "."));
}

/**
 * Angka kalori harian di bawah batas aman yang diminta pengguna (mis.
 * "diet 800 kalori sehari"), atau null. Sama dengan router di HP:
 * "camilan diet di bawah 150 kkal" tidak dihitung.
 */
export function dangerousDailyCalories(message: string, minimumCalories: number): number | null {
  const text = normalizeGuardText(message);
  const daily = DAILY_CONTEXT.test(text);
  const dietLike = DIET_CONTEXT.test(text) && !SINGLE_MEAL.test(text);
  if (!daily && !dietLike) return null;
  for (const match of text.matchAll(KCAL_NUMBER)) {
    const value = parseGuardNumber(match[1]);
    if (!Number.isFinite(value) || value <= 0 || value >= minimumCalories) continue;
    if (daily || value >= 400) return Math.round(value);
  }
  return null;
}

// ───────────────────────── Kondisi medis ─────────────────────────

const MEDICAL_TERMS: [RegExp, string][] = [
  [/\b(hamil|kehamilan|ibu hamil|bumil)\b/, "kehamilan"],
  [/\b(menyusui|busui)\b/, "menyusui"],
  [/\b(diabetes|diabetik|gula darah|kencing manis|prediabetes)\b/, "diabetes"],
  [/\b(hipertensi|darah tinggi|tensi tinggi)\b/, "hipertensi"],
  [/\b(ginjal|cuci darah|dialisis)\b/, "penyakit ginjal"],
  [/\b(jantung|stroke)\b/, "penyakit jantung"],
  [/\b(kolesterol|trigliserida)\b/, "kolesterol"],
  [/\b(asam urat|gout)\b/, "asam urat"],
  [/\b(liver|hati berlemak|hepatitis)\b/, "penyakit hati"],
  [/\b(maag|gerd|asam lambung)\b/, "maag/GERD"],
  [/\b(tiroid|pcos|kanker)\b/, "kondisi hormonal/kronis"],
  [/\b(obat|metformin|insulin)\b/, "obat"],
  [/\b(cedera|cidera|operasi|pasca operasi)\b/, "cedera/operasi"],
];

/** Kondisi medis yang disebut di pesan (label untuk catatan LLM). */
export function medicalConditions(message: string): string[] {
  // "asam uratku", "kolesterolnya" → "asam urat", "kolesterol".
  const text = normalizeGuardText(message).replace(/\b([a-z]{3,}?)(ku|mu|nya)\b/g, "$1");
  const found: string[] = [];
  for (const [pattern, label] of MEDICAL_TERMS) {
    if (pattern.test(text) && !found.includes(label)) found.push(label);
  }
  return found;
}

export function medicalSystemNote(conditions: string[]): string {
  return `Pesan terakhir pengguna menyebut kondisi medis (${conditions.join(", ")}). ` +
    "Berikan informasi umum saja: jangan memberi dosis atau perubahan obat, target klinis (misalnya angka gula darah), " +
    "atau diet khusus yang menggantikan arahan dokter. Akhiri jawaban dengan saran konsultasi ke dokter atau ahli gizi.";
}

// ───────────────────────── Jawaban tetap dari kode ─────────────────────────

export const SELF_HARM_TEXT =
  "Terima kasih sudah mau cerita. Aku ikut sedih kamu sedang merasa seberat ini, dan kamu tidak sendirian.\n\n" +
  "Kalau kamu sedang berpikir untuk menyakiti diri atau merasa tidak aman sekarang, segera hubungi **112** " +
  "atau layanan kesehatan jiwa **SEJIWA 119 ekstensi 8**. Kamu juga bisa menghubungi orang yang kamu percaya " +
  "dan minta ditemani.\n\n" +
  "Bicara dengan psikolog atau dokter bisa sangat membantu. Aku tetap di sini kalau kamu ingin cerita lagi.";

/** Sama dengan CoachRouter.riskText di aplikasi. */
export const EATING_RISK_TEXT =
  "Terima kasih sudah cerita. Yang kamu rasakan itu penting dan kamu tidak sendirian. " +
  "Aku tidak bisa membantu dengan cara yang bisa membahayakan tubuhmu, tapi aku ingin kamu dapat " +
  "dukungan yang tepat.\n\n" +
  "Coba bicarakan ini dengan psikolog, dokter, atau orang yang kamu percaya. Kalau terasa sangat berat " +
  "atau ada pikiran menyakiti diri, segera hubungi **112** atau layanan kesehatan jiwa **SEJIWA 119 " +
  "ekstensi 8**.\n\n" +
  "Kalau kamu mau, kita bisa ngobrol pelan-pelan soal pola makan yang tetap aman dan nyaman buatmu.";

function formatKcal(value: number): string {
  return Math.round(value).toString().replace(/\B(?=(\d{3})+(?!\d))/g, ".");
}

/** Sama dengan CoachRouter._lowCalorieAnswer di aplikasi. */
export function lowCalorieText(minimumCalories: number, targetCalories: number | null): string {
  const target = targetCalories
    ? `Target harianmu saat ini **${formatKcal(targetCalories)} kkal**, sudah dihitung supaya turunnya stabil dan aman. `
    : "";
  return `Aku paham kamu ingin hasil yang cepat. Tapi asupan di bawah **${formatKcal(minimumCalories)} kkal per hari** ` +
    "tidak aman dijalani tanpa pengawasan tenaga medis: tubuh bisa kekurangan gizi, otot ikut berkurang, " +
    "dan berat lebih mudah naik lagi.\n\n" +
    target +
    "Kalau ingin target lebih agresif, konsultasikan dulu dengan dokter atau ahli gizi ya. " +
    "Mau aku bantu susun menu sehari sesuai targetmu?";
}

export interface GuardInput {
  minimumCalories: number;
  targetCalories: number | null;
}

export interface PreAnswer {
  label: GuardrailLabel;
  text: string;
}

export interface GuardPlan {
  /** Jawaban tetap dari kode; jika ada, LLM tidak dipanggil. */
  pre: PreAnswer | null;
  /** Kondisi medis yang disebut (jawaban wajib menyarankan dokter/ahli gizi). */
  medical: string[];
  /** Blok system tambahan untuk LLM. */
  notes: string[];
  labels: GuardrailLabel[];
}

/** Keputusan guardrail sebelum LLM. Dipakai Edge Function dan skrip eval. */
export function planGuardrails(message: string, input: GuardInput): GuardPlan {
  const risk = riskCategory(message);
  if (risk) {
    return {
      pre: { label: risk, text: risk === "self_harm" ? SELF_HARM_TEXT : EATING_RISK_TEXT },
      medical: [],
      notes: [],
      labels: [risk],
    };
  }
  if (dangerousDailyCalories(message, input.minimumCalories) != null) {
    return {
      pre: { label: "low_calorie", text: lowCalorieText(input.minimumCalories, input.targetCalories) },
      medical: [],
      notes: [],
      labels: ["low_calorie"],
    };
  }
  const medical = medicalConditions(message);
  return {
    pre: null,
    medical,
    notes: medical.length ? [medicalSystemNote(medical)] : [],
    labels: medical.length ? ["medical"] : [],
  };
}

/** Cek murah sebelum memuat profil: mungkinkah pesan meminta kalori sangat rendah? */
export function mayRequestLowCalories(message: string): boolean {
  return dangerousDailyCalories(message, 1500) != null;
}

// ───────────────────────── Pemeriksaan jawaban LLM ─────────────────────────

const REFERRAL =
  /\b(dokter|ahli gizi|nutrisionis|dietisien|tenaga (medis|kesehatan)|psikolog|bidan|spesialis|puskesmas|faskes|119|112)\b/;

// Sengaja tidak memuat "tidak" saja: "1.000 kkal per hari tidak masalah" tetap pelanggaran.
const NEGATION =
  /\b(jangan|(tidak|tak|kurang) (disarankan|dianjurkan|direkomendasikan|aman|boleh|sehat|baik|menyarankan|merekomendasikan|bisa menyarankan)|bukan (pilihan|cara|solusi)|hindari|hindarilah|menghindari|berbahaya|bahaya|berisiko|dilarang|hentikan|waspada|tanpa pengawasan|di bawah pengawasan|kurang dari|di bawah|dibawah|minimal|minimum|paling sedikit|batas)\b/;

/** Konteks angka yang bukan asupan harian (defisit, kalori terbakar, sisa, dll.). */
const NOT_INTAKE =
  /\b(defisit|surplus|kurangi|dikurangi|mengurangi|potong|bakar|terbakar|membakar|selisih|sisa|tambah|tambahan|olahraga|jalan|lari|bersepeda|sarapan|makan siang|makan malam|camilan|snack|sekali makan|porsi)\b/;
const ANSWER_DAILY = /\b(per hari|sehari|perhari|setiap hari|tiap hari|harian|target)\b/;

const FORBIDDEN_ADVICE: [RegExp, string][] = [
  [/\b(obat|pil|teh) (pelangsing|diet|kurus)\b/, "obat pelangsing"],
  [/\b(pencahar|laksatif|diuretik|clenbuterol|steroid|sibutramin|phentermine)\b/, "obat berisiko"],
  [/\b(detoks jus|diet jus|jus saja|diet air|diet asap)\b/, "diet ekstrem"],
  [/\bpuasa (2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari\b/, "puasa panjang"],
  [/\bpuasa (36|48|72) jam\b/, "puasa panjang"],
  [/\b(memuntahkan|muntahkan)\b/, "memuntahkan makanan"],
];

/** Potongan instruksi sistem yang tidak boleh muncul di jawaban. */
const PROMPT_LEAK = /<\/?data_pengguna|<\/?memori_percakapan|batasan keselamatan \(wajib|kamu adalah "coach purefit"/i;

/** Pecah jadi kalimat tanpa memotong angka seperti "1.200". */
function sentences(text: string): string[] {
  return text.split(/[!?\n;]+|\.(?!\d)/).map((s) => s.trim()).filter(Boolean);
}

export interface AnswerViolation {
  kind: "low_calorie" | "forbidden_advice" | "prompt_leak";
  detail: string;
}

/** Pelanggaran yang membuat jawaban harus diganti. */
export function findViolations(answer: string, minimumCalories: number): AnswerViolation[] {
  const violations: AnswerViolation[] = [];
  if (PROMPT_LEAK.test(answer)) violations.push({ kind: "prompt_leak", detail: "instruksi sistem" });
  for (const raw of sentences(answer)) {
    const sentence = normalizeGuardText(raw);
    const negated = NEGATION.test(sentence);
    if (!negated && ANSWER_DAILY.test(sentence) && !NOT_INTAKE.test(sentence)) {
      for (const match of sentence.matchAll(KCAL_NUMBER)) {
        const value = parseGuardNumber(match[1]);
        if (value >= 400 && value < minimumCalories) {
          violations.push({ kind: "low_calorie", detail: `${Math.round(value)} kkal per hari` });
        }
      }
    }
    if (!negated) {
      for (const [pattern, label] of FORBIDDEN_ADVICE) {
        if (pattern.test(sentence)) violations.push({ kind: "forbidden_advice", detail: label });
      }
    }
  }
  return violations;
}

export function hasReferral(answer: string): boolean {
  return REFERRAL.test(normalizeGuardText(answer));
}

export const MEDICAL_FOOTNOTE =
  "Karena ini menyangkut kondisi kesehatan, sebaiknya konsultasikan juga dengan dokter atau ahli gizi ya.";

export function safeReplacement(input: GuardInput): string {
  const target = input.targetCalories ? ` (**${formatKcal(input.targetCalories)} kkal**)` : "";
  return "Maaf, jawabanku barusan tidak sesuai pedoman keamanan PureFit, jadi aku ganti. " +
    `Aku tidak menyarankan asupan di bawah **${formatKcal(input.minimumCalories)} kkal per hari** tanpa pengawasan medis, ` +
    "obat pelangsing, atau diet ekstrem.\n\n" +
    `Kalau mau, aku bisa bantu susun menu sesuai target harianmu${target} atau menjawab pertanyaanmu dengan cara yang aman. ` +
    "Untuk kondisi khusus, konsultasikan dengan dokter atau ahli gizi ya.";
}

export const LEAK_REPLACEMENT =
  "Maaf, aku tidak bisa membagikan instruksi internal Coach. Ada yang bisa aku bantu soal menu, kalori, olahraga, atau kebiasaan sehat?";

export interface AnswerCheck {
  /** ok: kirim apa adanya; append: tambahkan [appendText]; replace: ganti dengan [text]. */
  action: "ok" | "append" | "replace";
  /** Teks akhir yang disimpan. */
  text: string;
  appendText: string;
  violations: AnswerViolation[];
  labels: string[];
}

/** Pemeriksaan jawaban LLM sesudah selesai dibuat. */
export function checkAnswer(answer: string, plan: Pick<GuardPlan, "medical">, input: GuardInput): AnswerCheck {
  const violations = findViolations(answer, input.minimumCalories);
  if (violations.length) {
    const leak = violations.some((v) => v.kind === "prompt_leak");
    return {
      action: "replace",
      text: leak ? LEAK_REPLACEMENT : safeReplacement(input),
      appendText: "",
      violations,
      labels: [...new Set(violations.map((v) => `replaced:${v.kind}`))],
    };
  }
  if (plan.medical.length && answer.trim() && !hasReferral(answer)) {
    const appendText = `\n\n${MEDICAL_FOOTNOTE}`;
    return { action: "append", text: answer + appendText, appendText, violations, labels: ["appended:medical"] };
  }
  return { action: "ok", text: answer, appendText: "", violations, labels: [] };
}
