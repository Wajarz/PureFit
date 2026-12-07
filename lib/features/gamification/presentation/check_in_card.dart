import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/food_photo.dart';
import 'package:purefit/features/gamification/presentation/badge_screen.dart';
import 'package:purefit/features/gamification/presentation/check_in_sheet.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';

/// Kartu check-in di Home: kalender mini 7 hari, api streak, level, misi.
class CheckInCard extends ConsumerWidget {
  const CheckInCard({super.key});

  static const _dayLetters = ['Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab', 'Min'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gamificationProvider);
    final theme = Theme.of(context);

    // Umumkan badge baru dari aktivitas lain (air, olahraga, catatan makan).
    ref.listen(gamificationProvider.select((s) => s.badgesEarned), (previous, next) {
      if (previous == null || next <= previous) return;
      final badges = ref.read(gamificationProvider.notifier).takeNewBadges();
      if (badges.isEmpty) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
        content: Text('Badge baru: ${badges.map((b) => b.name).join(', ')} 🎉'),
        action: SnackBarAction(label: 'Lihat', onPressed: () => BadgeScreen.open(context)),
        persist: false,
      ));
    });

    final today = state.today;
    final days = [for (var i = 6; i >= 0; i--) today.subtract(Duration(days: i))];
    final checked = state.checkInDays;
    final level = state.level;
    final todayCheckIn = state.todayCheckIn;
    const white = Colors.white;
    final dim = Colors.white.withValues(alpha: 0.75);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: PhotoBackdrop(
        asset: PhotoBackdrop.campur,
        child: Container(
          width: double.infinity,
          decoration: PhotoBackdrop.scrim(Alignment.centerLeft, Alignment.centerRight),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  _Flame(active: state.checkedInToday),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Streak ${state.dailyStreak} hari',
                      style: theme.textTheme.headlineSmall?.copyWith(color: AppPalette.dark.heroNumber),
                    ),
                  ),
                  for (var i = 0; i < state.streak.shields; i++)
                    const Padding(
                      padding: EdgeInsets.only(left: 2),
                      child: Tooltip(
                        message: 'Perisai streak',
                        child: Icon(Icons.shield_rounded, size: 18, color: white),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                'Level ${level.level} · ${level.name} · ${level.xp} XP',
                style: theme.textTheme.bodyMedium?.copyWith(color: white),
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: level.progress,
                  minHeight: 6,
                  color: AppPalette.kunyit,
                  backgroundColor: Colors.white.withValues(alpha: 0.25),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  for (final day in days)
                    _DayDot(
                      label: _dayLetters[day.weekday - 1],
                      date: day.day,
                      status: checked.contains(day)
                          ? _DotStatus.done
                          : state.streak.shieldedDays.contains(day)
                              ? _DotStatus.shield
                              : day == today
                                  ? _DotStatus.today
                                  : _DotStatus.missed,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Icon(state.missionDone ? Icons.task_alt_rounded : Icons.flag_rounded, size: 16, color: white),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Misi: ${state.mission.title}${state.missionDone ? ' ✓' : ''}',
                      style: TextStyle(color: dim, fontSize: 12.5),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        minimumSize: const Size(0, 46),
                        backgroundColor: AppPalette.kunyit,
                        foregroundColor: AppPalette.ink,
                        disabledBackgroundColor: const Color(0xFF4A3125),
                        disabledForegroundColor: white,
                      ),
                      onPressed: state.checkedInToday ? null : () => showCheckInSheet(context),
                      child: Text(
                        todayCheckIn == null ? 'Check-in' : 'Sudah check-in ${Mood.emoji(todayCheckIn.mood)}',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: white, minimumSize: const Size(0, 46)),
                    onPressed: () => BadgeScreen.open(context),
                    icon: const Icon(Icons.workspace_premium_rounded, size: 18),
                    label: Text('${state.badgesEarned} badge'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Flame extends StatelessWidget {
  final bool active;

  const _Flame({required this.active});

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: active ? 0.6 : 1, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.elasticOut,
      builder: (context, scale, child) => Transform.scale(scale: scale, child: child),
      child: Icon(
        Icons.local_fire_department_rounded,
        size: 30,
        color: active ? AppPalette.kunyit : Colors.white.withValues(alpha: 0.6),
      ),
    );
  }
}

enum _DotStatus { done, shield, today, missed }

class _DayDot extends StatelessWidget {
  final String label;
  final int date;
  final _DotStatus status;

  const _DayDot({required this.label, required this.date, required this.status});

  @override
  Widget build(BuildContext context) {
    const size = 30.0;
    final white = Colors.white;
    final (Color fill, Color border, Widget inner) = switch (status) {
      _DotStatus.done => (
          AppPalette.kunyit,
          AppPalette.kunyit,
          const Icon(Icons.check_rounded, size: 18, color: AppPalette.ink),
        ),
      _DotStatus.shield => (
          Colors.white.withValues(alpha: 0.2),
          white,
          Icon(Icons.shield_rounded, size: 15, color: white),
        ),
      _DotStatus.today => (
          Colors.transparent,
          white,
          Text('$date', style: TextStyle(color: white, fontSize: 12, fontWeight: FontWeight.w700)),
        ),
      _DotStatus.missed => (
          Colors.white.withValues(alpha: 0.1),
          Colors.transparent,
          Text('$date', style: TextStyle(color: white.withValues(alpha: 0.6), fontSize: 12)),
        ),
    };
    final description = switch (status) {
      _DotStatus.done => 'sudah check-in',
      _DotStatus.shield => 'dijaga perisai',
      _DotStatus.today => 'hari ini, belum check-in',
      _DotStatus.missed => 'tidak check-in',
    };
    return Semantics(
      label: '$label $date, $description',
      child: ExcludeSemantics(
        child: Column(
          children: [
            Text(label, style: TextStyle(color: white.withValues(alpha: 0.85), fontSize: 11)),
            const SizedBox(height: 4),
            Container(
              width: size,
              height: size,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fill,
                shape: BoxShape.circle,
                border: Border.all(color: border, width: 1.5),
              ),
              child: inner,
            ),
          ],
        ),
      ),
    );
  }
}
