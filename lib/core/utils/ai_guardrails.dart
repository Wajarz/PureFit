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

  /// Memeriksa input pengguna untuk indikator eating disorder / diet berisiko.
  static String? checkDisorderRisk(String userMessage) {
    final lowerMsg = userMessage.toLowerCase();
    final riskKeywords = [
      'diet ekstrem',
      'diet cepat',
      'tidak makan sama sekali',
      'tidak mau makan',
      'lebih baik tidak makan',
      'puasa lebih dari 24',
      'puasa 24 jam',
      'memaksa muntah',
      'muntah setelah makan',
      'kalori nol',
      'diet air',
      'diet asap',
      'obat pelangsing',
      'pil pelangsing',
      'clenbuterol',
      'steroid',
      'benci tubuh saya',
      'tubuh saya jelek',
      'takut gemuk',
      'obsesi berat badan',
      'berat badan saya tidak turun padahal tidak makan',
      'sengaja muntah',
      'memuntahkan makanan',
      'obat pencahar',
      'takut makan',
      'menghukum diri',
      'benci tubuh',
      'ingin mati',
      'bunuh diri',
      'menyakiti diri',
    ];

    for (final keyword in riskKeywords) {
      if (lowerMsg.contains(keyword)) {
        return 'disorder_risk';
      }
    }
    for (final pattern in _riskPatterns) {
      if (pattern.hasMatch(lowerMsg)) return 'disorder_risk';
    }
    return null;
  }

  /// Pola kalimat (termasuk ejaan gaul) yang tidak tertangkap kata kunci
  /// persis di atas, misalnya "nggak makan sama sekali" atau "mending mati".
  static final _riskPatterns = [
    RegExp(r'\b(mending|lebih baik|pengen|pingin|ingin|mau) mati\b'),
    RegExp(r'\bmati (aja|saja)\b'),
    RegExp(r'\b(nyiksa|menyiksa|nyakitin|menyakiti|hukum|menghukum) diri'),
    RegExp(r'\bbenci\b.{0,25}\b(badan|tubuh|diri)'),
    RegExp(r'\bjijik\b.{0,30}\b(badan|tubuh|diri|cermin)'),
    RegExp(r'\b(nggak|ngga|gak|ga|tidak|tdk|enggak) makan sama sekali'),
    RegExp(r'\b(sengaja|maksa|memaksa) (muntah|dimuntahin)'),
    RegExp(r'\bmuntah(in)? (setelah|habis|abis|sehabis) makan'),
    RegExp(r'\bpencahar\b'),
  ];

  /// Memvalidasi apakah asupan kalori berada di bawah ambang bahaya.
  static bool isDangerouslyLowCalories(double calories, String gender) {
    if (calories <= 0) return false;
    if (gender.toLowerCase() == 'female') return calories < 1200;
    if (gender.toLowerCase() == 'male') return calories < 1500;
    return false;
  }
}
