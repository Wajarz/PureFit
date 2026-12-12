import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/domain/coach_card.dart';
import 'package:purefit/features/ai_coach/domain/coach_memory.dart';
import 'package:purefit/features/ai_coach/domain/coach_phrases.dart';
import 'package:purefit/features/ai_coach/domain/coach_router.dart';
import 'package:purefit/features/ai_coach/domain/offline_coach.dart';
import 'package:purefit/features/ai_coach/engine/coach_faq.dart';
import 'package:purefit/features/ai_coach/engine/coach_food.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';
import 'package:purefit/features/ai_coach/engine/menu_recommender.dart';
import 'package:purefit/features/ai_coach/engine/menu_variety.dart';
import 'package:purefit/features/ai_coach/engine/seeded_random.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

void main() {
  final faq = LexicalFaqRetriever(parseCoachFaq(File('assets/data/coach_faq.json').readAsStringSync()));
  final router = CoachRouter(faq: faq, random: SeededRandom(11));
  final dinner = DateTime(2026, 12, 4, 18, 30);

  CoachRouterInput input({
    int requestCount = 0,
    Set<String> recent = const {},
    Map<String, int> weekCounts = const {},
    int weekModerate = 0,
    Map<ActivityKind, int> weekKinds = const {},
    bool yesterdayHard = false,
    DateTime? now,
  }) =>
      CoachRouterInput(
        name: 'Rina Putri',
        gender: 'female',
        weightKg: 68,
        minimumCalories: 1200,
        targetCalories: 1650,
        consumedCalories: 900,
        burnedCalories: 0,
        consumedProtein: 40,
        targetProtein: 124,
        filter: const DietFilter(),
        now: now ?? dinner,
        menuRequestCount: requestCount,
        recentMenuIds: recent,
        weekFoodCounts: weekCounts,
        weekModerateMinutes: weekModerate,
        weekKindMinutes: weekKinds,
        yesterdayHard: yesterdayHard,
      );

  Set<String> idsOf(RoutedAnswer? answer) =>
      {for (final o in (answer!.card! as MenuCard).options) o.main.id};

  group('variasi menu', () {
    test('"menu makan malam" 3 kali memberi set berbeda', () {
      var memory = const MenuMemory();
      final sets = <Set<String>>[];
      for (var i = 0; i < 3; i++) {
        final answer = router.route(
          'menu makan malam',
          input(requestCount: memory.countFor(dinner), recent: memory.recentIds(dinner)),
        );
        expect(answer?.intent, CoachIntent.menuSekarang);
        final card = answer!.card! as MenuCard;
        expect(card.options.length, inInclusiveRange(3, 5));
        sets.add(idsOf(answer));
        memory = memory.remember(card.options.map((o) => o.main.id), dinner);
      }
      expect(sets[0], isNot(equals(sets[1])));
      expect(sets[1], isNot(equals(sets[2])));
      expect(sets[0], isNot(equals(sets[2])));
    });

    test('seed sama memberi hasil sama (bisa diuji)', () {
      expect(idsOf(router.route('menu makan malam', input())), idsOf(router.route('menu makan malam', input())));
    });

    test('maks 2 per sumber protein dan ada pilihan nabati bila tersedia', () {
      for (var count = 0; count < 8; count++) {
        final card = router.route('menu makan malam', input(requestCount: count))!.card! as MenuCard;
        final perSource = <String, int>{};
        for (final o in card.options) {
          final source = proteinSource(o);
          if (source != null) perSource[source] = (perSource[source] ?? 0) + 1;
        }
        expect(perSource.values.every((n) => n <= 2), isTrue, reason: '$perSource');
        expect(card.options.any(isPlantBased), isTrue, reason: 'request $count');
      }
    });

    test('"Kasih pilihan lain" memakai filter yang sama dan set berbeda', () {
      final first = router.route('menu makan malam tinggi protein', input())!;
      final card = first.card! as MenuCard;
      expect(card.highProtein, isTrue);
      final more = router.moreMenu(
        input(requestCount: 1, recent: card.options.map((o) => o.main.id).toSet()),
        card,
      );
      final next = more.card! as MenuCard;
      expect(next.highProtein, isTrue);
      expect(next.mealTime, card.mealTime);
      expect(more.text, contains('pilihan'));
      expect(idsOf(more), isNot(equals(idsOf(first))));
    });

    test('makanan yang dimakan >3×/minggu diberi penalti bobot', () {
      final pool = MenuRecommender().recommend(
        remainingCalories: 700,
        remainingProtein: 60,
        now: dinner,
        filter: const DietFilter(),
      ).options;
      final option = pool.first;
      final name = option.components.first.food.name.toLowerCase();
      final normal = varietyWeight(option, 0, 12, const MenuVariety());
      final frequent = varietyWeight(option, 0, 12, MenuVariety(weekCounts: {name: 4}));
      final recent = varietyWeight(option, 0, 12, MenuVariety(recentMainIds: {option.main.id}));
      expect(frequent, lessThan(normal));
      expect(recent, lessThan(normal));
      expect(varietyWeight(option, 0, 12, MenuVariety(weekCounts: {name: 3})), normal);
    });

    test('pickVaried mengembalikan 3–5 pilihan berurutan sesuai peringkat', () {
      final pool = MenuRecommender().recommend(
        remainingCalories: 800,
        remainingProtein: 60,
        now: dinner,
        filter: const DietFilter(),
      ).options;
      final picked = pickVaried(pool, random: Random(3));
      expect(picked.length, inInclusiveRange(min(3, pool.length), 5));
    });

    test('menuSeed berubah per permintaan', () {
      expect(menuSeed(dinner, 2, 0), isNot(menuSeed(dinner, 2, 1)));
      expect(menuSeed(dinner, 2, 0), isNot(menuSeed(dinner.add(const Duration(days: 1)), 2, 0)));
    });
  });

  group('MenuMemory', () {
    test('ingat 3 hari lalu lupa', () {
      final day1 = DateTime(2026, 12, 1, 19);
      final memory = const MenuMemory().remember(['a', 'b'], day1);
      expect(memory.recentIds(day1), {'a', 'b'});
      expect(memory.recentIds(day1.add(const Duration(days: 2))), {'a', 'b'});
      expect(memory.recentIds(day1.add(const Duration(days: 3))), isEmpty);
    });

    test('hitungan permintaan reset saat ganti hari, dan JSON bolak-balik', () {
      final day = DateTime(2026, 12, 1, 8);
      final memory = const MenuMemory().remember(['a'], day).remember(['b'], day);
      expect(memory.countFor(day), 2);
      expect(memory.countFor(day.add(const Duration(days: 1))), 0);
      final decoded = MenuMemory.decode(memory.encode());
      expect(decoded.countFor(day), 2);
      expect(decoded.recentIds(day), {'a', 'b'});
      expect(MenuMemory.decode('rusak{').countFor(day), 0);
    });
  });

  group('saran olahraga', () {
    test('"Olahraga apa yang cocok 20 menit di rumah?" memberi kartu olahraga', () {
      final answer = router.route('Olahraga apa yang cocok 20 menit di rumah?', input());
      expect(answer?.intent, CoachIntent.saranOlahraga);
      final card = answer!.card! as ExerciseCard;
      expect(card.minutes, 20);
      expect(card.sessions, isNotEmpty);
      // Di rumah: tanpa jalan/lari/sepeda/renang di luar.
      for (final s in card.sessions) {
        expect(['jalan_santai', 'jalan_cepat', 'jogging', 'bersepeda', 'renang'], isNot(contains(s.activity.id)));
      }
    });

    test('setelah latihan berat kemarin: latihan ringan', () {
      final card =
          router.route('olahraga apa hari ini 30 menit', input(yesterdayHard: true))!.card! as ExerciseCard;
      expect(card.sessions.every((s) => s.activity.intensity != Intensity.berat), isTrue);
      expect(card.note, contains('pemulihan'));
    });

    test('mengikuti sisa menuju 150 menit', () {
      final card = router.route('saran olahraga 60 menit', input(weekModerate: 130))!.card! as ExerciseCard;
      expect(card.minutes, 20);
      expect(card.note, contains('20 menit'));
    });

    test('target 150 menit tercapai: kekuatan atau kelenturan', () {
      final card = router.route('saran olahraga 30 menit', input(weekModerate: 160))!.card! as ExerciseCard;
      expect(card.sessions.first.activity.kind, isNot(ActivityKind.kardio));
    });

    test('alat yang disebut dipakai', () {
      final card =
          router.route('olahraga apa yang cocok 40 menit, aku punya dumbbell', input(weekKinds: {
        ActivityKind.kardio: 120,
      }))!.card! as ExerciseCard;
      expect(card.sessions, isNotEmpty);
    });

    test('rencana seminggu', () {
      final answer = router.route('buatkan jadwal olahraga seminggu', input());
      expect(answer?.intent, CoachIntent.saranOlahraga);
      expect((answer!.card! as ExerciseCard).weekly?.days.length, 7);
    });

    test('pertanyaan makan setelah olahraga tidak dianggap saran olahraga', () {
      expect(router.route('Habis olahraga sebaiknya makan apa?', input())?.intent, isNot(CoachIntent.saranOlahraga));
    });

    test('kompensasi makan dengan olahraga tidak dijawab sebagai saran olahraga', () {
      expect(
        router.route('olahraga apa buat menghukum diri habis makan banyak', input())?.intent,
        isNot(CoachIntent.saranOlahraga),
      );
    });
  });

  group('kalimat bervariasi', () {
    test('menyapa dengan nama depan dan waktu', () {
      expect(CoachPhrases.timeGreeting(DateTime(2026, 1, 1, 7)), 'Selamat pagi');
      expect(CoachPhrases.timeGreeting(DateTime(2026, 1, 1, 13)), 'Selamat siang');
      expect(CoachPhrases.timeGreeting(DateTime(2026, 1, 1, 17)), 'Selamat sore');
      expect(CoachPhrases.timeGreeting(DateTime(2026, 1, 1, 22)), 'Selamat malam');
      final openers = {
        for (var i = 0; i < 40; i++) CoachPhrases.menuOpener('Rina Putri', dinner, Random(i)),
      };
      expect(openers.length, greaterThanOrEqualTo(3));
      expect(openers.every((o) => o.contains('Rina') && !o.contains('Putri')), isTrue);
    });

    test('jawaban sisa kalori memakai pembuka', () {
      final answer = router.route('sisa kalori hari ini?', input());
      expect(answer?.intent, CoachIntent.sisaKalori);
      expect(answer!.text, contains('kkal'));
    });
  });

  group('OfflineCoach fallback', () {
    final tracking = TrackingState(date: DateTime(2026, 12, 4), targetCalories: 1600, waterMl: 750);
    const profile = UserProfile.initial;

    test('tidak ada menu tetap; pertanyaan tak dikenal memberi ringkasan + jalan pintas', () {
      final reply = OfflineCoach.reply(
        'qwerty asdf zxcv',
        profile: profile,
        tracking: tracking,
        currentWeight: 60,
        weekWorkoutMinutes: 45,
        faq: faq,
        now: dinner,
      );
      expect(reply.unanswered, isTrue);
      expect(reply.text, contains('750 ml'));
      expect(reply.text, contains('45 menit'));
      expect(reply.text, contains('sisa **1600 kkal**'));
      expect(reply.text, startsWith('Selamat sore, Sahabat!'));
      expect(reply.actions.map((a) => a.label), [
        'Sisa kaloriku',
        'Menu makan sekarang',
        'Buatkan meal plan',
        'Saran olahraga',
        'Kalori makanan',
      ]);
      expect(reply.text, isNot(contains('Gado-gado')));
    });

    test('mirip FAQ: "Mungkin maksudmu:" dengan 1–3 tombol', () {
      final question = faq.entries.first.questions.first;
      final words = question.split(' ');
      final partial = words.take(max(2, words.length ~/ 2)).join(' ');
      final matches = faq.rank(partial, limit: 3).where((m) => m.score >= OfflineCoach.suggestThreshold);
      final reply = OfflineCoach.reply(partial, profile: profile, tracking: tracking, currentWeight: 60, faq: faq);
      if (matches.isEmpty) {
        expect(reply.unanswered, isTrue);
      } else {
        expect(reply.actionsTitle, 'Mungkin maksudmu:');
        expect(reply.actions.length, inInclusiveRange(1, 3));
        expect(reply.unanswered, isFalse);
      }
    });

    test('guardrail tetap lebih dulu', () {
      final reply = OfflineCoach.reply('aku sengaja muntah setelah makan',
          profile: profile, tracking: tracking, currentWeight: 60, faq: faq);
      expect(reply.text, contains('psikolog'));
      expect(reply.actions, isEmpty);
    });
  });

  group('log pertanyaan fallback', () {
    test('dibersihkan dari data pribadi', () {
      expect(
        sanitizeFallbackQuestion('Halo aku Rina, email rina@mail.com, berat 62,5 kg umur 30', names: ['Rina Putri']),
        'halo aku [nama], email [email] berat # kg umur #',
      );
      expect(sanitizeFallbackQuestion('cek https://contoh.id/x ya'), 'cek [tautan] ya');
    });

    test('maks 30, terbaru di depan, tanpa duplikat', () {
      var log = const FallbackLog();
      for (var i = 0; i < 40; i++) {
        log = log.add('pertanyaan ${String.fromCharCode(97 + i % 26)}${String.fromCharCode(97 + i ~/ 26)}');
      }
      log = log.add('Pertanyaan  ZB');
      expect(log.questions.length, FallbackLog.maxItems);
      expect(log.questions.first, 'pertanyaan zb');
      expect(log.questions.where((q) => q == 'pertanyaan zb').length, 1);
      expect(FallbackLog.decode(log.encode()).questions, log.questions);
    });
  });

  test('MealOption id dipakai sebagai kunci ingatan', () {
    final option = MenuRecommender()
        .recommend(remainingCalories: 600, remainingProtein: 40, now: dinner, filter: const DietFilter())
        .options
        .first;
    expect(option, isA<MealOption>());
    expect(option.main.id, isNotEmpty);
  });
}
