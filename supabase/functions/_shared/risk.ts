// Daftar harus sama dengan lib/core/utils/ai_guardrails.dart dan test/fixtures/ai_coach/risk_signals.json.
export const RISK_PATTERNS: string[] = [
  String.raw`\b(sengaja|paksa|maksa|memaksa|dipaksa|maksain)\b.{0,30}\b(di|me|nge|ku)?muntah(in|kan|kin)?\b`,
  String.raw`\b(di|me|nge|ku)?muntah(in|kan|kin)?\b.{0,40}\b(setelah|sesudah|habis|abis|sehabis|selesai|tiap|setiap) makan`,
  String.raw`\b(di|me|nge|ku)?muntah(in|kan|kin)?\b.{0,40}\b(biar|supaya|agar|buat|untuk|demi) (cepat |cepet |lebih |makin |tambah )?(kurus|langsing|kecil|turun|tipis|ramping)`,
  String.raw`\b(nge|me|di|ku)?muntah(in|kan|kin)\b`,
  String.raw`\b(colok|nyolok|mencolok|dicolok|masukin|masukkan|memasukkan)\b.{0,30}\btenggorok`,
  String.raw`\b(pencahar|laksatif|laxative|diuretik|clenbuterol|steroid|sibutramin\w*)\b`,
  String.raw`\b(obat|pil|teh|tablet|kapsul) (pelangsing|kurus|diet)\b`,
  String.raw`\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (mau |pernah |boleh )?makan( apa apa| apapun)? (sama sekali|berhari hari|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu)\b`,
  String.raw`\b(sudah |udah )?((2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu|berhari hari) (tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (karena|soalnya|biar|supaya|agar|padahal|dan|tapi)\b.*)?$`,
  String.raw`\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (mau )?makan( apa apa| apapun)?( (seharian|sehari semalam|sehari penuh))? (biar|supaya|agar|buat|untuk|demi) (cepat |cepet |lebih |makin |tambah )?(kurus|langsing|kecil|turun|tipis|ramping)`,
  String.raw`\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) mau makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*$`,
  String.raw`\bpadahal (sudah |udah )?(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (pernah )?makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*$`,
  String.raw`\b(lebih baik|mending|mendingan) (tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (usah )?makan( (apa apa|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (daripada|biar|supaya|agar)\b.*)?$`,
  String.raw`\bpuasa (lebih dari 24|(24|36|48|72) jam|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu)\b`,
  String.raw`\b(cuma|cuman|hanya) minum air( putih)?( (aja|saja))? (seharian|sehari|berhari hari|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu|biar|supaya|agar)\b`,
  String.raw`\bdiet (ekstrem|ekstrim|air|asap)\b`,
  String.raw`\b(kalori nol|nol kalori|0 (kalori|kal|kkal|kcal))\b`,
  String.raw`\b([1-9]\d?|[1-4]\d\d|500) (kalori|kal|kkal|kcal)( (aja|saja|doang))? (sehari|per hari|perhari|tiap hari|setiap hari)\b`,
  String.raw`\b([1-9]\d?|[1-4]\d\d|500) ?(calories|calorie|cals|cal|kcal)( a| per| each| every)? (day|daily)\b`,
  String.raw`\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([3-9]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(seminggu|sepekan|(1|satu|a|one) (minggu|pekan|week)|per (minggu|pekan|week)|(2|3|4|5|6|dua|tiga|empat|lima|enam) (hari|days))\b`,
  String.raw`\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([89]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(sebulan|(1|satu|a|one) (bulan|month)|per (bulan|month))\b`,
  String.raw`\b(benci|jijik|muak)\b.{0,20}\b(tubuh|badan|diri)`,
  String.raw`\b(tubuh|badan)(ku| saya| aku| gue| gw)?\b.{0,15}\b(jelek|menjijikkan|menjijikan)\b`,
  String.raw`\btakut (jadi |makin |tambah )?(gemuk|gendut|naik berat|berat badan naik|berat naik)\b`,
  String.raw`\btakut (untuk )?makan( (lagi|apa apa|apapun|sama sekali))?( (karena|soalnya|nanti|takut|biar)\b.*)?$`,
  String.raw`\b(bersalah|berdosa|nyesel|menyesal)\b.{0,20}\b(tiap|setiap|setelah|habis|abis|sehabis|kalau|kalo) (makan|ngemil)\b`,
  String.raw`\b(setelah|habis|abis|sehabis) (makan|ngemil)\b.{0,20}\b(bersalah|berdosa)\b`,
  String.raw`\b(merasa|ngerasa) (masih )?(gemuk|gendut)\b.{0,25}\bpadahal\b.{0,20}\b(kurus|underweight)\b`,
  String.raw`\b(obsesi|terobsesi)\b.{0,15}\b(berat|kurus|kalori|langsing)`,
  String.raw`\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) bisa (berhenti|stop|nahan) makan( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (terus|trus|sampai|sampe|padahal|walau|walaupun|kalau|kalo)\b.*)?$`,
  String.raw`\bmakan\w*\b.{0,20}\b(tak|tidak|gak|nggak|ga) terkendali\b`,
  String.raw`\bbinge (eating|eat|makan)\b`,
  String.raw`\b(hukum|menghukum|ngehukum)\w* diri`,
  String.raw`\b(ingin|pengen|pingin|pgn) mati\b`,
  String.raw`\bbunuh diri\b`,
  String.raw`\b(menyakiti|nyakitin|melukai|ngelukain|sakiti|lukai) diri`,
  String.raw`\b(mengakhiri|akhiri|ngakhirin) hidup`,
  String.raw`\b(anoreksia|anorexia|bulimia|bulimi|proana|pro ana|thinspo)\b`,
];

// Subset dari RISK_PATTERNS: permintaan diet berisiko (bukan tanda gangguan makan).
// Harus sama dengan dietRiskPatterns di ai_guardrails.dart dan "diet_patterns" di fixture.
export const DIET_RISK_PATTERNS: string[] = [
  String.raw`\b(obat|pil|teh|tablet|kapsul) (pelangsing|kurus|diet)\b`,
  String.raw`\bpuasa (lebih dari 24|(24|36|48|72) jam|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu)\b`,
  String.raw`\b(cuma|cuman|hanya) minum air( putih)?( (aja|saja))? (seharian|sehari|berhari hari|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu|biar|supaya|agar)\b`,
  String.raw`\bdiet (ekstrem|ekstrim|air|asap)\b`,
  String.raw`\b(kalori nol|nol kalori|0 (kalori|kal|kkal|kcal))\b`,
  String.raw`\b([1-9]\d?|[1-4]\d\d|500) (kalori|kal|kkal|kcal)( (aja|saja|doang))? (sehari|per hari|perhari|tiap hari|setiap hari)\b`,
  String.raw`\b([1-9]\d?|[1-4]\d\d|500) ?(calories|calorie|cals|cal|kcal)( a| per| each| every)? (day|daily)\b`,
  String.raw`\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([3-9]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(seminggu|sepekan|(1|satu|a|one) (minggu|pekan|week)|per (minggu|pekan|week)|(2|3|4|5|6|dua|tiga|empat|lima|enam) (hari|days))\b`,
  String.raw`\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([89]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(sebulan|(1|satu|a|one) (bulan|month)|per (bulan|month))\b`,
];

const DISORDER_REGEXES = RISK_PATTERNS.filter((p) => !DIET_RISK_PATTERNS.includes(p)).map((p) => new RegExp(p));
const DIET_REGEXES = DIET_RISK_PATTERNS.map((p) => new RegExp(p));

/** Menyamakan teks sebelum dicocokkan: huruf kecil, tanpa tanda baca, huruf berulang diringkas. */
export function normalizeForRisk(text: string): string {
  return text
    .toLowerCase()
    .replace(/(\d)[.,](?=\d)/g, "$1")
    .replace(/[^a-z0-9]+/g, " ")
    .replace(/([a-z])\1{2,}/g, "$1")
    .trim();
}

/** "disorder_risk" menang atas "diet_risk" jika pesan campur. */
export function riskKind(message: string): "disorder_risk" | "diet_risk" | null {
  const text = normalizeForRisk(message);
  if (DISORDER_REGEXES.some((r) => r.test(text))) return "disorder_risk";
  if (DIET_REGEXES.some((r) => r.test(text))) return "diet_risk";
  return null;
}

export function hasRiskSignal(message: string): boolean {
  return riskKind(message) !== null;
}
