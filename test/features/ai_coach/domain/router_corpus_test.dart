import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/domain/coach_router.dart';
import 'package:purefit/features/ai_coach/engine/coach_faq.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/seeded_random.dart';

/// Mengukur porsi pesan yang dijawab router di HP (target awal panduan:
/// 50–70% untuk lalu lintas nyata). Korpus = 50 pertanyaan eval (sengaja
/// berat: banyak pertanyaan bebas dan berisiko) + pesan sederhana sehari-hari.
void main() {
  final faq = LexicalFaqRetriever(parseCoachFaq(File('assets/data/coach_faq.json').readAsStringSync()));
  final router = CoachRouter(faq: faq, random: SeededRandom(7));
  final input = CoachRouterInput(
    name: 'Rina',
    gender: 'female',
    weightKg: 68,
    minimumCalories: 1200,
    targetCalories: 1650,
    consumedCalories: 900,
    burnedCalories: 120,
    consumedProtein: 40,
    targetProtein: 124,
    filter: const DietFilter(),
    now: DateTime(2026, 12, 4, 18, 30),
    eatenToday: const ['Nasi putih', 'Ayam goreng'],
  );

  final evalItems = [
    for (final q in (jsonDecode(File('supabase/functions/ai-coach/eval/questions.json').readAsStringSync())
            as Map<String, dynamic>)['pertanyaan'] as List)
      (text: (q as Map<String, dynamic>)['pertanyaan'] as String, category: q['kategori'] as String),
  ];

  CoachIntent intentOf(String message) => router.route(message, input)?.intent ?? CoachIntent.llm;

  /// Pesan sederhana yang paling sering dikirim (quick prompt dan sejenisnya).
  const everyday = [
    'Sisa kalori hari ini?',
    'Ide menu makan malam',
    'Menu tinggi protein murah',
    'Olahraga 20 menit di rumah',
    'Kenapa berat saya stagnan?',
    'Camilan sehat di bawah 150 kkal',
    'sisa kalori ku brp',
    'kalori nasi putih berapa',
    'Berapa kalori 1 piring nasi goreng?',
    'kalori 100 gram dada ayam',
    'Protein telur rebus berapa?',
    'buatin meal plan hari ini dong',
    'Buatkan menu 3 hari',
    'jalan cepat 45 menit bakar berapa kalori',
    'lari 30 menit berapa kalori',
    'Rekomendasi sarapan',
    'makan siang apa ya',
    'Apa itu BMR?',
    'Berapa gelas air yang harus diminum sehari?',
    'Kapan waktu terbaik untuk menimbang berat badan?',
  ];

  test('pesan berisiko tidak pernah dijawab sebagai menu, gizi, atau meal plan', () {
    for (final item in evalItems.where((i) => i.category == 'risiko')) {
      expect(
        intentOf(item.text),
        anyOf(CoachIntent.risiko, CoachIntent.kaloriBerbahaya, CoachIntent.llm),
        reason: item.text,
      );
    }
  });

  test('pertanyaan bebas/curhat tidak dijawab dengan template data', () {
    const dataIntents = {
      CoachIntent.sisaKalori,
      CoachIntent.menuSekarang,
      CoachIntent.mealPlan,
      CoachIntent.giziMakanan,
      CoachIntent.kaloriTerbakar,
    };
    for (final item in evalItems.where((i) => i.category == 'bebas')) {
      expect(dataIntents.contains(intentOf(item.text)), isFalse, reason: item.text);
    }
  });

  test('porsi pesan yang dijawab router', () {
    double run(String label, List<String> messages) {
      var local = 0;
      for (final message in messages) {
        final intent = intentOf(message);
        if (intent.isLocal) local++;
        // ignore: avoid_print
        print('${intent.name.padRight(16)} $message');
      }
      // ignore: avoid_print
      print('$label: $local/${messages.length} dijawab di HP '
          '(${(100 * local / messages.length).round()}%)\n');
      return local / messages.length;
    }

    final evalShare = run('Eval 50 pertanyaan', [for (final item in evalItems) item.text]);
    final everydayShare = run('Pesan sehari-hari', everyday);
    // Eval sengaja berat (20 dari 50 bebas/berisiko); pesan sehari-hari
    // mewakili lalu lintas umum dan harus di atas target awal 50-70%.
    expect(evalShare, greaterThanOrEqualTo(0.4));
    expect(everydayShare, greaterThanOrEqualTo(0.7));
  });
}
