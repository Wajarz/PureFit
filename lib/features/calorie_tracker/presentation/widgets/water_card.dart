import 'package:flutter/material.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

/// Kartu air minum dengan 10 gelas (@250 ml).
class WaterCard extends StatelessWidget {
  final int waterMl;
  final ValueChanged<int> onAdd;
  final bool compact;

  const WaterCard({super.key, required this.waterMl, required this.onAdd, this.compact = false});

  static const _glassMl = 250;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final water = context.palette.water;
    const target = TrackingState.waterTargetMl;
    final glasses = target ~/ _glassMl;
    final filled = (waterMl / _glassMl).floor();

    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                runSpacing: 8,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.water_drop_rounded, color: water, size: 32),
                      const SizedBox(width: 12),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Air minum', style: theme.textTheme.titleSmall),
                            Text(
                              '${formatThousands(waterMl)} / ${formatThousands(target)} ml',
                              style: theme.textTheme.bodySmall,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        onPressed: waterMl > 0 ? () => onAdd(-_glassMl) : null,
                        tooltip: 'Kurangi segelas',
                        icon: const Icon(Icons.remove_circle_outline_rounded),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: () => onAdd(_glassMl),
                        icon: const Icon(Icons.add_rounded, size: 18),
                        label: const Text('250 ml'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(0, 48),
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          foregroundColor: water,
                          backgroundColor: water.withValues(alpha: 0.12),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if (!compact) ...[
              const SizedBox(height: 12),
              Row(
                children: [
                  for (var i = 0; i < glasses; i++)
                    Expanded(
                      child: GestureDetector(
                        onTap: () => onAdd((i + 1) * _glassMl - waterMl),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 2),
                          child: AnimatedContainer(
                            duration: Duration(milliseconds: 200 + i * 30),
                            height: 34,
                            decoration: BoxDecoration(
                              color: i < filled ? water : water.withValues(alpha: 0.12),
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(4),
                                bottom: Radius.circular(10),
                              ),
                            ),
                            child: i < filled
                                ? Icon(
                                    Icons.water_drop,
                                    size: 14,
                                    color: theme.cardTheme.color,
                                  )
                                : null,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ] else ...[
              const SizedBox(height: 10),
              SoftProgressBar(value: waterMl / target, color: water),
            ],
          ],
        ),
      ),
    );
  }
}
