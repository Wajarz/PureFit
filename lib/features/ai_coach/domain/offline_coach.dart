import 'package:purefit/core/utils/ai_guardrails.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

/// Jawaban berbasis aturan saat server AI tidak bisa dihubungi.
/// Guardrails tetap diterapkan sama seperti di server.
class OfflineCoach {
  const OfflineCoach._();

  /// Ide menu (nama, kkal), terbesar dulu.
  static const _menuIdeas = [
    ('Nasi merah + ayam panggang + tumis sayur', 500),
    ('Gado-gado porsi wajar', 400),
    ('Sup ayam + sayur', 250),
    ('Telur rebus + buah', 150),
    ('Yogurt plain + pisang', 150),
    ('Sayur bening + tahu kukus', 100),
    ('Telur rebus 1 butir', 75),
    ('Buah potong, misalnya pepaya atau semangka', 60),
  ];

  static String reply(
    String text, {
    required UserProfile profile,
    required TrackingState tracking,
    required double currentWeight,
  }) {
    final lower = text.toLowerCase();

    if (AIGuardrails.checkDisorderRisk(text) != null) {
      return 'Terima kasih sudah mau bercerita. Yang kamu rasakan itu penting, dan kamu tidak harus menghadapinya sendirian. '
          'Aku sarankan bicara dengan psikolog, dokter, atau orang yang kamu percaya. '
          'Kalau kamu merasa ingin menyakiti diri, segera hubungi 112 atau layanan SEJIWA di 119 ekstensi 8.';
    }

    final numbers = RegExp(r'\d+')
        .allMatches(text)
        .map((match) => int.tryParse(match.group(0) ?? ''))
        .whereType<int>()
        .toList();
    if ((lower.contains('kalori') || lower.contains('kcal') || lower.contains('kkal')) &&
        numbers.any((value) =>
            AIGuardrails.isDangerouslyLowCalories(value.toDouble(), profile.gender))) {
      return 'Aku tidak menyarankan asupan di bawah **${profile.minimumCalories} kkal** per hari tanpa pengawasan tenaga medis. '
          'Target harianmu saat ini sekitar **${tracking.targetCalories} kkal**. Kalau terasa berat, kita bisa cari strategi yang lebih aman dan realistis.';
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

    if (lower.contains('sisa') || lower.contains('kalori') || lower.contains('target')) {
      return 'Target harianmu **${tracking.targetCalories} kkal**. Sudah tercatat **${tracking.consumedCalories} kkal**, jadi sisa sekitar **${tracking.remainingCalories} kkal**.\n'
          '- Pilih kombinasi protein + sayur + karbohidrat secukupnya\n'
          '- Minuman manis cepat menghabiskan jatah kalori';
    }

    if (lower.contains('menu') ||
        lower.contains('makan') ||
        lower.contains('resep') ||
        lower.contains('protein')) {
      final remaining = tracking.remainingCalories;
      final fits = _menuIdeas.where((m) => m.$2 <= remaining).take(3).map((m) => '- ${m.$1} (±${m.$2} kkal)').join('\n');
      if (remaining > 600) {
        return 'Sisa kalorimu masih cukup lega. Contoh menu:\n$fits\n'
            'Sumber protein terjangkau: telur, tahu, tempe, ikan, ayam.';
      }
      if (fits.isEmpty) {
        return 'Jatah kalori hari ini hampir habis (sisa **$remaining kkal**). '
            'Kalau masih lapar, tidak apa-apa makan sedikit lagi: pilih yang ringan seperti buah potong atau sayur bening. '
            'Sedikit lewat target tidak masalah, besok lanjut seperti biasa.';
      }
      return 'Sisa kalorimu **$remaining kkal**. Pilihan yang masih muat:\n$fits';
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
}
