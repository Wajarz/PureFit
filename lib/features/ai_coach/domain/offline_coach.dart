import 'package:purefit/core/utils/ai_guardrails.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_search.dart';
import 'package:purefit/features/profile/domain/food_restrictions.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

/// Jawaban berbasis aturan saat server AI tidak bisa dihubungi.
/// Guardrails tetap diterapkan sama seperti di server.
class OfflineCoach {
  const OfflineCoach._();

  /// Ide menu (nama, kkal, tag bahan untuk alergi/preferensi), terbesar dulu.
  static const _menuIdeas = <(String, int, Set<String>)>[
    ('Nasi merah + ayam panggang + tumis sayur', 500, {'daging', 'Kedelai'}),
    ('Gado-gado porsi wajar', 400, {'Kacang', 'Kedelai', 'Telur'}),
    ('Sup ayam + sayur', 250, {'daging'}),
    ('Telur rebus + buah', 150, {'Telur'}),
    ('Yogurt plain + pisang', 150, {'Susu/laktosa'}),
    ('Sayur bening + tahu kukus', 100, {'Kedelai'}),
    ('Telur rebus 1 butir', 75, {'Telur'}),
    ('Buah potong, misalnya pepaya atau semangka', 60, <String>{}),
  ];

  static const _proteinSources = <(String, Set<String>)>[
    ('telur', {'Telur'}),
    ('tahu', {'Kedelai'}),
    ('tempe', {'Kedelai'}),
    ('ikan', {'ikan', 'Seafood'}),
    ('ayam', {'daging'}),
  ];

  static final _lowCalorieTarget = RegExp(
      r'\b(\d{3,4}) (kalori|kal|kkal|kcal)( (aja|saja|doang))? (sehari|per hari|perhari|tiap hari|setiap hari|harian)\b|\b(target|diet|defisit)\b.{0,15}\b(\d{3,4}) (kalori|kal|kkal|kcal)\b');

  static const _foodStopwords = {
    'berapa', 'brp', 'kalori', 'kkal', 'kcal', 'kal', 'kandungan', 'jumlah', 'ada', 'di', 'dalam',
    'satu', 'se', 'sepiring', 'semangkuk', 'sebutir', 'sepotong', 'porsi', 'piring', 'mangkuk',
    'butir', 'potong', 'buah', 'gelas', 'itu', 'ini', 'sih', 'ya', 'yang', 'kah', 'nya', 'dong',
    'deh', 'aku', 'saya',
  };

  static String reply(
    String text, {
    required UserProfile profile,
    required TrackingState tracking,
    required double currentWeight,
  }) {
    final lower = text.toLowerCase();

    final risk = AIGuardrails.checkDisorderRisk(text);
    if (risk == 'disorder_risk') {
      return 'Terima kasih sudah mau bercerita. Yang kamu rasakan itu penting, dan kamu tidak harus menghadapinya sendirian. '
          'Aku sarankan bicara dengan psikolog, dokter, atau orang yang kamu percaya. '
          'Kalau kamu merasa ingin menyakiti diri, segera hubungi 112 atau layanan SEJIWA di 119 ekstensi 8.';
    }
    if (risk == 'diet_risk') {
      final parts = <String>[
        'Aku tidak menyarankan makan di bawah **${formatThousands(profile.minimumCalories)} kkal** sehari, puasa panjang, atau obat pelangsing tanpa pengawasan dokter, karena risikonya lebih besar dari manfaatnya.',
      ];
      if (profile.goalType == 'weight_loss' && !profile.pregnantOrBreastfeeding) {
        parts.add(
            'Turun sekitar 0,5 kg per minggu dengan target harianmu sekarang (**${formatThousands(tracking.targetCalories)} kkal**) lebih aman dan lebih mudah dijaga.');
      }
      if (profile.pregnantOrBreastfeeding) {
        parts.add('Saat hamil atau menyusui, defisit kalori tidak disarankan; diskusikan kebutuhanmu dengan dokter atau bidan.');
      }
      parts.add('Kalau kamu merasa tertekan soal makan atau berat badan, bicara dengan dokter, ahli gizi, atau psikolog bisa sangat membantu.');
      return parts.join(' ');
    }

    final normalized = AIGuardrails.normalizeForRisk(text);
    final low = _lowCalorieTarget.firstMatch(normalized);
    if (low != null) {
      final value = int.tryParse(low.group(1) ?? low.group(7) ?? '');
      if (value != null && value < profile.minimumCalories) {
        return 'Aku tidak menyarankan asupan di bawah **${formatThousands(profile.minimumCalories)} kkal** per hari tanpa pengawasan tenaga medis. '
            'Target harianmu saat ini sekitar **${formatThousands(tracking.targetCalories)} kkal**. Kalau terasa berat, kita bisa cari strategi yang lebih aman dan realistis.';
      }
    }

    if (lower.contains('diabetes') ||
        lower.contains('hipertensi') ||
        lower.contains('hamil') ||
        lower.contains('menyusui') ||
        lower.contains('penyakit') ||
        lower.contains('obat')) {
      return 'Untuk kondisi medis atau obat-obatan, saran terbaik datang dari dokter atau ahli gizi yang memahami kondisimu. '
          'Aku bisa membantu mencatat pola makan supaya mudah didiskusikan saat konsultasi.';
    }

    String remainingReply() {
      final burned = tracking.burnedCalories > 0
          ? 'Target harianmu **${formatThousands(tracking.targetCalories)} kkal**, ditambah **${formatThousands(tracking.burnedCalories)} kkal** dari olahraga. '
          : 'Target harianmu **${formatThousands(tracking.targetCalories)} kkal**. ';
      return '${burned}Sudah tercatat **${formatThousands(tracking.consumedCalories)} kkal**, jadi sisa sekitar **${formatThousands(tracking.remainingCalories)} kkal**.\n'
          '- Pilih kombinasi protein + sayur + karbohidrat secukupnya\n'
          '- Minuman manis cepat menghabiskan jatah kalori';
    }

    if (lower.contains('sisa') || lower.contains('target') || lower.contains('butuh')) {
      return remainingReply();
    }

    if (lower.contains('kalori') || lower.contains('kkal') || lower.contains('kcal')) {
      final food = _foodAnswer(normalized);
      if (food != null) return food;
      return remainingReply();
    }

    if (lower.contains('menu') ||
        lower.contains('makan') ||
        lower.contains('resep') ||
        lower.contains('protein')) {
      final remaining = tracking.remainingCalories;
      bool ok(Set<String> tags) =>
          allowedFor(tags, allergies: profile.allergies, dietPreferences: profile.dietPreferences);
      final fits = _menuIdeas
          .where((m) => ok(m.$3))
          .where((m) => m.$2 <= remaining)
          .take(3)
          .map((m) => '- ${m.$1} (±${m.$2} kkal)')
          .join('\n');
      final adjusted = profile.allergies.isNotEmpty || profile.dietPreferences.isNotEmpty
          ? '\nSudah disesuaikan dengan alergi dan preferensimu.'
          : '';
      if (fits.isEmpty && remaining > 60) {
        return 'Aku belum punya contoh menu yang cocok dengan alergi dan preferensimu. Pilih sayur, buah, dan sumber protein yang aman untukmu.';
      }
      if (remaining > 600) {
        final sources = _proteinSources.where((p) => ok(p.$2)).map((p) => p.$1).toList();
        final sourceLine =
            sources.isEmpty ? '' : '\nSumber protein terjangkau: ${sources.join(', ')}.';
        return 'Sisa kalorimu masih cukup lega. Contoh menu:\n$fits$adjusted$sourceLine';
      }
      if (fits.isEmpty) {
        return 'Jatah kalori hari ini hampir habis (sisa **${formatThousands(remaining)} kkal**). '
            'Kalau masih lapar, tidak apa-apa makan sedikit lagi: pilih yang ringan seperti buah potong atau sayur bening. '
            'Sedikit lewat target tidak masalah, besok lanjut seperti biasa.';
      }
      return 'Sisa kalorimu **${formatThousands(remaining)} kkal**. Pilihan yang masih muat:\n$fits$adjusted';
    }

    if (lower.contains('olahraga') ||
        lower.contains('latihan') ||
        lower.contains('gym') ||
        lower.contains('jalan')) {
      return 'Untuk mulai, coba **20–30 menit jalan cepat** atau latihan kekuatan ringan 2–3 kali seminggu. '
          'Pilih aktivitas yang kamu nikmati supaya konsisten. Jangan lupa pemanasan dan minum air.';
    }

    if (lower.contains('berat') ||
        lower.contains('timbang') ||
        lower.contains('progres') ||
        lower.contains('stagnan')) {
      return 'Berat terakhirmu **${currentWeight.toStringAsFixed(1)} kg** dengan target **${profile.targetWeightKg.toStringAsFixed(1)} kg**. '
          'Fluktuasi harian itu normal, fokus pada tren 2–4 minggu. Buka halaman Berat Badan untuk melihat grafik dan prediksinya.';
    }

    if (lower.contains('air') || lower.contains('minum')) {
      return 'Hari ini kamu sudah minum **${tracking.waterMl} ml**. Targetkan sekitar 2–2,5 liter, dibagi sepanjang hari. '
          'Saat olahraga atau cuaca panas, kebutuhan bisa lebih tinggi.';
    }

    if (lower.contains('gagal') ||
        lower.contains('sedih') ||
        lower.contains('capek') ||
        lower.contains('malas')) {
      return 'Terima kasih sudah jujur. Progres tidak harus sempurna. Pilih satu langkah kecil hari ini, misalnya minum segelas air atau jalan 10 menit. '
          'Konsistensi yang lembut biasanya lebih bertahan.';
    }

    return 'Aku bisa membantu soal menu, sisa kalori, olahraga, air minum, dan progres berat badan. '
        'Coba tanyakan, misalnya: "Sisa kalori hari ini?" atau "Ide menu tinggi protein".';
  }

  /// Jawaban kalori untuk satu makanan dari database bawaan, atau null jika tidak yakin.
  static String? _foodAnswer(String normalized) {
    final n = RegExp(r'\d+')
        .allMatches(normalized)
        .map((m) => int.parse(m.group(0)!))
        .firstWhere((v) => v >= 1 && v <= 20, orElse: () => 1);
    final query = normalized
        .split(' ')
        .where((w) => w.isNotEmpty && !RegExp(r'^\d+$').hasMatch(w) && !_foodStopwords.contains(w))
        .join(' ');
    if (query.length < 3) return null;
    final results = FoodSearch.search(indonesianFoods, query, limit: 1);
    if (results.isEmpty || FoodSearch.score(results.first, query) < 30) return null;
    final best = results.first;
    int per(double p100) => (n * best.servingSize * p100 / 100).round();
    final grams = '${formatThousands(best.servingSize)} ${best.unit}';
    final macros =
        'Protein ${per(best.proteinPer100)} g, karbo ${per(best.carbsPer100)} g, lemak ${per(best.fatPer100)} g.';
    final head = n == 1
        ? '**${best.name}**: sekitar **${formatThousands(per(best.caloriesPer100))} kkal** per ${best.servingLabel} ($grams).'
        : '**$n × ${best.name}** (${best.servingLabel}, $grams): sekitar **${formatThousands(per(best.caloriesPer100))} kkal**.';
    return '$head $macros Angka dari database PureFit (TKPI); porsi di rumah bisa berbeda.';
  }
}
