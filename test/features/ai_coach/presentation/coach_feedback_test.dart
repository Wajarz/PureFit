import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/ai_coach/data/router_stats_store.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/presentation/ai_coach_screen.dart';
import 'package:purefit/features/ai_coach/presentation/chat_provider.dart';

import '../../../helpers/fakes.dart';

ProviderContainer _container(FakeAiCoachRepository repository) {
  final container = ProviderContainer(overrides: [
    aiCoachRepositoryProvider.overrideWithValue(repository),
    routerStatsStoreProvider.overrideWithValue(MemoryRouterStatsStore()),
  ]);
  addTearDown(container.dispose);
  return container;
}

/// Tunggu riwayat dari repository selesai dimuat.
Future<void> _loaded(ProviderContainer container) async {
  for (var i = 0; i < 20 && !container.read(chatProvider).historyLoaded; i++) {
    await Future<void>.delayed(Duration.zero);
  }
}

final _answer = ChatMessage(
  id: 'srv-2',
  role: 'assistant',
  content: 'Coba **gado-gado** tanpa kerupuk untuk makan siang.',
  createdAt: DateTime(2026, 12, 5, 12),
  serverId: 'srv-2',
);

final _history = [
  ChatMessage(id: 'srv-1', role: 'user', content: 'Makan siang apa?', createdAt: DateTime(2026, 12, 5, 12), serverId: 'srv-1'),
  _answer,
];

void main() {
  group('Guardrail server di aplikasi', () {
    test('event replace mengganti seluruh jawaban yang sudah mengalir', () async {
      final repository = FakeAiCoachRepository(
        chunks: ['Coba makan ', '800 kkal per hari.'],
        replaceWith: 'Jawaban aman dari server.',
        messageId: 'srv-9',
      );
      final container = _container(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Kenapa berat badanku susah turun ya?');

      final last = container.read(chatProvider).messages.last;
      expect(last.content, 'Jawaban aman dari server.');
      expect(last.status, ChatStatus.done);
      expect(last.serverId, 'srv-9');
      expect(last.canRate, isTrue);
    });

    test('jawaban router mendapat id setelah tersimpan, jadi bisa dinilai', () async {
      final repository = FakeAiCoachRepository();
      final container = _container(repository);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Sisa kalori hari ini?');
      await Future<void>.delayed(Duration.zero);

      final last = container.read(chatProvider).messages.last;
      expect(last.isRouted, isTrue);
      expect(last.serverId, 'local-1');
      expect(last.canRate, isTrue);
    });

    test('jawaban offline (Mode Demo) tidak bisa dinilai', () async {
      final container = ProviderContainer(overrides: [
        aiCoachRepositoryProvider.overrideWithValue(null),
        routerStatsStoreProvider.overrideWithValue(MemoryRouterStatsStore()),
      ]);
      addTearDown(container.dispose);
      await Future<void>.delayed(Duration.zero);

      await container.read(chatProvider.notifier).send('Halo, apa kabar?');

      expect(container.read(chatProvider).messages.last.canRate, isFalse);
    });
  });

  group('Jempol naik/turun', () {
    test('jempol naik tersimpan; ditekan lagi = dibatalkan', () async {
      final repository = FakeAiCoachRepository(history: _history);
      final container = _container(repository);
      await _loaded(container);
      final notifier = container.read(chatProvider.notifier);

      expect(await notifier.rate(_answer, 1), isTrue);
      expect(repository.feedback.single.rating, 1);
      expect(container.read(chatProvider).messages.last.rating, 1);

      final rated = container.read(chatProvider).messages.last;
      expect(await notifier.rate(rated, 1), isTrue);
      expect(repository.removedFeedback, ['srv-2']);
      expect(container.read(chatProvider).messages.last.rating, isNull);
    });

    test('jempol turun membawa alasan dan komentar yang dirapikan', () async {
      final repository = FakeAiCoachRepository(history: _history);
      final container = _container(repository);
      await _loaded(container);

      await container.read(chatProvider.notifier).rate(
        _answer,
        -1,
        reasons: [FeedbackReason.angkaSalah],
        comment: '  kalorinya   kekecilan\n',
      );

      final row = repository.feedback.single.toRow('user-1');
      expect(row['rating'], -1);
      expect(row['message_id'], 'srv-2');
      expect(row['reasons'], ['angka_salah']);
      expect(row['comment'], 'kalorinya kekecilan');
    });

    test('gagal tersimpan: pilihan dikembalikan', () async {
      final repository = FakeAiCoachRepository(history: _history, feedbackError: true);
      final container = _container(repository);
      await _loaded(container);

      expect(await container.read(chatProvider.notifier).rate(_answer, 1), isFalse);
      expect(container.read(chatProvider).messages.last.rating, isNull);
    });

    test('komentar: karakter kontrol dibuang dan dibatasi 300 huruf', () {
      expect(CoachFeedback.cleanComment('   '), isNull);
      expect(CoachFeedback.cleanComment('a\u0000b'), 'a b');
      expect(CoachFeedback.cleanComment('x' * 500)!.length, CoachFeedback.maxCommentLength);
      // Jempol naik tidak menyimpan alasan atau komentar.
      final up = const CoachFeedback(
        messageId: 'm',
        rating: 1,
        reasons: [FeedbackReason.lainnya],
        comment: 'tidak dipakai',
      ).toRow('u');
      expect(up['reasons'], isEmpty);
      expect(up['comment'], isNull);
    });

    testWidgets('jempol turun membuka pilihan alasan lalu tersimpan', (tester) async {
      final repository = FakeAiCoachRepository(history: _history);
      final container = _container(repository);
      await tester.pumpWidget(UncontrolledProviderScope(
        container: container,
        child: MaterialApp(theme: AppTheme.light(), home: const AiCoachScreen()),
      ));
      await tester.pumpAndSettle();

      expect(find.byTooltip('Jawaban membantu'), findsOneWidget);
      await tester.tap(find.byTooltip('Jawaban kurang tepat'));
      await tester.pumpAndSettle();
      expect(find.text('Apa yang kurang dari jawaban ini?'), findsOneWidget);

      await tester.tap(find.text('Tidak sesuai profilku'));
      await tester.enterText(find.byType(TextField).last, 'aku vegetarian');
      await tester.tap(find.text('Kirim masukan'));
      await tester.pumpAndSettle();

      final saved = repository.feedback.single;
      expect(saved.rating, -1);
      expect(saved.reasons, [FeedbackReason.tidakSesuaiProfil]);
      expect(saved.comment, 'aku vegetarian');
      expect(find.text('Terima kasih atas masukannya!'), findsOneWidget);
    });
  });
}
