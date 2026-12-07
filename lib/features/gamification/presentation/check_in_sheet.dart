import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/notifications/reminder_provider.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/ai_coach/engine/coach_faq.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';

/// Satu tips per hari dari FAQ Coach (hanya jawaban tanpa angka pribadi).
final dailyTipProvider = FutureProvider<FaqEntry?>((ref) async {
  try {
    final entries = (await loadCoachFaq()).where((e) => e.variables.isEmpty && e.answer.length <= 600).toList();
    if (entries.isEmpty) return null;
    final today = dayOf(DateTime.now());
    return entries[today.difference(DateTime(2026)).inDays.abs() % entries.length];
  } catch (_) {
    return null;
  }
});

Future<void> showCheckInSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (_) => const CheckInSheet(),
  );
}

class CheckInSheet extends ConsumerStatefulWidget {
  const CheckInSheet({super.key});

  @override
  ConsumerState<CheckInSheet> createState() => _CheckInSheetState();
}

class _CheckInSheetState extends ConsumerState<CheckInSheet> {
  int? _mood;
  SleepQuality? _sleep;
  CheckInResult? _result;

  void _submit() {
    final mood = _mood;
    if (mood == null) return;
    final result = ref.read(gamificationProvider.notifier).checkIn(mood: mood, sleep: _sleep);
    if (result == null) {
      Navigator.of(context).pop();
      return;
    }
    HapticFeedback.mediumImpact();
    setState(() => _result = result);
    // Pengingat besok (izin notifikasi diminta sekali di sini).
    ref.read(reminderProvider.notifier).afterCheckIn();
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottom),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 280),
          child: _result == null ? _input(context) : _done(context, _result!),
        ),
      ),
    );
  }

  Widget _input(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      key: const ValueKey('input'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Check-in hari ini', style: theme.textTheme.titleLarge),
        const SizedBox(height: 4),
        Text('Tidak ada jawaban salah. Ini hanya untukmu.', style: theme.textTheme.bodySmall),
        const SizedBox(height: 18),
        Text('Bagaimana perasaanmu?', style: theme.textTheme.titleSmall),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            for (var mood = 1; mood <= 5; mood++)
              _MoodButton(
                mood: mood,
                selected: _mood == mood,
                onTap: () => setState(() => _mood = mood),
              ),
          ],
        ),
        const SizedBox(height: 20),
        Text('Tidurmu semalam? (opsional)', style: theme.textTheme.titleSmall),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<SleepQuality>(
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            segments: [
              for (final s in SleepQuality.values) ButtonSegment(value: s, label: Text(s.label)),
            ],
            selected: {?_sleep},
            onSelectionChanged: (value) => setState(() => _sleep = value.isEmpty ? null : value.first),
          ),
        ),
        const SizedBox(height: 22),
        SizedBox(
          width: double.infinity,
          child: FilledButton.icon(
            onPressed: _mood == null ? null : _submit,
            icon: const Icon(Icons.local_fire_department_rounded),
            label: const Text('Check-in'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 50)),
          ),
        ),
        if (_mood == null) ...[
          const SizedBox(height: 8),
          Center(
            child: Text('Pilih suasana hati dulu ya', style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant)),
          ),
        ],
      ],
    );
  }

  Widget _done(BuildContext context, CheckInResult result) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final tip = ref.watch(dailyTipProvider).valueOrNull;
    final missionDone = ref.watch(gamificationProvider.select((s) => s.missionDone));
    return Column(
      key: const ValueKey('done'),
      mainAxisSize: MainAxisSize.min,
      children: [
        TweenAnimationBuilder<double>(
          tween: Tween(begin: 0.3, end: 1),
          duration: const Duration(milliseconds: 700),
          curve: Curves.elasticOut,
          builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
          child: Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: AppPalette.kunyit.withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.local_fire_department_rounded, size: 56, color: AppPalette.kunyit),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          '+${result.xpGained} XP · Streak ${result.streak} hari',
          style: theme.textTheme.titleLarge,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Text(
          result.leveledUp
              ? 'Naik ke Level ${result.level.level} · ${result.level.name}! 🎉'
              : 'Level ${result.level.level} · ${result.level.name} · ${result.level.toNext} XP lagi',
          style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          textAlign: TextAlign.center,
        ),
        if (result.newBadges.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              for (final b in result.newBadges)
                Chip(
                  avatar: const Icon(Icons.workspace_premium_rounded, size: 16),
                  label: Text('Badge baru: ${b.name}'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _InfoTile(
          icon: missionDone ? Icons.task_alt_rounded : Icons.flag_rounded,
          title: missionDone ? 'Misi hari ini selesai (+20 XP)' : 'Misi hari ini (+20 XP)',
          body: result.mission.title,
        ),
        if (tip != null) ...[
          const SizedBox(height: 8),
          _InfoTile(icon: Icons.lightbulb_outline_rounded, title: 'Tips: ${tip.questions.first}', body: tip.answer),
        ],
        const SizedBox(height: 16),
        SizedBox(
          width: double.infinity,
          child: FilledButton.tonal(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Selesai'),
          ),
        ),
      ],
    );
  }
}

class _MoodButton extends StatelessWidget {
  final int mood;
  final bool selected;
  final VoidCallback onTap;

  const _MoodButton({required this.mood, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: 'Suasana hati ${Mood.label(mood)}',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          width: 58,
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? scheme.primaryContainer : scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: selected ? scheme.primary : Colors.transparent, width: 2),
          ),
          child: Column(
            children: [
              AnimatedScale(
                scale: selected ? 1.15 : 1,
                duration: const Duration(milliseconds: 160),
                child: Text(Mood.emoji(mood), style: const TextStyle(fontSize: 26)),
              ),
              const SizedBox(height: 4),
              Text(Mood.label(mood), style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String body;

  const _InfoTile({required this.icon, required this.title, required this.body});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 2),
                Text(
                  body.replaceAll('**', ''),
                  style: theme.textTheme.bodySmall?.copyWith(fontSize: 12.5, height: 1.4),
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
