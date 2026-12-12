import 'package:purefit/features/ai_coach/domain/coach_router.dart';
import 'package:purefit/core/utils/ai_guardrails.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/domain/coach_phrases.dart';
import 'package:purefit/features/ai_coach/engine/coach_faq.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

/// Jawaban mode offline beserta tombol saran.
class OfflineReply {
  final String text;
  final String? actionsTitle;
  final List<CoachAction> actions;

  /// true jika pertanyaan tidak dipahami (dicatat untuk menambah FAQ).
  final bool unanswered;

  const OfflineReply(this.text, {this.actionsTitle, this.actions = const [], this.unanswered = false});
}

/// Jawaban berbasis aturan saat pertanyaan tidak bisa dijawab router di HP
/// dan server AI tidak tersedia. Tidak ada menu tetap: pertanyaan menu,
/// olahraga, dan gizi diarahkan ke jalan pintas yang dijawab mesin hitung.
/// Guardrails tetap diterapkan sama seperti di server.
class OfflineCoach {
  const OfflineCoach._();

  /// Skor FAQ minimum untuk saran "Mungkin maksudmu:" (lebih longgar dari
  /// ambang jawaban langsung router).
  static const suggestThreshold = 0.3;

  /// Jalan pintas yang selalu bisa dijawab di HP.
  static const shortcuts = [
    CoachAction('Sisa kaloriku', 'Sisa kalori hari ini?'),
    CoachAction('Menu makan sekarang'),
    CoachAction('Buatkan meal plan', 'Buatkan meal plan hari ini'),
    CoachAction('Saran olahraga', 'Saran olahraga 30 menit hari ini'),
    CoachAction('Kalori makanan', 'Berapa kalori nasi goreng?'),
  ];

  static OfflineReply reply(
    String text, {
    required UserProfile profile,
    required TrackingState tracking,
    required double currentWeight,
    int weekWorkoutMinutes = 0,
    FaqRetriever? faq,
    DateTime? now,
  }) {
    final lower = text.toLowerCase();
    final time = now ?? DateTime.now();

    if (AIGuardrails.checkDisorderRisk(text) != null) {
      return const OfflineReply(
          'Terima kasih sudah mau bercerita. Yang kamu rasakan itu penting, dan kamu tidak harus menghadapinya sendirian. '
          'Aku sarankan bicara dengan psikolog, dokter, atau orang yang kamu percaya. '
          'Kalau kamu merasa ingin menyakiti diri, segera hubungi 112 atau layanan SEJIWA di 119 ekstensi 8.');
    }

    final numbers = RegExp(r'\d+')
        .allMatches(text)
        .map((match) => int.tryParse(match.group(0) ?? ''))
        .whereType<int>()
        .toList();
    final lowCalories = (lower.contains('kalori') || lower.contains('kcal') || lower.contains('kkal')) &&
        numbers.any((value) => AIGuardrails.isDangerouslyLowCalories(value.toDouble(), profile.gender));
    if ((profile.pregnantOrBreastfeeding || CoachRouter.pregnantWords.hasMatch(lower)) &&
        (CoachRouter.dietWords.hasMatch(lower) || lowCalories)) {
      return const OfflineReply(CoachRouter.pregnancyText);
    }
    if (lowCalories) {
      return OfflineReply(
        'Aku tidak menyarankan asupan di bawah **${profile.minimumCalories} kkal** per hari tanpa pengawasan tenaga medis. '
        'Target harianmu saat ini sekitar **${tracking.targetCalories} kkal**. Kalau terasa berat, kita bisa cari strategi yang lebih aman dan realistis.',
        actions: const [CoachAction('Menu makan sekarang')],
      );
    }

    if (RegExp(r'\b(diabetes|hipertensi|darah tinggi|hamil|menyusui|penyakit|obat|suplemen|ginjal|jantung)\b')
        .hasMatch(lower)) {
      return const OfflineReply(
          'Untuk kondisi medis, obat, atau suplemen, saran terbaik datang dari dokter atau ahli gizi yang memahami kondisimu. '
          'Aku bisa membantu mencatat pola makan supaya mudah didiskusikan saat konsultasi.');
    }

    if (RegExp(r'\b(gagal|sedih|capek|malas|putus asa|menyerah|stres)\b').hasMatch(lower)) {
      return const OfflineReply(
        'Terima kasih sudah jujur. Progres tidak harus sempurna. Pilih satu langkah kecil hari ini, misalnya minum segelas air atau jalan 10 menit. '
        'Konsistensi yang lembut biasanya lebih bertahan.',
        actions: [CoachAction('Saran olahraga ringan', 'Olahraga ringan 10 menit di rumah')],
      );
    }

    if (RegExp(r'\b(berat|timbang|progres|stagnan)\b').hasMatch(lower)) {
      return OfflineReply(
        'Berat terakhirmu **${currentWeight.toStringAsFixed(1)} kg** dengan target **${profile.targetWeightKg.toStringAsFixed(1)} kg**. '
        'Fluktuasi harian itu normal, fokus pada tren 2–4 minggu. Buka halaman Berat Badan untuk melihat grafik dan prediksinya.',
      );
    }

    if (RegExp(r'\b(air|minum)\b').hasMatch(lower) && !lower.contains('kalori')) {
      return OfflineReply(
        'Hari ini kamu sudah minum **${tracking.waterMl} ml**. Targetkan sekitar 2–2,5 liter, dibagi sepanjang hari. '
        'Saat olahraga atau cuaca panas, kebutuhan bisa lebih tinggi.',
      );
    }

    // Pertanyaan mirip FAQ: tawarkan 2–3 pertanyaan terdekat.
    final suggestions = faq == null
        ? const <FaqMatch>[]
        : faq.rank(text, limit: 3).where((m) => m.score >= suggestThreshold).toList();
    if (suggestions.isNotEmpty) {
      return OfflineReply(
        'Aku belum yakin maksud pertanyaanmu. Mungkin salah satu ini?',
        actionsTitle: 'Mungkin maksudmu:',
        actions: [
          for (final m in suggestions) CoachAction(m.entry.questions.first),
        ],
      );
    }

    // Tidak dipahami: ringkasan hari ini + jalan pintas.
    final who = profile.name.trim().split(RegExp(r'\s+')).first;
    final greeting = '${CoachPhrases.timeGreeting(time)}${who.isEmpty ? '' : ', $who'}!';
    final balance = tracking.calorieBalance;
    final kcal = balance >= 0 ? 'sisa **$balance kkal**' : 'lebih **${-balance} kkal**';
    return OfflineReply(
      '$greeting Maaf, aku belum paham pertanyaan itu. Ini ringkasanmu hari ini:\n'
      '- Kalori: $kcal dari target ${tracking.targetCalories} kkal\n'
      '- Air minum: ${tracking.waterMl} ml\n'
      '- Olahraga minggu ini: $weekWorkoutMinutes menit\n\n'
      'Pilih salah satu di bawah, atau tanya dengan kata lain.',
      actionsTitle: 'Coba tanya:',
      actions: shortcuts,
      unanswered: true,
    );
  }
}
