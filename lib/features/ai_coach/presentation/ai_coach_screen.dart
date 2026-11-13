import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/utils/ai_guardrails.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_provider.dart';

class AiCoachScreen extends ConsumerStatefulWidget {
  const AiCoachScreen({super.key});

  @override
  ConsumerState<AiCoachScreen> createState() => _AiCoachScreenState();
}

class _ChatMessage {
  final String role;
  final String content;

  const _ChatMessage({required this.role, required this.content});

  bool get isUser => role == 'user';
}

class _AiCoachScreenState extends ConsumerState<AiCoachScreen> {
  static const _quickPrompts = [
    'Sisa kalori hari ini?',
    'Ide menu tinggi protein',
    'Tips olahraga 20 menit',
    'Kenapa berat saya stagnan?',
  ];

  final _textController = TextEditingController();
  final _focusNode = FocusNode();
  final _scrollController = ScrollController();
  final _messages = <_ChatMessage>[];
  bool _isTyping = false;

  @override
  void initState() {
    super.initState();
    _messages.add(
      const _ChatMessage(
        role: 'assistant',
        content:
            'Halo! Saya AI Coach PureFit. Saya bisa membantu soal menu, target kalori, olahraga, dan progres berat badan. Apa yang ingin kamu tanyakan?',
      ),
    );
  }

  @override
  void dispose() {
    _textController.dispose();
    _focusNode.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage([String? preset]) {
    final text = (preset ?? _textController.text).trim();
    if (text.isEmpty || _isTyping) return;

    _textController.clear();
    setState(() {
      _messages.add(_ChatMessage(role: 'user', content: text));
      _isTyping = true;
    });
    _scrollToBottom();

    Future<void>.delayed(const Duration(milliseconds: 450), () {
      if (!mounted) return;
      final response = _buildResponse(text);
      setState(() {
        _messages.add(_ChatMessage(role: 'assistant', content: response));
        _isTyping = false;
      });
      _scrollToBottom();
    });
  }

  String _buildResponse(String text) {
    final lower = text.toLowerCase();
    final profile = ref.read(userProfileProvider);
    final tracking = ref.read(trackingProvider);
    final weightState = ref.read(weightProvider);
    final currentWeight =
        weightState.currentWeight ?? profile.currentWeightKg;

    final risk = AIGuardrails.checkDisorderRisk(text);
    if (risk != null) {
      return 'Saya mendengar ini menyiksa Anda. Sangat disarankan untuk berkonsultasi dengan psikolog atau dokter untuk mendapatkan bantuan profesional mengenai masalah ini. '
          'Kamu tidak harus menghadapi ini sendirian, dan tubuhmu tidak perlu dihukum untuk menjadi berharga.';
    }

    final numbers = RegExp(r'\d+')
        .allMatches(text)
        .map((match) => int.tryParse(match.group(0) ?? ''))
        .whereType<int>()
        .toList();
    if ((lower.contains('kalori') || lower.contains('kcal')) &&
        numbers.any((value) =>
            AIGuardrails.isDangerouslyLowCalories(value.toDouble(), profile.gender))) {
      final minimum = profile.gender == 'male' ? 1500 : 1200;
      return 'Saya tidak merekomendasikan asupan di bawah $minimum kcal per hari tanpa pengawasan tenaga medis. '
          'Target harianmu saat ini sekitar ${profile.dailyCalorieTarget} kcal. Kalau kamu merasa sulit mencapai target, kita bisa cari strategi yang lebih aman dan realistis.';
    }

    if (lower.contains('diabetes') ||
        lower.contains('hipertensi') ||
        lower.contains('hamil') ||
        lower.contains('menyusui') ||
        lower.contains('penyakit')) {
      return 'Untuk kondisi medis seperti ini, saran diet sebaiknya datang dari dokter atau ahli gizi yang memahami kondisimu. '
          'Saya bisa membantu menyusun pertanyaan atau mencatat pola makan, tetapi bukan pengganti konsultasi medis.';
    }

    if (lower.contains('sisa') ||
        lower.contains('kalori') ||
        lower.contains('target')) {
      return 'Target harianmu ${tracking.targetCalories} kcal. Sudah tercatat ${tracking.consumedCalories} kcal, jadi sisa ${tracking.remainingCalories} kcal. '
          'Kalau ingin makan lagi, pilih kombinasi protein + sayur + karbohidrat secukupnya agar kenyang lebih lama.';
    }

    if (lower.contains('menu') ||
        lower.contains('makan') ||
        lower.contains('resep') ||
        lower.contains('protein')) {
      if (tracking.remainingCalories > 600) {
        return 'Sisa kalorimu masih cukup lega. Contoh menu: nasi merah + ayam panggang + tumis sayur, atau gado-gado dengan porsi wajar. '
            'Untuk protein tambahan, pilih telur, tahu, tempe, ikan, atau ayam.';
      }
      return 'Sisa kalorimu ${tracking.remainingCalories} kcal. Pilih yang ringan tapi mengenyangkan: sup ayam + sayur, telur rebus + buah, atau yogurt + pisang. '
          'Hindari minuman manis agar kalori tidak cepat habis.';
    }

    if (lower.contains('olahraga') ||
        lower.contains('latihan') ||
        lower.contains('gym') ||
        lower.contains('jalan')) {
      return 'Untuk memulai, coba 20–30 menit jalan cepat atau latihan kekuatan ringan 2–3 kali seminggu. '
          'Pilih aktivitas yang kamu nikmati agar lebih mudah konsisten. Jangan lupa pemanasan dan minum air cukup.';
    }

    if (lower.contains('berat') ||
        lower.contains('timbang') ||
        lower.contains('progres') ||
        lower.contains('stagnan')) {
      return 'Berat terakhirmu ${currentWeight.toStringAsFixed(1)} kg, dengan target ${profile.targetWeightKg.toStringAsFixed(1)} kg. '
          'Fluktuasi harian itu normal. Fokus pada tren 2–4 minggu, bukan angka satu hari. Buka halaman Timbang untuk melihat prediksi dan grafiknya.';
    }

    if (lower.contains('air') || lower.contains('minum')) {
      return 'Minum sekitar 2 liter air per hari, atau 8 gelas. Sebar sepanjang hari, bukan sekaligus. '
          'Kalau sedang berolahraga atau cuaca panas, kebutuhan bisa lebih tinggi.';
    }

    if (lower.contains('gagal') ||
        lower.contains('sedih') ||
        lower.contains('capek') ||
        lower.contains('malas')) {
      return 'Terima kasih sudah jujur. Progres tidak harus sempurna. Pilih satu langkah kecil hari ini, misalnya minum air atau jalan 10 menit. '
          'Konsistensi yang lembut biasanya lebih bertahan daripada target yang terlalu keras.';
    }

    return 'Saya bisa membantu soal menu, target kalori, olahraga, air minum, dan progres berat badan. '
        'Coba tanyakan salah satu, misalnya: "Sisa kalori hari ini?" atau "Ide menu tinggi protein".';
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_scrollController.hasClients) return;
      _scrollController.animateTo(
        _scrollController.position.maxScrollExtent,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('AI Coach'),
        actions: [
          IconButton(
            icon: const Icon(Icons.info_outline),
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'AI Coach memberi edukasi umum, bukan diagnosis atau pengganti dokter.',
                  ),
                ),
              );
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.health_and_safety_outlined,
                    size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'AI bukan pengganti dokter. Untuk kondisi medis, konsultasikan ke tenaga kesehatan.',
                    style: TextStyle(
                      fontSize: 11,
                      height: 1.35,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView.builder(
              controller: _scrollController,
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 8),
              itemCount: _messages.length + (_isTyping ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= _messages.length) {
                  return const _TypingBubble();
                }
                return _ChatBubble(message: _messages[index]);
              },
            ),
          ),
          SizedBox(
            height: 44,
            child: ListView.separated(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              scrollDirection: Axis.horizontal,
              itemCount: _quickPrompts.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                return ActionChip(
                  label: Text(
                    _quickPrompts[index],
                    style: const TextStyle(fontSize: 11),
                  ),
                  onPressed: _isTyping
                      ? null
                      : () => _sendMessage(_quickPrompts[index]),
                );
              },
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _textController,
                      focusNode: _focusNode,
                      textInputAction: TextInputAction.send,
                      decoration: const InputDecoration(
                        hintText: 'Tanyakan tentang diet atau fitness...',
                      ),
                      onSubmitted: (_) => _sendMessage(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _isTyping ? null : _sendMessage,
                    tooltip: 'Kirim',
                    icon: const Icon(Icons.send_rounded),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ChatBubble extends StatelessWidget {
  final _ChatMessage message;

  const _ChatBubble({required this.message});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isUser = message.isUser;

    return Align(
      alignment: isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.80,
        ),
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: isUser ? scheme.primary : scheme.surfaceContainerLow,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(isUser ? 16 : 4),
            bottomRight: Radius.circular(isUser ? 4 : 16),
          ),
        ),
        child: Text(
          message.content,
          style: TextStyle(
            fontSize: 13,
            height: 1.4,
            color: isUser ? scheme.onPrimary : scheme.onSurface,
          ),
        ),
      ),
    );
  }
}

class _TypingBubble extends StatelessWidget {
  const _TypingBubble();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          color: scheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 12,
              height: 12,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: scheme.primary,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'AI sedang mengetik...',
              style: TextStyle(
                fontSize: 11,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
