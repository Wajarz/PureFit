import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/gamification/presentation/gamification_provider.dart';

/// Semua badge: yang sudah didapat berwarna, yang terkunci abu-abu beserta
/// syaratnya.
class BadgeScreen extends ConsumerWidget {
  const BadgeScreen({super.key});

  static void open(BuildContext context) =>
      Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const BadgeScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(gamificationProvider);
    final theme = Theme.of(context);
    final level = state.level;
    return Scaffold(
      appBar: AppBar(title: const Text('Badge & Level')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Level ${level.level} · ${level.name}', style: theme.textTheme.titleLarge),
                  const SizedBox(height: 4),
                  Text('${level.xp} XP · ${level.toNext} XP lagi ke level berikutnya',
                      style: theme.textTheme.bodySmall),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(value: level.progress, minHeight: 8),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'XP sekali per aksi per hari: check-in 10, semua makan utama 15, target air 10, '
                    'olahraga 15, timbang 10, misi harian 20.',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (state.streak.shields > 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Icon(Icons.shield_rounded, size: 16, color: theme.colorScheme.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '${state.streak.shields} perisai streak: otomatis menjaga streak jika satu hari terlewat.',
                            style: theme.textTheme.bodySmall,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text('${state.badgesEarned} dari ${Badges.all.length} badge', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.05,
            children: [
              for (final badge in Badges.all) _BadgeTile(badge: badge, earnedAt: state.badges[badge.id]),
            ],
          ),
        ],
      ),
    );
  }
}

class _BadgeTile extends StatelessWidget {
  final BadgeDef badge;
  final DateTime? earnedAt;

  const _BadgeTile({required this.badge, this.earnedAt});

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final earned = earnedAt != null;
    final color = earned ? AppPalette.kunyit : scheme.outline;
    return Semantics(
      label: earned ? 'Badge ${badge.name}, sudah didapat' : 'Badge ${badge.name}, terkunci. Syarat: ${badge.requirement}',
      child: Card(
        color: earned ? null : scheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                earned ? Icons.workspace_premium_rounded : Icons.lock_outline_rounded,
                size: 36,
                color: color,
              ),
              const SizedBox(height: 8),
              Text(
                badge.name,
                textAlign: TextAlign.center,
                style: theme.textTheme.titleSmall?.copyWith(color: earned ? null : scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 4),
              Text(
                earned
                    ? 'Didapat ${earnedAt!.day} ${_months[earnedAt!.month - 1]} ${earnedAt!.year}'
                    : badge.requirement,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(fontSize: 11.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
