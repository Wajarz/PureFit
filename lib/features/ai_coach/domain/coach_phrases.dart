import 'dart:math';

/// Kalimat pembuka dan penutup yang bervariasi supaya jawaban tanpa LLM
/// tidak terasa seperti template. Nada ramah, tidak menghakimi.
class CoachPhrases {
  const CoachPhrases._();

  static String _pick(List<String> options, Random random) => options[random.nextInt(options.length)];

  /// "Selamat pagi" / "Selamat siang" / ... sesuai jam.
  static String timeGreeting(DateTime now) {
    final hour = now.hour;
    if (hour >= 4 && hour < 11) return 'Selamat pagi';
    if (hour >= 11 && hour < 15) return 'Selamat siang';
    if (hour >= 15 && hour < 19) return 'Selamat sore';
    return 'Selamat malam';
  }

  static String _firstName(String name) {
    final first = name.trim().split(RegExp(r'\s+')).first;
    return first.isEmpty ? 'kamu' : first;
  }

  /// Pembuka untuk saran menu, sesuai waktu.
  static String menuOpener(String name, DateTime now, Random random) {
    final who = _firstName(name);
    final hour = now.hour;
    final byTime = hour >= 21 || hour < 4
        ? ['Malam-malam lapar ya, $who?', 'Lapar tengah malam itu wajar kok, $who.']
        : hour < 11
            ? ['${timeGreeting(now)}, $who! Sarapan dulu biar semangat.', 'Pagi, $who! Yuk isi energi.']
            : hour < 15
                ? ['${timeGreeting(now)}, $who! Waktunya makan siang.', 'Siang, $who! Ini beberapa ide.']
                : ['${timeGreeting(now)}, $who!', 'Hai $who, ini beberapa ide buatmu.'];
    return _pick([...byTime, 'Oke $who, ini pilihan yang cocok.', 'Siap, $who!'], random);
  }

  static String menuCloser(Random random) => _pick([
        'Ketuk **Simpan ke catatan makan** pada menu yang kamu pilih.',
        'Pilih yang paling kamu suka, lalu ketuk **Simpan ke catatan makan**.',
        'Kurang cocok? Ketuk **Kasih pilihan lain**. Kalau sudah pas, simpan ke catatan makan.',
        'Selamat makan! Ketuk **Simpan ke catatan makan** supaya sisa kalorimu ikut terhitung.',
      ], random);

  static String statusOpener(String name, DateTime now, Random random) {
    final who = _firstName(name);
    return _pick([
      '${timeGreeting(now)}, $who.',
      'Ini rangkumanmu hari ini, $who.',
      'Oke $who, aku cek dulu ya.',
      'Siap, $who!',
    ], random);
  }

  static String statusCloser(int remaining, Random random) => remaining > 0
      ? _pick([
          'Mau aku carikan menu yang muat di sisa kalorimu?',
          'Butuh ide menu? Tanya saja "menu makan sekarang".',
          'Tetap semangat, kamu sudah di jalur yang baik.',
        ], random)
      : _pick([
          'Tidak apa-apa sesekali lewat. Besok mulai lagi dengan seimbang.',
          'Kalau masih lapar, pilih air putih, teh tawar, atau sayur rebus.',
          'Yang penting konsisten dalam seminggu, bukan sempurna setiap hari.',
        ], random);

  static String exerciseOpener(String name, DateTime now, Random random) {
    final who = _firstName(name);
    return _pick([
      '${timeGreeting(now)}, $who! Yuk bergerak.',
      'Oke $who, ini latihan yang pas buatmu.',
      'Siap, $who! Ini rencana latihannya.',
      'Mantap, $who mau olahraga!',
    ], random);
  }

  static String exerciseCloser(Random random) => _pick([
        'Mulai dengan pemanasan 5 menit dan jangan lupa minum air.',
        'Kalau terasa nyeri atau pusing, berhenti dan istirahat dulu ya.',
        'Setelah selesai, catat di layar **Olahraga** supaya kalorinya ikut terhitung.',
        'Pelan tapi rutin lebih baik daripada berat tapi jarang.',
      ], random);
}
