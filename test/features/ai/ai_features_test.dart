import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/data/sse_parser.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/domain/offline_coach.dart';
import 'package:purefit/features/ai_coach/presentation/chat_provider.dart';
import 'package:purefit/features/ai_coach/presentation/widgets/formatted_message.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

import '../../helpers/fakes.dart';

Stream<List<int>> _bytes(List<String> chunks) =>
    Stream.fromIterable(chunks.map(utf8.encode));

void main() {
  group('SSE parser', () {
    test('menggabungkan event yang terpotong di tengah', () async {
      final events = await parseSseEvents(_bytes([
        'data: {"type":"delta","te',
        'xt":"Halo"}\n\n',
        ': keep-alive\n\n',
        'data: {"type":"delta","text":" kamu"}\n\ndata: {"type":"done"}\n\n',
      ])).toList();
      expect(events.map((e) => e['type']), ['delta', 'delta', 'done']);
      expect(events.first['text'], 'Halo');
    });

    test('mengabaikan JSON rusak dan membaca event terakhir tanpa baris kosong', () async {
      final events = await parseSseEvents(_bytes([
        'data: {rusak}\n\n',
        'data: {"type":"done"}',
      ])).toList();
      expect(events, [
        {'type': 'done'}
      ]);
    });
  });

  test('parseBoldSegments memisahkan teks tebal', () {
    final segments = parseBoldSegments('Sisa **850 kkal** hari ini, **semangat**!');
    expect(segments.map((s) => s.text).join(), 'Sisa 850 kkal hari ini, semangat!');
    expect(segments.where((s) => s.bold).map((s) => s.text), ['850 kkal', 'semangat']);
  });

  group('OfflineCoach guardrails', () {
    final tracking = TrackingState(date: DateTime(2026, 11, 19), targetCalories: 1600);

    test('menolak target kalori di bawah batas aman', () {
      final reply = OfflineCoach.reply(
        'Boleh saya makan 800 kalori sehari?',
        profile: testProfile,
        tracking: tracking,
        currentWeight: 62,
      );
      expect(reply, contains('1200 kkal'));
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

    String menuReply(int kcal) => OfflineCoach.reply(
          'Ide menu makan malam',
          profile: testProfile,
          tracking: TrackingState(date: DateTime(2026, 11, 19), targetCalories: kcal),
          currentWeight: 62,
        );

    for (final x in [1000, 300, 125, 60]) {
      test('saran menu tidak melebihi sisa $x kkal', () {
        final reply = menuReply(x);
        final nums = RegExp(r'±(\d+) kkal').allMatches(reply).map((m) => int.parse(m.group(1)!));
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
      final container = ProviderContainer(overrides: [
        aiCoachRepositoryProvider.overrideWithValue(repository),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    test('menggabungkan potongan streaming menjadi satu jawaban', () async {
      final repository = FakeAiCoachRepository(chunks: ['Coba ', 'gado-gado ', 'ya!']);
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

    test('beralih ke jawaban offline jika server tidak terjangkau', () async {
      final container = containerWith(FakeAiCoachRepository(
        error: const AiCoachException('offline', canUseOffline: true),
      ));
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Sisa kalori hari ini?');

      final last = container.read(chatProvider).messages.last;
      expect(last.isOffline, isTrue);
      expect(last.content, contains('Target harianmu'));
    });

    test('menampilkan pesan error dari server (misal rate limit)', () async {
      final container = containerWith(FakeAiCoachRepository(
        error: const AiCoachException('Batas 30 permintaan per jam tercapai.', statusCode: 429),
      ));
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Halo');

      final last = container.read(chatProvider).messages.last;
      expect(last.isError, isTrue);
      expect(last.content, contains('Batas 30'));
    });
  });
}
