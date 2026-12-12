import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/ai_coach/data/router_stats_store.dart';
import 'package:purefit/features/ai_coach/data/sse_parser.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/domain/coach_card.dart';
import 'package:purefit/features/ai_coach/domain/offline_coach.dart';
import 'package:purefit/features/ai_coach/presentation/chat_provider.dart';
import 'package:purefit/features/ai_coach/presentation/widgets/formatted_message.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

import '../../helpers/fakes.dart';

Stream<List<int>> _bytes(List<String> chunks) =>
    Stream.fromIterable(chunks.map(utf8.encode));

void main() {
  group('CoachQuota', () {
    test('membaca kuota dari event done', () {
      final quota = CoachQuota.fromJson({'plan': 'premium', 'used': 12, 'limit': 60})!;
      expect(quota.isPremium, isTrue);
      expect(quota.remaining, 48);
      expect(CoachQuota.fromJson({'plan': 'free', 'used': 11, 'limit': 10})!.remaining, 0);
    });

    test('data tidak lengkap diabaikan', () {
      expect(CoachQuota.fromJson(null), isNull);
      expect(CoachQuota.fromJson({'used': '3', 'limit': 10}), isNull);
      expect(CoachQuota.fromJson({'used': 3, 'limit': 0}), isNull);
    });
  });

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
      ).text;
      expect(reply, contains('1200 kkal'));
    });

    test('respons suportif untuk tanda gangguan makan', () {
      final reply = OfflineCoach.reply(
        'Aku sengaja muntah setelah makan',
        profile: testProfile,
        tracking: tracking,
        currentWeight: 62,
      ).text;
      expect(reply, contains('psikolog'));
      expect(reply, isNot(contains('kkal')));
    });
  });

  group('ChatNotifier', () {
    ProviderContainer containerWith(FakeAiCoachRepository repository) {
      final container = ProviderContainer(overrides: [
        aiCoachRepositoryProvider.overrideWithValue(repository),
        routerStatsStoreProvider.overrideWithValue(MemoryRouterStatsStore()),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    test('jawaban yang diganti server menimpa teks yang sudah tampil', () async {
      final container = containerWith(
        FakeAiCoachRepository(chunks: ['Makan 800 kkal saja.'], replaceWith: 'Itu di bawah batas aman.'),
      );
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Halo, apa kabar?');

      expect(container.read(chatProvider).messages.last.content, 'Itu di bawah batas aman.');
    });

    test('menggabungkan potongan streaming menjadi satu jawaban', () async {
      final repository = FakeAiCoachRepository(chunks: ['Coba ', 'gado-gado ', 'ya!']);
      final container = containerWith(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('  Halo, apa kabar?  ');

      final state = container.read(chatProvider);
      expect(repository.sent, ['Halo, apa kabar?']);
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

      // Pertanyaan bebas (tidak dijawab router) lalu server gagal: bot offline.
      await container.read(chatProvider.notifier).send('Tolong cek progres berat aku');

      final last = container.read(chatProvider).messages.last;
      expect(last.isOffline, isTrue);
      expect(last.offlineReason, 'offline');
      expect(last.content, contains('Berat terakhirmu'));
    });

    test('jawaban AI asli tidak ditandai offline', () async {
      final container = containerWith(FakeAiCoachRepository(chunks: ['Halo!']));
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Halo');

      final last = container.read(chatProvider).messages.last;
      expect(last.isOffline, isFalse);
      expect(last.offlineReason, isNull);
    });

    test('Mode Demo menandai jawaban offline beserta alasannya', () async {
      final container = ProviderContainer(overrides: [
        aiCoachRepositoryProvider.overrideWithValue(null),
        routerStatsStoreProvider.overrideWithValue(MemoryRouterStatsStore()),
      ]);
      addTearDown(container.dispose);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Tolong cek progres berat aku');

      final last = container.read(chatProvider).messages.last;
      expect(last.isOffline, isTrue);
      expect(last.offlineReason, contains('Mode Demo'));
    });

    test('router menjawab sisa kalori di HP tanpa request ke server', () async {
      final repository = FakeAiCoachRepository(chunks: ['tidak boleh dipakai']);
      final container = containerWith(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Sisa kalori hari ini?');

      final state = container.read(chatProvider);
      final last = state.messages.last;
      expect(repository.sent, isEmpty);
      expect(state.isSending, isFalse);
      expect(last.isRouted, isTrue);
      expect(last.isOffline, isFalse);
      expect(last.content, contains('Sisa kalorimu'));
      // Riwayat tetap disimpan supaya percakapan lanjutan ke LLM nyambung.
      expect(repository.savedExchanges.single.$1, 'Sisa kalori hari ini?');
      final stats = container.read(routerStatsProvider);
      expect((stats.local, stats.total), (1, 1));
    });

    test('meal plan dari router tampil sebagai kartu dan disimpan sebagai rencana aktif', () async {
      final repository = FakeAiCoachRepository();
      final container = containerWith(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Buatkan menu 3 hari');

      final last = container.read(chatProvider).messages.last;
      expect(last.card, isA<MealPlanCard>());
      expect(repository.sent, isEmpty);
      expect(repository.savedPlans.single.$1.days, hasLength(3));
      // Teks riwayat memuat isi kartu (menu per hari) untuk konteks LLM.
      expect(repository.savedExchanges.single.$2, contains('Hari 3'));
    });

    test('pertanyaan bebas tetap diteruskan ke server dan tercatat di statistik', () async {
      final repository = FakeAiCoachRepository(chunks: ['Halo!']);
      final container = containerWith(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Minggu ini banyak kondangan, gimana ya?');

      expect(repository.sent, hasLength(1));
      expect(container.read(chatProvider).messages.last.isRouted, isFalse);
      final stats = container.read(routerStatsProvider);
      expect((stats.local, stats.forwarded), (0, 1));
    });

    test('kuota harian dari server disimpan di state', () async {
      final container = containerWith(FakeAiCoachRepository(
        chunks: ['Halo!'],
        quota: const CoachQuota(plan: 'free', used: 3, limit: 10),
      ));
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Halo, apa kabar?');

      final quota = container.read(chatProvider).quota!;
      expect(quota.remaining, 7);
      expect(quota.isPremium, isFalse);
    });

    test('jawaban router tidak mengubah kuota', () async {
      final container = containerWith(FakeAiCoachRepository(
        quota: const CoachQuota(plan: 'free', used: 9, limit: 10),
      ));
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Sisa kalori hari ini?');

      expect(container.read(chatProvider).quota, isNull);
    });

    test('hapus riwayat memanggil server (riwayat + memori Coach)', () async {
      final repository = FakeAiCoachRepository();
      final container = containerWith(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).clearHistory();

      expect(repository.clearCalls, 1);
      expect(container.read(chatProvider).messages, hasLength(1));
    });

    test('Mode Demo: pertanyaan sederhana tetap dijawab router', () async {
      final container = ProviderContainer(overrides: [
        aiCoachRepositoryProvider.overrideWithValue(null),
        routerStatsStoreProvider.overrideWithValue(MemoryRouterStatsStore()),
      ]);
      addTearDown(container.dispose);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Berapa kalori 1 piring nasi goreng?');

      final last = container.read(chatProvider).messages.last;
      expect(last.isRouted, isTrue);
      expect(last.isOffline, isFalse);
      expect(last.card, isA<NutritionCard>());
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
