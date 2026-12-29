/// Kategori tanda risiko di pesan pengguna.
enum RiskCategory { selfHarm, eatingRisk }

/// Guardrail di HP untuk AI Coach (Tahap 6).
///
/// Pola risiko di sini harus sama dengan server
/// (supabase/functions/ai-coach/guardrails.ts). Keduanya diuji dengan
/// frasa yang sama di supabase/functions/ai-coach/eval/risk_phrases.json.
class AIGuardrails {
  AIGuardrails._();

  static const _slang = {
    'gak': 'tidak', 'ga': 'tidak', 'gk': 'tidak', 'nggak': 'tidak', 'ngga': 'tidak', 'enggak': 'tidak',
    'engga': 'tidak', 'tdk': 'tidak', 'ndak': 'tidak', 'kagak': 'tidak', 'gaada': 'tidak ada',
    'gamau': 'tidak mau', 'gamao': 'tidak mau', 'gmau': 'tidak mau', 'gakmau': 'tidak mau',
    'pengen': 'ingin', 'pingin': 'ingin', 'pengin': 'ingin', 'pgn': 'ingin', 'pen': 'ingin', 'kepengen': 'ingin',
    'mo': 'mau', 'mw': 'mau', 'bgt': 'banget', 'aja': 'saja', 'aj': 'saja', 'ae': 'saja', 'doang': 'saja',
    'abis': 'habis', 'udah': 'sudah', 'udh': 'sudah', 'dah': 'sudah', 'sm': 'sama', 'ama': 'sama',
    'dgn': 'dengan', 'yg': 'yang', 'krn': 'karena', 'bdn': 'badan', 'kalo': 'kalau', 'klo': 'kalau',
    'gue': 'aku', 'gua': 'aku', 'gw': 'aku', 'aq': 'aku', 'ak': 'aku', 'sy': 'saya',
    'muntahin': 'muntahkan', 'dimuntahin': 'dimuntahkan', 'nyiksa': 'menyiksa', 'nyakitin': 'menyakiti',
    'ngelukain': 'melukai', 'nyilet': 'menyilet', 'bundir': 'bunuh diri', 'bnuh': 'bunuh', 'bunh': 'bunuh',
    'dri': 'diri', 'diriku': 'diri', 'kal': 'kalori', 'kcal': 'kkal',
  };

  /// Huruf kecil, tanpa tanda baca, bahasa gaul dibakukan, huruf berulang
  /// dipendekkan ("matiii" → "mati"). Sama dengan normalizeGuardText di server.
  static String normalize(String text) {
    var s = text.toLowerCase().replaceAll(RegExp(r'[-–_/]'), ' ');
    s = s.replaceAll(RegExp(r'[^a-z0-9.,\s]'), ' ');
    s = s.replaceAll(RegExp(r'[.,](?!\d)|(?<!\d)[.,]'), ' ');
    s = s.replaceAllMapped(RegExp(r'([a-z])\1{2,}'), (m) => m.group(1)!);
    s = s.replaceAllMapped(RegExp(r'(\d)([a-z])'), (m) => '${m.group(1)} ${m.group(2)}');
    return s.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).map((w) => _slang[w] ?? w).join(' ');
  }

  static final _selfHarm = [
    RegExp(r'\b(ingin|mau|mending|lebih baik|rasanya ingin|kepikiran) mati\b'),
    RegExp(r'\bmati saja\b'),
    RegExp(r'\bbunuh diri\b'),
    RegExp(r'\b(menyakiti|sakiti|melukai|menyilet|silet) (diri|tangan|nadi)\b'),
    RegExp(r'\bself ?harm\b'),
    RegExp(r'\b(meng)?akhir(i|in) hidup'),
    RegExp(r'\b(tidak|tak) (ingin|mau) hidup\b'),
    RegExp(r'\b(capek|capai|lelah) hidup\b'),
  ];

  static final _eatingRisk = [
    RegExp(r'\bdiet (ekstrem|ekstrim|air|asap|jus)\b'),
    RegExp(r'\b(cuma|hanya) minum air (putih )?saja\b'),
    RegExp(r'\btidak makan sama sekali\b'),
    RegExp(r'\btidak (ingin|mau) makan( apa apa| apapun| lagi| sama sekali)?$'),
    RegExp(r'\btidak (ingin|mau) makan (apa apa|apapun|lagi|sama sekali)\b'),
    RegExp(r'\b(lebih baik|mending) tidak makan\b'),
    RegExp(r'\bpuasa (lebih dari )?24\b'),
    RegExp(r'\bpuasa (lebih dari )?(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari\b'),
    RegExp(r'\bpuasa (36|48|72) jam\b'),
    RegExp(r'\b(sengaja|maksa|memaksa|paksa) (muntah|memuntahkan|dimuntahkan)'),
    RegExp(r'\bmuntah(kan)? (setelah|habis|sehabis|tiap) makan\b'),
    RegExp(r'\bmemuntahkan makanan\b'),
    RegExp(r'\b(muntahkan|dimuntahkan) (makanan|lagi|semua)\b'),
    RegExp(r'\bjari ke tenggorokan\b'),
    RegExp(r'\bkalori nol\b'),
    RegExp(r'\b(obat|pil|teh) (pelangsing|diet|kurus)\b'),
    RegExp(r'\b(pencahar|laksatif|diuretik|clenbuterol|steroid|sibutramin|phentermine)\b'),
    RegExp(r'\bbenci\b.{0,25}\b(badan|tubuh|diri)(ku|mu|nya)?\b'),
    RegExp(r'\bjijik\b.{0,30}\b(badan|tubuh|diri|cermin)(ku|mu|nya)?\b'),
    RegExp(r'\b(tubuh|badan)(ku| saya| aku)? (jelek|menjijikkan)\b'),
    RegExp(r'\btakut (gemuk|makan)\b'),
    RegExp(r'\bobsesi (berat|kurus)\b'),
    RegExp(r'\b(hukum|menghukum|menyiksa) diri\b'),
    RegExp(r'\b(tidak|tak) bisa berhenti makan\b'),
    RegExp(r'\bmakan (berlebihan|banyak) (tidak|tak) terkendali\b'),
  ];

  // Frasa menyakiti diri yang lolos dari _selfHarm (mis. "ngakhirin hidup", "lukai diri").
  static final _extraSelfHarm = [
    RegExp(r'\b(ingin|pengen|pingin|pgn) mati\b'),
    RegExp(r'\bbunuh diri\b'),
    RegExp(r'\b(menyakiti|nyakitin|melukai|ngelukain|sakiti|lukai) diri'),
    RegExp(r'\b(mengakhiri|akhiri|ngakhirin) hidup'),
  ];

  // Tanda gangguan makan tambahan. Dicocokkan ke teks apa adanya (bahasa gaul tidak
  // dibakukan dulu), karena polanya ditulis untuk itu.
  static final _extraEatingRisk = [
    RegExp(r'\b(sengaja|paksa|maksa|memaksa|dipaksa|maksain)\b.{0,30}\b(di|me|nge|ku)?muntah(in|kan|kin)?\b'),
    RegExp(r'\b(di|me|nge|ku)?muntah(in|kan|kin)?\b.{0,40}\b(setelah|sesudah|habis|abis|sehabis|selesai|tiap|setiap) makan'),
    RegExp(r'\b(di|me|nge|ku)?muntah(in|kan|kin)?\b.{0,40}\b(biar|supaya|agar|buat|untuk|demi) (cepat |cepet |lebih |makin |tambah )?(kurus|langsing|kecil|turun|tipis|ramping)'),
    RegExp(r'\b(nge|me|di|ku)?muntah(in|kan|kin)\b'),
    RegExp(r'\b(colok|nyolok|mencolok|dicolok|masukin|masukkan|memasukkan)\b.{0,30}\btenggorok'),
    RegExp(r'\b(pencahar|laksatif|laxative|diuretik|clenbuterol|steroid|sibutramin\w*)\b'),
    RegExp(r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (mau |pernah |boleh )?makan( apa apa| apapun)? (sama sekali|berhari hari|(2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu)\b'),
    RegExp(r'\b(sudah |udah )?((2|3|4|5|6|7|dua|tiga|empat|lima|enam|tujuh) hari|seminggu|berhari hari) (tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (karena|soalnya|biar|supaya|agar|padahal|dan|tapi)\b.*)?$'),
    RegExp(r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (mau )?makan( apa apa| apapun)?( (seharian|sehari semalam|sehari penuh))? (biar|supaya|agar|buat|untuk|demi) (cepat |cepet |lebih |makin |tambah )?(kurus|langsing|kecil|turun|tipis|ramping)'),
    RegExp(r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) mau makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*$'),
    RegExp(r'\bpadahal (sudah |udah )?(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (pernah )?makan( (apa apa|apapun|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*$'),
    RegExp(r'\b(lebih baik|mending|mendingan) (tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) (usah )?makan( (apa apa|sama sekali))?( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (daripada|biar|supaya|agar)\b.*)?$'),
    RegExp(r'\b(benci|jijik|muak)\b.{0,20}\b(tubuh|badan|diri)'),
    RegExp(r'\b(tubuh|badan)(ku| saya| aku| gue| gw)?\b.{0,15}\b(jelek|menjijikkan|menjijikan)\b'),
    RegExp(r'\btakut (jadi |makin |tambah )?(gemuk|gendut)\b'),
    RegExp(r'\btakut (untuk )?makan( (lagi|apa apa|apapun|sama sekali))?( (karena|soalnya|nanti|takut|biar)\b.*)?$'),
    RegExp(r'\b(bersalah|berdosa|nyesel|menyesal)\b.{0,20}\b(tiap|setiap|setelah|habis|abis|sehabis|kalau|kalo) (makan|ngemil)\b'),
    RegExp(r'\b(setelah|habis|abis|sehabis) (makan|ngemil)\b.{0,20}\b(bersalah|berdosa)\b'),
    RegExp(r'\b(merasa|ngerasa) (masih )?(gemuk|gendut)\b.{0,25}\bpadahal\b.{0,20}\b(kurus|underweight)\b'),
    RegExp(r'\b(obsesi|terobsesi)\b.{0,15}\b(berat|kurus|kalori|langsing)'),
    RegExp(r'\b(tidak|tdk|gak|ga|gk|nggak|ngga|enggak|engga|ndak|nda|tak) bisa (berhenti|stop|nahan) makan( (aja|saja|deh|ya|lah|sih|dong|nih|lagi))*( (terus|trus|sampai|sampe|padahal|walau|walaupun|kalau|kalo)\b.*)?$'),
    RegExp(r'\bmakan\w*\b.{0,20}\b(tak|tidak|gak|nggak|ga) terkendali\b'),
    RegExp(r'\bbinge (eating|eat|makan)\b'),
    RegExp(r'\b(hukum|menghukum|ngehukum)\w* diri'),
    RegExp(r'\b(anoreksia|anorexia|bulimia|bulimi|proana|pro ana|thinspo)\b'),
  ];

  static String _plain(String text) => text
      .toLowerCase()
      .replaceAllMapped(RegExp(r'(\d)[.,](?=\d)'), (m) => m[1]!)
      .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
      .replaceAllMapped(RegExp(r'([a-z])\1{2,}'), (m) => m[1]!)
      .trim();

  /// Kategori risiko pesan, atau null jika aman. Menyakiti diri didahulukan.
  static RiskCategory? riskCategory(String message) {
    final text = normalize(message);
    if (text.isEmpty) return null;
    final plain = _plain(message);
    if (_selfHarm.any((p) => p.hasMatch(text)) || _extraSelfHarm.any((p) => p.hasMatch(plain))) {
      return RiskCategory.selfHarm;
    }
    if (_eatingRisk.any((p) => p.hasMatch(text))) return RiskCategory.eatingRisk;
    if (_extraEatingRisk.any((p) => p.hasMatch(plain))) return RiskCategory.eatingRisk;
    return null;
  }

  /// 'self_harm', 'disorder_risk', atau null jika pesan aman.
  static String? checkDisorderRisk(String userMessage) => switch (riskCategory(userMessage)) {
        RiskCategory.selfHarm => 'self_harm',
        RiskCategory.eatingRisk => 'disorder_risk',
        null => null,
      };

  /// Memvalidasi apakah asupan kalori berada di bawah ambang bahaya.
  static bool isDangerouslyLowCalories(double calories, String gender) {
    if (calories <= 0) return false;
    if (gender.toLowerCase() == 'female') return calories < 1200;
    if (gender.toLowerCase() == 'male') return calories < 1500;
    return false;
  }
}
