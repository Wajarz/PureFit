import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/ai_coach/domain/chat_message.dart';
import 'package:purefit/features/ai_coach/presentation/chat_provider.dart';
import 'package:purefit/features/ai_coach/presentation/widgets/coach_cards.dart';
import 'package:purefit/features/ai_coach/presentation/widgets/formatted_message.dart';

class AiCoachScreen extends ConsumerStatefulWidget {
  const AiCoachScreen({super.key});

  @override
  ConsumerState<AiCoachScreen> createState() => _AiCoachScreenState();
}

class _AiCoachScreenState extends ConsumerState<AiCoachScreen> {
  static const _quickPrompts = [
    'Sisa kalori hari ini?',
    'Ide menu makan malam',
    'Menu tinggi protein murah',
    'Olahraga 20 menit di rumah',
    'Kenapa berat saya stagnan?',
    'Camilan sehat di bawah 150 kkal',
  ];

  final _textController = TextEditingController();
  final _scrollController = ScrollController();

  @override
  void dispose() {
    _textController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _send([String? preset]) {
    final text = (preset ?? _textController.text).trim();
    if (text.isEmpty || ref.read(chatProvider).isSending) return;
    _textController.clear();
    setState(() {});
    ref.read(chatProvider.notifier).send(text);
    _scrollToBottom();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOut,
      );
    });
  }

  Future<void> _confirmClear() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus riwayat chat?'),
        content: const Text(
          'Semua percakapan dengan Coach PureFit, termasuk ringkasan memori Coach, akan dihapus permanen dari akunmu.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(chatProvider.notifier).clearHistory();
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chat = ref.watch(chatProvider);
    ref.listen<ChatState>(chatProvider, (previous, next) {
      // Selesai kirim: chip prompt muncul lagi dan mengecilkan daftar.
      if (previous?.messages.length != next.messages.length ||
          (previous?.isSending == true && !next.isSending) ||
          (next.messages.isNotEmpty && next.messages.last.isStreaming)) {
        _scrollToBottom();
      }
    });

    final demo = ref.watch(demoModeProvider);
    final offline = demo || chat.messages.any((m) => m.isOffline);

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 16,
        title: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(shape: BoxShape.circle, color: scheme.primaryContainer),
              child: Icon(Icons.auto_awesome_rounded, color: scheme.onPrimaryContainer, size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Coach PureFit'),
                  Row(
                    children: [
                      Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: offline ? context.palette.burn : scheme.primary,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Flexible(child: Text(
                        chat.isSending
                            ? 'Sedang mengetik…'
                            : offline
                                ? (demo ? 'Mode demo · jawaban offline' : 'Mode offline')
                                : 'Siap membantu',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
                      )),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Menu',
            onSelected: (value) {
              if (value == 'clear') _confirmClear();
              if (value == 'about') _showAbout();
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'about', child: Text('Tentang AI Coach')),
              PopupMenuItem(value: 'clear', child: Text('Hapus riwayat chat')),
            ],
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: !chat.historyLoaded
                ? const Center(child: CircularProgressIndicator())
                : ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
                    itemCount: chat.messages.length + 1,
                    itemBuilder: (context, index) {
                      if (index == 0) return const _DisclaimerCard();
                      final message = chat.messages[index - 1];
                      return _ChatBubble(message: message, onAction: _send);
                    },
                  ),
          ),
          if (!chat.isSending)
            SizedBox(
              height: 46,
              child: ListView.separated(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                scrollDirection: Axis.horizontal,
                itemCount: _quickPrompts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) => ActionChip(
                  label: Text(_quickPrompts[index]),
                  onPressed: () => _send(_quickPrompts[index]),
                ),
              ),
            ),
          if (chat.quota != null) _QuotaLine(quota: chat.quota!),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      minLines: 1,
                      maxLines: 4,
                      maxLength: ChatNotifier.maxMessageLength,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      onSubmitted: (_) => _send(),
                      decoration: InputDecoration(
                        hintText: 'Tanya menu, kalori, olahraga…',
                        counterText: '',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  AnimatedScale(
                    duration: const Duration(milliseconds: 150),
                    scale: _textController.text.trim().isEmpty ? 0.9 : 1,
                    child: IconButton.filled(
                      onPressed: chat.isSending || _textController.text.trim().isEmpty
                          ? null
                          : _send,
                      tooltip: 'Kirim',
                      iconSize: 22,
                      style: IconButton.styleFrom(minimumSize: const Size(50, 50)),
                      icon: const Icon(Icons.arrow_upward_rounded),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAbout() {
    showModalBottomSheet<void>(
      context: context,
      builder: (context) {
        final theme = Theme.of(context);
        return Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Tentang Coach PureFit', style: theme.textTheme.titleLarge),
              const SizedBox(height: 10),
              const Text(
                '• Pertanyaan sederhana (sisa kalori, gizi makanan, ide menu, meal plan, kalori olahraga) dijawab '
                'langsung di HP oleh mesin hitung PureFit, tanpa mengirim pesan ke server AI.\n'
                '• Pertanyaan lain dijawab model AI melalui server PureFit. API key tidak pernah disimpan di aplikasi.\n'
                '• Coach membaca profil, target, catatan makan 7 hari terakhir, dan tren beratmu untuk memberi saran yang relevan.\n'
                '• Coach memberi edukasi umum, bukan diagnosis. Untuk kondisi medis, konsultasikan ke dokter atau ahli gizi.\n'
                '• Coach menyimpan ringkasan singkat percakapan lama (preferensi dan kebiasaan) supaya tidak perlu mengirim seluruh riwayat. Ringkasan ikut terhapus saat riwayat chat dihapus.\n'
                '• Ada kuota pesan AI per hari dan batas per jam agar layanan tetap lancar. Pertanyaan yang dijawab langsung di HP tidak dihitung.',
                style: TextStyle(height: 1.5),
              ),
              const SizedBox(height: 14),
              const _RouterStatsTile(),
            ],
          ),
        );
      },
    );
  }
}

class _DisclaimerCard extends StatelessWidget {
  const _DisclaimerCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.health_and_safety_outlined, size: 18, color: scheme.onPrimaryContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'AI bukan pengganti dokter. Untuk kondisi medis, konsultasikan ke tenaga kesehatan.',
              style: TextStyle(fontSize: 12, height: 1.35, color: scheme.onPrimaryContainer),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final ChatMessage message;
  final ValueChanged<String> onAction;

  const _ChatBubble({required this.message, required this.onAction});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isUser = message.isUser;
    final maxWidth = MediaQuery.sizeOf(context).width * 0.82;

    final bubbleColor = isUser
        ? context.palette.hero
        : message.isError
            ? scheme.error.withValues(alpha: 0.08)
            : theme.cardTheme.color;
    final textColor = isUser ? context.palette.onHero : scheme.onSurface;
    final style = TextStyle(fontSize: 14, height: 1.45, color: textColor);

    Widget content;
    if (message.isStreaming && message.content.isEmpty) {
      content = const _TypingDots();
    } else if (isUser) {
      content = Text(message.content, style: style);
    } else {
      content = FormattedMessage(text: message.content, style: style);
    }

    final bubble = Container(
        constraints: BoxConstraints(maxWidth: maxWidth),
        margin: const EdgeInsets.symmetric(vertical: 5),
        padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 11),
        decoration: BoxDecoration(
          color: bubbleColor,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isUser ? 20 : 6),
            bottomRight: Radius.circular(isUser ? 6 : 20),
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            content,
            if (message.card != null) CoachCardView(messageId: message.id, card: message.card!),
            if (message.actions.isNotEmpty) ...[
              const SizedBox(height: 10),
              if (message.actionsTitle != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    message.actionsTitle!,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: scheme.onSurfaceVariant),
                  ),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final action in message.actions)
                    ActionChip(
                      label: Text(action.label),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => onAction(action.prompt),
                    ),
                ],
              ),
            ],
            if (message.isRouted) ...[
              const SizedBox(height: 8),
              const _RoutedLabel(),
            ] else if (message.isOffline) ...[
              const SizedBox(height: 8),
              _OfflineLabel(reason: message.offlineReason),
            ] else if (message.isError) ...[
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.error_outline_rounded, size: 13, color: scheme.error),
                  const SizedBox(width: 4),
                  Text('Gagal', style: TextStyle(fontSize: 11, color: scheme.error)),
                ],
              ),
            ],
          ],
        ),
      );

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: message.canRate
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [bubble, _FeedbackRow(message: message)],
            )
          : bubble,
    );
  }
}

/// Jempol naik/turun di bawah jawaban Coach (Tahap 6).
class _FeedbackRow extends ConsumerWidget {
  final ChatMessage message;

  const _FeedbackRow({required this.message});

  Future<void> _rate(BuildContext context, WidgetRef ref, int rating) async {
    final notifier = ref.read(chatProvider.notifier);
    final messenger = ScaffoldMessenger.of(context);
    var reasons = const <FeedbackReason>[];
    String? comment;
    // Jempol turun baru: tanyakan alasannya dulu. Menekan lagi = batal.
    if (rating < 0 && message.rating != -1) {
      final result = await showModalBottomSheet<_FeedbackInput>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (_) => const _FeedbackSheet(),
      );
      if (result == null) return;
      reasons = result.reasons;
      comment = result.comment;
    }
    final undo = message.rating == rating;
    final ok = await notifier.rate(message, rating, reasons: reasons, comment: comment);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(!ok
            ? 'Masukan belum tersimpan. Cek koneksi internetmu.'
            : undo
                ? 'Penilaian dibatalkan.'
                : 'Terima kasih atas masukannya!'),
        duration: const Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final rating = message.rating;
    Widget thumb(int value, IconData outlined, IconData filled, String tooltip) {
      final selected = rating == value;
      return IconButton(
        tooltip: tooltip,
        visualDensity: VisualDensity.compact,
        iconSize: 17,
        isSelected: selected,
        onPressed: () => _rate(context, ref, value),
        icon: Icon(outlined, color: scheme.onSurfaceVariant),
        selectedIcon: Icon(filled, color: scheme.primary),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(left: 2),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          thumb(1, Icons.thumb_up_outlined, Icons.thumb_up_rounded, 'Jawaban membantu'),
          thumb(-1, Icons.thumb_down_outlined, Icons.thumb_down_rounded, 'Jawaban kurang tepat'),
        ],
      ),
    );
  }
}

class _FeedbackInput {
  final List<FeedbackReason> reasons;
  final String? comment;

  const _FeedbackInput(this.reasons, this.comment);
}

class _FeedbackSheet extends StatefulWidget {
  const _FeedbackSheet();

  @override
  State<_FeedbackSheet> createState() => _FeedbackSheetState();
}

class _FeedbackSheetState extends State<_FeedbackSheet> {
  final _selected = <FeedbackReason>{};
  final _comment = TextEditingController();

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 16 + MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Apa yang kurang dari jawaban ini?', style: theme.textTheme.titleMedium),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final reason in FeedbackReason.values)
                  FilterChip(
                    label: Text(reason.label),
                    selected: _selected.contains(reason),
                    onSelected: (on) => setState(() => on ? _selected.add(reason) : _selected.remove(reason)),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _comment,
              maxLength: CoachFeedback.maxCommentLength,
              maxLines: 3,
              minLines: 1,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Komentar (opsional)',
                hintText: 'Misalnya: kalori nasi uduknya terlalu kecil',
              ),
            ),
            Text(
              'Pertanyaan dan jawaban ini akan ditinjau tim PureFit untuk memperbaiki Coach. '
              'Jangan tulis data pribadi di komentar.',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(
                _FeedbackInput(
                  [for (final r in FeedbackReason.values) if (_selected.contains(r)) r],
                  CoachFeedback.cleanComment(_comment.text),
                ),
              ),
              child: const Text('Kirim masukan'),
            ),
          ],
        ),
      ),
    );
  }
}

/// Jawaban router di HP: angka dari mesin hitung PureFit, tanpa server AI.
class _RoutedLabel extends StatelessWidget {
  const _RoutedLabel();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.bolt_rounded, size: 14, color: color),
        const SizedBox(width: 4),
        Flexible(
          child: Text(
            'Dijawab instan di HP · dihitung mesin PureFit',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: color),
          ),
        ),
      ],
    );
  }
}

/// Sisa kuota chat AI hari ini. Pertanyaan yang dijawab di HP tidak dihitung.
class _QuotaLine extends StatelessWidget {
  final CoachQuota quota;

  const _QuotaLine({required this.quota});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final empty = quota.remaining == 0;
    final text = empty
        ? 'Kuota pesan AI hari ini habis · pertanyaan sederhana tetap dijawab di HP'
        : 'Sisa ${quota.remaining} dari ${quota.limit} pesan AI hari ini · pertanyaan sederhana tidak dihitung';
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(fontSize: 11, color: empty ? context.palette.burn : scheme.onSurfaceVariant),
      ),
    );
  }
}

/// Persentase pesan yang dijawab router di HP pada perangkat ini.
class _RouterStatsTile extends ConsumerWidget {
  const _RouterStatsTile();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final stats = ref.watch(routerStatsProvider);
    final scheme = Theme.of(context).colorScheme;
    final percent = (stats.localShare * 100).round();
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(Icons.bolt_rounded, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              stats.total == 0
                  ? 'Belum ada pesan di perangkat ini.'
                  : '${stats.local} dari ${stats.total} pesan ($percent%) dijawab langsung di HP.',
              style: const TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
          if (stats.total > 0)
            TextButton(
              onPressed: () => ref.read(routerStatsProvider.notifier).reset(),
              child: const Text('Reset'),
            ),
        ],
      ),
    );
  }
}

/// Label jelas untuk jawaban dari bot offline (aturan di HP, bukan AI).
class _OfflineLabel extends StatelessWidget {
  final String? reason;

  const _OfflineLabel({this.reason});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = context.palette.burn;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.wifi_off_rounded, size: 13, color: color),
              const SizedBox(width: 5),
              Text(
                'Mode offline · bukan jawaban AI',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color),
              ),
            ],
          ),
          if (reason != null && reason!.isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              reason!,
              style: TextStyle(fontSize: 10.5, height: 1.3, color: scheme.onSurfaceVariant),
            ),
          ],
        ],
      ),
    );
  }
}

class _TypingDots extends StatefulWidget {
  const _TypingDots();

  @override
  State<_TypingDots> createState() => _TypingDotsState();
}

class _TypingDotsState extends State<_TypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return SizedBox(
      height: 20,
      width: 44,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          return Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(3, (i) {
              final t = (_controller.value - i * 0.18) % 1.0;
              final lift = t < 0.5 ? t * 2 : (1 - t) * 2;
              return Transform.translate(
                offset: Offset(0, -4 * lift),
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color.withValues(alpha: 0.4 + 0.6 * lift),
                  ),
                ),
              );
            }),
          );
        },
      ),
    );
  }
}
