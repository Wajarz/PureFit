import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/ai_coach/domain/coach_card.dart';
import 'package:purefit/features/ai_coach/domain/coach_router.dart';
import 'package:purefit/features/ai_coach/engine/exercise_advisor.dart';
import 'package:purefit/features/ai_coach/engine/food_lookup.dart';
import 'package:purefit/features/ai_coach/engine/meal_builder.dart';
import 'package:purefit/features/ai_coach/presentation/chat_provider.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

/// Item kartu yang sudah disimpan ke catatan makan ("idPesan:item"), supaya
/// tombol tetap berstatus tersimpan walau gelembung chat di-scroll ulang.
final savedCoachItemsProvider = StateProvider<Set<String>>((ref) => const {});

/// Kartu interaktif di bawah jawaban router.
class CoachCardView extends StatelessWidget {
  final String messageId;
  final CoachCard card;

  const CoachCardView({super.key, required this.messageId, required this.card});

  @override
  Widget build(BuildContext context) {
    return switch (card) {
      MenuCard c => _MenuCardView(messageId: messageId, card: c),
      NutritionCard c => _NutritionCardView(messageId: messageId, card: c),
      MealPlanCard c => _MealPlanCardView(messageId: messageId, card: c),
      ExerciseCard c => _ExerciseCardView(messageId: messageId, card: c),
    };
  }
}

class _MenuCardView extends StatelessWidget {
  final String messageId;
  final MenuCard card;

  const _MenuCardView({required this.messageId, required this.card});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < card.options.length; i++)
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final component in card.options[i].components)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 2),
                    child: Text('• ${component.label}', style: const TextStyle(fontSize: 13, height: 1.35)),
                  ),
                const SizedBox(height: 6),
                _NumbersRow(
                  calories: card.options[i].calories,
                  protein: card.options[i].protein,
                  priceRp: card.options[i].priceRp,
                ),
                const SizedBox(height: 4),
                _SaveButton(
                  itemKey: '$messageId:$i',
                  label: 'Simpan ke catatan makan',
                  onSave: (ref) => _logOption(ref, card.options[i]),
                  savedMessage: '${card.options[i].title} dicatat sebagai ${card.options[i].mealTime.label.toLowerCase()}.',
                ),
              ],
            ),
          ),
        _AnotherMenuButton(card: card),
      ],
    );
  }
}

/// "Kasih pilihan lain": set menu baru dengan filter yang sama.
class _AnotherMenuButton extends ConsumerWidget {
  final MenuCard card;

  const _AnotherMenuButton({required this.card});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sending = ref.watch(chatProvider.select((s) => s.isSending));
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          onPressed: sending ? null : () => ref.read(chatProvider.notifier).anotherMenu(card),
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Kasih pilihan lain'),
          style: OutlinedButton.styleFrom(visualDensity: VisualDensity.compact),
        ),
      ),
    );
  }
}

void _logOption(WidgetRef ref, MealOption option) {
  final n = option.nutrition;
  ref.read(trackingProvider.notifier).addFoodLog(
        name: _clip(option.title),
        calories: option.calories,
        mealType: option.mealTime.key,
        protein: n.protein.round(),
        carbs: n.carbs.round(),
        fat: n.fat.round(),
        source: 'meal_plan',
      );
}

/// Kolom nama di food_logs maksimal 120 karakter.
String _clip(String name) => name.length <= 120 ? name : '${name.substring(0, 117)}...';

class _NutritionCardView extends StatelessWidget {
  final String messageId;
  final NutritionCard card;

  const _NutritionCardView({required this.messageId, required this.card});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < card.items.length; i++)
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(card.items[i].food.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                Text(
                  CoachRouter.portionText(card.items[i]),
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _Chip('${card.items[i].nutrition.calories.round()} kkal', palette.burn),
                    _Chip('P ${formatGram(card.items[i].nutrition.protein)} g', palette.protein),
                    _Chip('K ${formatGram(card.items[i].nutrition.carbs)} g', palette.carbs),
                    _Chip('L ${formatGram(card.items[i].nutrition.fat)} g', palette.fat),
                  ],
                ),
                const SizedBox(height: 4),
                _MealTypeSaveButton(itemKey: '$messageId:$i', lookup: card.items[i]),
              ],
            ),
          ),
      ],
    );
  }
}

/// Tombol simpan dengan pilihan waktu makan (gizi satu makanan bisa untuk
/// waktu makan mana saja).
class _MealTypeSaveButton extends ConsumerWidget {
  final String itemKey;
  final FoodLookup lookup;

  const _MealTypeSaveButton({required this.itemKey, required this.lookup});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedCoachItemsProvider).contains(itemKey);
    if (saved) return const _SavedLabel();
    return PopupMenuButton<String>(
      tooltip: 'Pilih waktu makan',
      initialValue: MealType.suggestedFor(DateTime.now()),
      onSelected: (mealType) {
        final n = lookup.nutrition;
        ref.read(trackingProvider.notifier).addFoodLog(
              name: _clip(lookup.food.name),
              calories: n.calories.round(),
              mealType: mealType,
              protein: n.protein.round(),
              carbs: n.carbs.round(),
              fat: n.fat.round(),
              amount: lookup.amount,
              unit: lookup.food.unit,
              source: 'database',
            );
        _markSaved(ref, itemKey);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
          content: Text('${lookup.food.name} dicatat sebagai ${MealType.byKey(mealType).label.toLowerCase()}.'),
        ));
      },
      itemBuilder: (context) => [
        for (final meal in MealType.all)
          PopupMenuItem(
            value: meal.key,
            child: Row(children: [Icon(meal.icon, size: 18), const SizedBox(width: 10), Text(meal.label)]),
          ),
      ],
      child: const _ButtonLook(label: 'Simpan ke catatan makan'),
    );
  }
}

class _MealPlanCardView extends StatelessWidget {
  final String messageId;
  final MealPlanCard card;

  const _MealPlanCardView({required this.messageId, required this.card});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final days = card.plan.days;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final day in days)
          _Panel(
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                initiallyExpanded: day.dayIndex == 0,
                tilePadding: EdgeInsets.zero,
                childrenPadding: EdgeInsets.zero,
                dense: true,
                title: Text(
                  days.length == 1 ? 'Menu sehari' : 'Hari ${day.dayIndex + 1}',
                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                ),
                subtitle: Text(
                  '${day.calories} kkal · ±${formatRupiah(day.priceRp)}',
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                children: [
                  for (final meal in day.meals)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${meal.mealTime.label} · ${meal.calories} kkal',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: scheme.primary),
                          ),
                          Text(
                            meal.components.map((c) => c.label).join(' + '),
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
                        ],
                      ),
                    ),
                  if (day.dayIndex == 0)
                    _SaveButton(
                      itemKey: '$messageId:day0',
                      label: days.length == 1
                          ? 'Simpan ke catatan makan'
                          : 'Simpan menu hari ini ke catatan makan',
                      onSave: (ref) {
                        for (final meal in day.meals) {
                          _logOption(ref, meal);
                        }
                      },
                      savedMessage: 'Menu hari ini (${day.calories} kkal) masuk ke catatan makan.',
                    ),
                ],
              ),
            ),
          ),
        for (final note in card.plan.notes)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(note, style: TextStyle(fontSize: 12, height: 1.35, color: scheme.onSurfaceVariant)),
          ),
      ],
    );
  }
}

class _ExerciseCardView extends StatelessWidget {
  final String messageId;
  final ExerciseCard card;

  const _ExerciseCardView({required this.messageId, required this.card});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final weekly = card.weekly;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (weekly == null)
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(card.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 6),
                for (final session in card.sessions) _SessionRow(session: session),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  children: [
                    _Chip('${card.minutes} menit', scheme.primary),
                    _Chip('±${card.calories} kkal', context.palette.burn),
                  ],
                ),
                const SizedBox(height: 4),
                _SaveButton(
                  itemKey: '$messageId:exercise',
                  label: 'Sudah selesai? Catat ke Olahraga',
                  savedLabel: 'Tercatat di Olahraga',
                  onSave: (ref) {
                    final notifier = ref.read(workoutProvider.notifier);
                    final now = DateTime.now();
                    for (final s in card.sessions) {
                      notifier.add(WorkoutLog(
                        id: '',
                        activityId: s.activity.id,
                        activityName: s.activity.name,
                        minutes: s.minutes,
                        calories: s.calories,
                        loggedAt: now,
                      ));
                    }
                  },
                  savedMessage: 'Latihan ${card.minutes} menit dicatat di Olahraga.',
                ),
              ],
            ),
          )
        else
          _Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(card.title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                const SizedBox(height: 6),
                for (final day in weekly.days)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 58,
                          child: Text(
                            day.dayName,
                            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: scheme.primary),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            day.isRest
                                ? 'Istirahat'
                                : day.sessions.map((s) => '${s.activity.name} ${s.minutes} mnt').join(' + '),
                            style: const TextStyle(fontSize: 13, height: 1.35),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  children: [
                    _Chip('${weekly.moderateMinutes} menit kardio', scheme.primary),
                    _Chip('Kekuatan ${weekly.strengthDays}×', context.palette.protein),
                  ],
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        if (card.note != null && weekly != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(card.note!, style: TextStyle(fontSize: 12, height: 1.35, color: scheme.onSurfaceVariant)),
          ),
      ],
    );
  }
}

class _SessionRow extends StatelessWidget {
  final ExerciseSession session;

  const _SessionRow({required this.session});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final kind = switch (session.activity.kind) {
      ActivityKind.kardio => 'Kardio',
      ActivityKind.kekuatan => 'Kekuatan',
      ActivityKind.kelenturan => 'Kelenturan',
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Icon(Icons.fitness_center_rounded, size: 16, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              '${session.activity.name} · ${session.minutes} menit',
              style: const TextStyle(fontSize: 13, height: 1.35),
            ),
          ),
          Text(kind, style: TextStyle(fontSize: 11.5, color: scheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

void _markSaved(WidgetRef ref, String itemKey) {
  final notifier = ref.read(savedCoachItemsProvider.notifier);
  notifier.state = {...notifier.state, itemKey};
}

class _SaveButton extends ConsumerWidget {
  final String itemKey;
  final String label;
  final void Function(WidgetRef ref) onSave;
  final String savedMessage;
  final String? savedLabel;

  const _SaveButton({
    required this.itemKey,
    required this.label,
    required this.onSave,
    required this.savedMessage,
    this.savedLabel,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final saved = ref.watch(savedCoachItemsProvider).contains(itemKey);
    if (saved) return _SavedLabel(text: savedLabel);
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () {
        onSave(ref);
        _markSaved(ref, itemKey);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(savedMessage)));
      },
      child: _ButtonLook(label: label),
    );
  }
}

class _ButtonLook extends StatelessWidget {
  final String label;

  const _ButtonLook({required this.label});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.add_circle_outline_rounded, size: 17, color: color),
          const SizedBox(width: 6),
          Flexible(
            child: Text(label, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: color)),
          ),
        ],
      ),
    );
  }
}

class _SavedLabel extends StatelessWidget {
  final String? text;

  const _SavedLabel({this.text});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.check_circle_rounded, size: 17, color: color),
          const SizedBox(width: 6),
          Text(text ?? 'Tersimpan di catatan makan', style: TextStyle(fontSize: 13, color: color)),
        ],
      ),
    );
  }
}

class _NumbersRow extends StatelessWidget {
  final int calories;
  final double protein;
  final int priceRp;

  const _NumbersRow({required this.calories, required this.protein, required this.priceRp});

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        _Chip('$calories kkal', palette.burn),
        _Chip('P ${formatGram(protein)} g', palette.protein),
        _Chip('±${formatRupiah(priceRp)}', Theme.of(context).colorScheme.onSurfaceVariant),
      ],
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;

  const _Chip(this.text, this.color);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
    );
  }
}

class _Panel extends StatelessWidget {
  final Widget child;

  const _Panel({required this.child});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // Material (bukan Container berwarna) supaya ExpansionTile dan InkWell
    // di dalamnya bisa menggambar efek sentuhnya.
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Material(
        color: scheme.surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.6)),
        ),
        child: Padding(padding: const EdgeInsets.fromLTRB(12, 10, 12, 4), child: child),
      ),
    );
  }
}
