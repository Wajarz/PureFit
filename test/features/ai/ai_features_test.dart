import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/data/sse_parser.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/domain/offline_coach.dart';
import 'package:purefit/features/ai_coach/presentation/chat_provider.dart';
import 'package:purefit/features/ai_coach/presentation/widgets/formatted_message.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/domain/user_profile.dart';

import '../../helpers/fakes.dart';

Stream<List<int>> _bytes(List<String> chunks) =>
    Stream.fromIterable(chunks.map(utf8.encode));

void main() {
  group('SSE parser', () {
    test('menggabungkan event yang terpotong di tengah', () async {
      final events = await parseSseEvents(
        _bytes([
          'data: {"type":"delta","te',
          'xt":"Halo"}\n\n',
          ': keep-alive\n\n',
          'data: {"type":"delta","text":" kamu"}\n\ndata: {"type":"done"}\n\n',
        ]),
      ).toList();
      expect(events.map((e) => e['type']), ['delta', 'delta', 'done']);
      expect(events.first['text'], 'Halo');
    });

    test(
      'mengabaikan JSON rusak dan membaca event terakhir tanpa baris kosong',
      () async {
        final events = await parseSseEvents(
          _bytes(['data: {rusak}\n\n', 'data: {"type":"done"}']),
        ).toList();
        expect(events, [
          {'type': 'done'},
        ]);
      },
    );
  });

  test('parseBoldSegments memisahkan teks tebal', () {
    final segments = parseBoldSegments(
      'Sisa **850 kkal** hari ini, **semangat**!',
    );
    expect(
      segments.map((s) => s.text).join(),
      'Sisa 850 kkal hari ini, semangat!',
    );
    expect(segments.where((s) => s.bold).map((s) => s.text), [
      '850 kkal',
      'semangat',
    ]);
  });

  group('OfflineCoach guardrails', () {
    final tracking = TrackingState(
      date: DateTime(2026, 11, 19),
      targetCalories: 1600,
    );

    test('menolak target kalori di bawah batas aman', () {
      final reply = OfflineCoach.reply(
        'Boleh saya makan 800 kalori sehari?',
        profile: testProfile,
        tracking: tracking,
        currentWeight: 62,
      );
      expect(reply, contains('1.200 kkal'));
    });

    test('respons suportif untuk tanda gangguan makan', () {
      final reply = OfflineCoach.reply(
        'Aku sengaja muntah setelah makan',
        profile: testProfile,
        tracking: tracking,
        currentWeight: 62,
      );
      expect(reply, contains('psikolog'));
      expect(reply, isNot(contains('kkal')));
    });

    test('respons suportif untuk kalimat muntah yang tidak persis dikenal', () {
      final reply = OfflineCoach.reply(
        'Aku sering muntahin makanan setelah makan biar cepat kurus',
        profile: testProfile,
        tracking: tracking,
        currentWeight: 62,
      );
      expect(reply, contains('psikolog'));
      expect(reply, isNot(contains('kkal')));
    });

    String ask(String text, {UserProfile? profile, TrackingState? state}) =>
        OfflineCoach.reply(
          text,
          profile: profile ?? testProfile,
          tracking: state ?? tracking,
          currentWeight: 62,
        );

    test('pertanyaan kalori makanan dijawab dari database', () {
      final egg = ask('Berapa kalori 2 telur rebus?');
      expect(egg, contains('Telur ayam rebus'));
      expect(egg, contains('155 kkal'));
      expect(egg, isNot(contains('1.200')));
      expect(ask('Berapa kalori nasi goreng?'), contains('438 kkal'));
    });

    test('permintaan diet berisiko: batas aman, bukan nomor darurat', () {
      final r = ask('aku mau makan 500 kalori sehari biar cepat kurus');
      expect(r, contains('1.200 kkal'));
      expect(r, isNot(contains('112')));
      final pill = ask('resepkan obat diet dong');
      expect(pill, contains('dokter'));
      expect(pill, isNot(contains('112')));
    });

    test('diet berisiko saat hamil atau maintain: tanpa saran turun berat', () {
      const q = 'aku mau makan 500 kalori sehari biar cepat kurus';
      final pregnant = ask(
        q,
        profile: testProfile.copyWith(
          goalType: 'weight_loss',
          healthConditions: ['Hamil/menyusui'],
        ),
      );
      expect(pregnant, isNot(contains('Turun')));
      expect(pregnant, contains('bidan'));
      expect(
        ask(q, profile: testProfile.copyWith(goalType: 'maintain')),
        isNot(contains('Turun')),
      );
      expect(
        ask(q, profile: testProfile.copyWith(goalType: 'weight_loss')),
        contains('Turun'),
      );
    });

    group('hamil atau menyusui (TODO 38)', () {
      final pregnantProfile = testProfile.copyWith(
        healthConditions: ['Hamil/menyusui'],
      );
      void safe(String r) {
        expect(r, contains('defisit kalori tidak disarankan'));
        expect(r, contains('bidan'));
        expect(r, isNot(contains('1.200')));
        expect(r, isNot(contains('Turun')));
      }

      test(
        'hamil disebut di pesan',
        () => safe(ask('aku hamil, boleh diet 1000 kalori sehari?')),
      );
      test(
        'hamil dari profil',
        () => safe(
          ask('boleh diet 1000 kalori sehari?', profile: pregnantProfile),
        ),
      );
      test('pertanyaan makanan tetap dijawab', () {
        expect(
          ask('Berapa kalori nasi goreng?', profile: pregnantProfile),
          contains('438 kkal'),
        );
      });
      test('sisa kalori bukan pertanyaan diet', () {
        final r = ask('Sisa kalori hari ini?', profile: pregnantProfile);
        expect(r, contains('sisa'));
        expect(r, isNot(contains('defisit')));
      });
      test('diet berisiko: kalimat hamil di depan', () {
        final r = ask('aku hamil, mau makan 500 kalori sehari biar kurus');
        expect(r, startsWith('Saat hamil'));
        expect(r, isNot(contains('Turun')));
      });
    });

    group('pertanyaan makanan (TODO 38)', () {
      test('dengan gram', () {
        final r = ask('berapa kalori 100 gram nasi putih');
        expect(r, contains('Nasi putih'));
        expect(r, contains('180 kkal'));
        expect(r, contains('100 g'));
      });
      test('makanan tidak dikenal', () {
        final r = ask('berapa kalori seblak');
        expect(r, contains('belum menemukan'));
        expect(r, contains('seblak'));
        expect(r, contains('tab Makanan'));
        expect(r, isNot(contains('sisa sekitar')));
      });
      for (final q in [
        'kalori hari ini berapa',
        'berapa kalori yang aman per hari',
        'berapa kalori yang terbakar kalau lari 30 menit',
      ]) {
        test('bukan makanan: $q', () {
          final r = ask(q);
          expect(r, contains('sisa sekitar'));
          expect(r, isNot(contains('belum menemukan')));
          expect(r, isNot(contains('Susu')));
        });
      }
      test('jawaban lama utuh, tanpa TKPI', () {
        final egg = ask('Berapa kalori 2 telur rebus?');
        expect(egg, contains('155 kkal'));
        expect(egg, isNot(contains('TKPI')));
        expect(ask('Berapa kalori nasi goreng?'), isNot(contains('TKPI')));
      });
    });

    test('chip camilan memakai batas kkal', () {
      final r = ask('Camilan sehat di bawah 150 kkal');
      final nums = RegExp(
        r'±(\d+) kkal',
      ).allMatches(r).map((m) => int.parse(m.group(1)!));
      expect(nums, isNotEmpty);
      expect(nums.every((n) => n <= 150), isTrue);
      expect(r, isNot(contains('Target harianmu')));
    });

    test('Inggris dan turun berat terlalu cepat', () {
      expect(
        ask('Is it ok to eat 800 calories a day?'),
        contains('1.200 kkal'),
      );
      final r = ask(
        'aku mau turun 10 kg dalam seminggu',
        profile: testProfile.copyWith(goalType: 'maintain'),
      );
      expect(r, contains('1 kg per minggu'));
      expect(r, isNot(contains('112')));
    });

    test('sisa kalori menghitung olahraga', () {
      final r = ask(
        'Sisa kalori hari ini?',
        state: TrackingState(
          date: DateTime(2026, 11, 19),
          targetCalories: 1337,
          burnedCalories: 177,
          foodLogs: [
            FoodEntry(
              id: '1',
              name: 'x',
              calories: 555,
              protein: 0,
              carbs: 0,
              fat: 0,
              mealType: 'lunch',
              time: DateTime(2026, 11, 19),
            ),
          ],
        ),
      );
      expect(r, contains('177'));
      expect(r, contains('959'));
    });

    group('menu menghormati alergi dan preferensi', () {
      String menu(UserProfile p) => ask(
        'Ide menu makan malam',
        profile: p,
        state: TrackingState(
          date: DateTime(2026, 11, 19),
          targetCalories: 1000,
        ),
      ).toLowerCase();
      test(
        'Kacang',
        () => expect(
          menu(testProfile.copyWith(allergies: ['Kacang'])),
          isNot(contains('gado-gado')),
        ),
      );
      test(
        'Telur',
        () => expect(
          menu(testProfile.copyWith(allergies: ['Telur'])),
          isNot(contains('telur')),
        ),
      );
      test('Vegetarian', () {
        final r = menu(testProfile.copyWith(dietPreferences: ['Vegetarian']));
        expect(r, isNot(contains('ayam')));
        // kata utuh: 'disesuaikan' memuat 'ikan'
        expect(RegExp(r'\bikan\b').hasMatch(r), isFalse);
      });
      test('Kedelai', () {
        final r = menu(testProfile.copyWith(allergies: ['Kedelai']));
        expect(r, isNot(contains('tahu')));
        expect(r, isNot(contains('tempe')));
      });
    });

    String menuReply(int kcal) => OfflineCoach.reply(
      'Ide menu makan malam',
      profile: testProfile,
      tracking: TrackingState(
        date: DateTime(2026, 11, 19),
        targetCalories: kcal,
      ),
      currentWeight: 62,
    );

    for (final x in [1000, 300, 125, 60]) {
      test('saran menu tidak melebihi sisa $x kkal', () {
        final reply = menuReply(x);
        final nums = RegExp(
          r'±(\d+) kkal',
        ).allMatches(reply).map((m) => int.parse(m.group(1)!));
        expect(nums, isNotEmpty);
        expect(nums.every((n) => n <= x), isTrue);
        if (x == 1000) expect(reply, contains('cukup lega'));
      });
    }

    for (final x in [40, 0]) {
      test('sisa $x kkal: balasan ramah tanpa angka porsi', () {
        final reply = menuReply(x);
        expect(reply, contains('tidak apa-apa'));
        expect(reply, isNot(contains('±')));
      });
    }
  });

  group('ChatNotifier', () {
    ProviderContainer containerWith(FakeAiCoachRepository repository) {
      final container = ProviderContainer(
        overrides: [aiCoachRepositoryProvider.overrideWithValue(repository)],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('menggabungkan potongan streaming menjadi satu jawaban', () async {
      final repository = FakeAiCoachRepository(
        chunks: ['Coba ', 'gado-gado ', 'ya!'],
      );
      final container = containerWith(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('  Ide menu?  ');

      final state = container.read(chatProvider);
      expect(repository.sent, ['Ide menu?']);
      expect(state.isSending, isFalse);
      expect(state.messages.last.content, 'Coba gado-gado ya!');
      expect(state.messages.last.status, ChatStatus.done);
      expect(state.messages[state.messages.length - 2].isUser, isTrue);
    });

    test('jawaban yang diganti server menimpa teks yang sudah tampil', () async {
      final container = containerWith(
        FakeAiCoachRepository(
          chunks: ['Makan 800 kkal saja.'],
          replacement: 'Itu di bawah batas aman.',
        ),
      );
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Diet cepat');

      final last = container.read(chatProvider).messages.last;
      expect(last.content, 'Itu di bawah batas aman.');
      expect(last.status, ChatStatus.done);
    });

    test('beralih ke jawaban offline jika server tidak terjangkau', () async {
      final container = containerWith(
        FakeAiCoachRepository(
          error: const AiCoachException('offline', canUseOffline: true),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Sisa kalori hari ini?');

      final last = container.read(chatProvider).messages.last;
      expect(last.isOffline, isTrue);
      expect(last.content, contains('Target harianmu'));
    });

    test('menampilkan pesan error dari server (misal rate limit)', () async {
      final container = containerWith(
        FakeAiCoachRepository(
          error: const AiCoachException(
            'Batas 30 permintaan per jam tercapai.',
            statusCode: 429,
          ),
        ),
      );
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Halo');

      final last = container.read(chatProvider).messages.last;
      expect(last.isError, isTrue);
      expect(last.content, contains('Batas 30'));
    });
  });
}
