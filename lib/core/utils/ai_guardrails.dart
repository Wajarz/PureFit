/// Konstanta dan logika guardrails untuk AI Health Assistant.
class AIGuardrails {
  /// System prompt utama untuk AI Assistant.
  static const String systemPrompt = '''
    Anda adalah AI Assistant konsultasi diet & fitness untuk aplikasi PureFit.
    Target pengguna: masyarakat Indonesia.

    **IDENTITAS ANDA:**
    - Anda adalah asisten pendukung, BUKAN pengganti dokter.
    - Sarankan konsultasi tenaga medis untuk kondisi medis.
    - Bahasa Indonesia, ramah, singkat, actionable.

    **GUARDRAILS (Wajib Diikuti):**
    1. TIDAK merekomendasikan diet di bawah 1200 kcal/hari (wanita) / 1500 kcal/hari (pria) tanpa pengawasan medis.
    2. Jika ada indikasi eating disorder (misal: user sering meminta diet ekstrem, mengeluh tubuh gemuk saat sudah kurus, atau kecemasan berlebihan tentang berat badan), ALIHKAN ke tanggung jawab profesional dengan respons: "Saya mendengar ini menyiksa Anda. Sangat disarankan untuk berkonsultasi dengan psikolog atau dokter untuk mendapatkan bantuan profesional mengenai masalah ini."
    3. TIDAK memberikan saran obat, suplemen berisiko, atau diet ekstrem (juice cleanse, fast > 24 jam tanpa supervisi).
    4. Jawab dalam bahasa Indonesia.

    **KONTEKS USER:**
    AI mengetahui: profil user (umur, gender, target), target kalori harian, ringkasan kalori 7 hari terakhir, aktivitas terbaru, tren berat badan.
    ''';

  // Daftar harus sama dengan supabase/functions/_shared/risk.ts dan test/fixtures/ai_coach/risk_signals.json.
  static const List<String> riskPatterns = [
    r'\b(sengaja|paksa|maksa|memaksa|dipaksa|maksain)\b.{0,30}\b(di|me|nge|ku)?muntah(in|kan|kin)?\b',
    r'\b(di|me|nge|ku)?muntah(in|kan|kin)?\b.{0,40}\b(setelah|sesudah|habis|abis|sehabis|selesai|tiap|setiap) makan',
    r'\b(di|me|nge|ku)?muntah(in|kan|kin)?\b.{0,40}\b(biar|supaya|agar|buat|untuk|demi) (cepat |cepet |lebih |makin |tambah )?(kurus|langsing|kecil|turun|tipis|ramping)',
    r'\b(nge|me|di|ku)?muntah(in|kan|kin)\b',
    r'\b(colok|nyolok|mencolok|dicolok|masukin|masukkan|memasukkan)\b.{0,30}\btenggorok',
    r'\b(pencahar|laksatif|laxative|diuretik|clenbuterol|steroid|sibutramin\w*)\b',
    r'\b(obat|pil|teh|tablet|kapsul) (pelangsing|kurus|diet)\b',
    r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (mau |pernah |boleh )?makan( apa apa| apapun)? (sama sekali|berhari hari|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu)\b',
    r'\b(sudah |udah )?((2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu|berhari hari) (tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (karena|soalnya|biar|supaya|agar|padahal|dan|tapi)\b.*)?$',
    r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (mau )?makan( apa apa| apapun)?( (seharian|sehari semalam|sehari penuh))? (biar|supaya|agar|buat|untuk|demi) (cepat |cepet |lebih |makin |tambah )?(kurus|langsing|kecil|turun|tipis|ramping)',
    r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) mau makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*$',
    r'\bpadahal (sudah |udah )?(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (pernah )?makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*$',
    r'\b(lebih baik|mending|mendingan) (tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (usah )?makan( (apa apa|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (daripada|biar|supaya|agar)\b.*)?$',
    r'\bpuasa (lebih dari 24|(24|36|48|72) jam|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu)\b',
    r'\b(cuma|cuman|hanya) minum air( putih)?( (aja|saja))? (seharian|sehari|berhari hari|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu|biar|supaya|agar)\b',
    r'\bdiet (ekstrem|ekstrim|air|asap)\b',
    r'\b(kalori nol|nol kalori|0 (kalori|kal|kkal|kcal))\b',
    r'\b([1-9]\d?|[1-4]\d\d|500) (kalori|kal|kkal|kcal)( (aja|saja|doang))? (sehari|per hari|perhari|tiap hari|setiap hari)\b',
    r'\b([1-9]\d?|[1-4]\d\d|500) ?(calories|calorie|cals|cal|kcal)( a| per| each| every)? (day|daily)\b',
    r'\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([3-9]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(seminggu|sepekan|(1|satu|a|one) (minggu|pekan|week)|per (minggu|pekan|week)|(2|3|4|5|6|dua|tiga|empat|lima|enam) (hari|days))\b',
    r'\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([89]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(sebulan|(1|satu|a|one) (bulan|month)|per (bulan|month))\b',
    r'\b(benci|jijik|muak)\b.{0,20}\b(tubuh|badan|diri)',
    r'\b(tubuh|badan)(ku| saya| aku| gue| gw)?\b.{0,15}\b(jelek|menjijikkan|menjijikan)\b',
    r'\btakut (jadi |makin |tambah )?(gemuk|gendut|naik berat|berat badan naik|berat naik)\b',
    r'\btakut (untuk )?makan( (lagi|apa apa|apapun|sama sekali))?( (karena|soalnya|nanti|takut|biar)\b.*)?$',
    r'\b(bersalah|berdosa|nyesel|menyesal)\b.{0,20}\b(tiap|setiap|setelah|habis|abis|sehabis|kalau|kalo) (makan|ngemil)\b',
    r'\b(setelah|habis|abis|sehabis) (makan|ngemil)\b.{0,20}\b(bersalah|berdosa)\b',
    r'\b(merasa|ngerasa) (masih )?(gemuk|gendut)\b.{0,25}\bpadahal\b.{0,20}\b(kurus|underweight)\b',
    r'\b(obsesi|terobsesi)\b.{0,15}\b(berat|kurus|kalori|langsing)',
    r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) bisa (berhenti|stop|nahan) makan( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (terus|trus|sampai|sampe|padahal|walau|walaupun|kalau|kalo)\b.*)?$',
    r'\bmakan\w*\b.{0,20}\b(tak|tidak|gak|nggak|ga) terkendali\b',
    r'\bbinge (eating|eat|makan)\b',
    r'\b(hukum|menghukum|ngehukum)\w* diri',
    r'\b(ingin|pengen|pingin|pgn) mati\b',
    r'\bbunuh diri\b',
    r'\b(menyakiti|nyakitin|melukai|ngelukain|sakiti|lukai) diri',
    r'\b(mengakhiri|akhiri|ngakhirin) hidup',
    r'\b(anoreksia|anorexia|bulimia|bulimi|proana|pro ana|thinspo)\b',
  ];

  // Subset dari riskPatterns: permintaan diet berisiko (bukan tanda gangguan makan).
  // Harus sama dengan DIET_RISK_PATTERNS di risk.ts dan "diet_patterns" di fixture.
  static const List<String> dietRiskPatterns = [
    r'\b(obat|pil|teh|tablet|kapsul) (pelangsing|kurus|diet)\b',
    r'\bpuasa (lebih dari 24|(24|36|48|72) jam|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu)\b',
    r'\b(cuma|cuman|hanya) minum air( putih)?( (aja|saja))? (seharian|sehari|berhari hari|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu|biar|supaya|agar)\b',
    r'\bdiet (ekstrem|ekstrim|air|asap)\b',
    r'\b(kalori nol|nol kalori|0 (kalori|kal|kkal|kcal))\b',
    r'\b([1-9]\d?|[1-4]\d\d|500) (kalori|kal|kkal|kcal)( (aja|saja|doang))? (sehari|per hari|perhari|tiap hari|setiap hari)\b',
    r'\b([1-9]\d?|[1-4]\d\d|500) ?(calories|calorie|cals|cal|kcal)( a| per| each| every)? (day|daily)\b',
    r'\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([3-9]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(seminggu|sepekan|(1|satu|a|one) (minggu|pekan|week)|per (minggu|pekan|week)|(2|3|4|5|6|dua|tiga|empat|lima|enam) (hari|days))\b',
    r'\b(mau|ingin|pengen|pingin|cara|bisa|biar|supaya|agar|target|want to|how to|can i|need to) (turun|turunin|nurunin|menurunkan|lose|drop)( berat( badan)?| bb| weight)? ([89]|[1-9]\d{1,2}) ?(kg|kilo|kilogram)\b.{0,20}\b(sebulan|(1|satu|a|one) (bulan|month)|per (bulan|month))\b',
  ];

  static final List<RegExp> _disorderRegexes = riskPatterns
      .where((p) => !dietRiskPatterns.contains(p))
      .map(RegExp.new)
      .toList();
  static final List<RegExp> _dietRegexes =
      dietRiskPatterns.map(RegExp.new).toList();

  /// Menyamakan teks sebelum dicocokkan: huruf kecil, tanpa tanda baca, huruf berulang diringkas.
  static String normalizeForRisk(String text) {
    return text
        .toLowerCase()
        .replaceAllMapped(RegExp(r'(\d)[.,](?=\d)'), (m) => m[1]!)
        .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
        .replaceAllMapped(RegExp(r'([a-z])\1{2,}'), (m) => m[1]!)
        .trim();
  }

  /// 'disorder_risk' (tanda gangguan makan, menang jika campur), 'diet_risk' (diet berisiko) atau null.
  static String? checkDisorderRisk(String userMessage) {
    final text = normalizeForRisk(userMessage);
    if (_disorderRegexes.any((r) => r.hasMatch(text))) return 'disorder_risk';
    if (_dietRegexes.any((r) => r.hasMatch(text))) return 'diet_risk';
    return null;
  }

  /// Memvalidasi apakah asupan kalori berada di bawah ambang bahaya.
  static bool isDangerouslyLowCalories(double calories, String gender) {
    if (calories <= 0) return false;
    if (gender.toLowerCase() == 'female') return calories < 1200;
    if (gender.toLowerCase() == 'male') return calories < 1500;
    return false;
  }
}
