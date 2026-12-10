import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/food_photo.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/meal_plan/data/indonesian_meals.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';

class MealPlanScreen extends ConsumerStatefulWidget {
  const MealPlanScreen({super.key});

  @override
  ConsumerState<MealPlanScreen> createState() => _MealPlanScreenState();
}

class _MealPlanScreenState extends ConsumerState<MealPlanScreen> {
  int _seed = mealSeedFor(DateTime.now());

  void _shuffle() => setState(() => _seed++);

  void _addToLog(MealPlan plan) {
    final notifier = ref.read(trackingProvider.notifier);
    for (final item in plan.items) {
      notifier.addFoodLog(
        name: item.portion == 1
            ? item.meal.name
            : '${item.meal.name} (${portionLabel(item.portion)})',
        calories: item.calories,
        mealType: item.meal.mealType,
        protein: item.protein,
        carbs: item.carbs,
        fat: item.fat,
        source: 'meal_plan',
      );
    }
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Menu hari ini berhasil ditambahkan ke catatan.')));
  }

  void _showShoppingList(MealPlan plan) {
    final ingredients = <String>{};
    for (final item in plan.items) {
      ingredients.addAll(item.meal.ingredients);
    }
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Daftar Belanja', style: Theme.of(context).textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(
                  'Berdasarkan menu yang dipilih hari ini.',
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: ingredients
                        .map(
                          (item) => ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: const Icon(Icons.check_circle_outline),
                            title: Text(item),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(userProfileProvider);
    final plan = mealPlanFor(_seed, profile);
    final total = plan.totalCalories;
    final target = profile.dailyCalorieTarget;
    final restrictions = [...profile.allergies, ...profile.dietPreferences];
    final rawProgress = target <= 0 ? 0.0 : total / target;
    final progress = rawProgress < 0 ? 0.0 : (rawProgress > 1 ? 1.0 : rawProgress);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rekomendasi Menu'),
        actions: [
          IconButton(onPressed: _shuffle, tooltip: 'Ganti menu', icon: const Icon(Icons.refresh)),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          TileTheme.hero(
            context,
            Builder(
              builder: (context) => Card(
                color: Theme.of(context).colorScheme.primaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.restaurant_menu, color: Theme.of(context).colorScheme.primary),
                          const SizedBox(width: 8),
                          const Expanded(
                            child: Text(
                              'Menu Seimbang Hari Ini',
                              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w500),
                            ),
                          ),
                          if (!plan.belowMinimum)
                            Text(
                              '${formatThousands(total)} kkal',
                              style: TextStyle(
                                fontWeight: FontWeight.w500,
                                color: Theme.of(context).colorScheme.primary,
                              ),
                            ),
                        ],
                      ),
                      if (plan.belowMinimum)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Text(
                            'Alergi dan preferensimu menyisakan terlalu sedikit menu di daftar kami untuk satu hari yang cukup. Tambahkan makanan lain yang aman untukmu, dan pertimbangkan berkonsultasi dengan ahli gizi.',
                            style: TextStyle(
                              fontSize: 13,
                              color: Theme.of(context).colorScheme.onSurface,
                            ),
                          ),
                        )
                      else ...[
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: LinearProgressIndicator(
                            value: progress,
                            minHeight: 10,
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primary.withValues(alpha: 0.10),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Target harian ${formatThousands(target)} kkal. Porsi sudah disesuaikan dengan targetmu.',
                          style: TextStyle(
                            fontSize: 12,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (total < target * 0.9)
                          Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'Menu ini masih di bawah targetmu. Tambah porsi nasi atau camilan.',
                              style: TextStyle(
                                fontSize: 12,
                                color: Theme.of(context).colorScheme.onSurface,
                              ),
                            ),
                          ),
                      ],
                      if (restrictions.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 6),
                          child: Text(
                            'Sudah disesuaikan dengan alergi dan preferensimu: ${restrictions.join(', ')}.',
                            style: TextStyle(
                              fontSize: 12,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          ...plan.items.map(
            (item) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _MealCard(item: item),
            ),
          ),
          ...plan.missingTypes.map(
            (type) => Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Text(
                    'Belum ada menu ${_typeLabel(type).toLowerCase()} yang cocok dengan alergi dan preferensimu.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (!plan.belowMinimum && plan.items.isNotEmpty) ...[
            FilledButton.icon(
              onPressed: () => _addToLog(plan),
              icon: const Icon(Icons.playlist_add_check),
              label: const Text('Tambahkan Semua ke Catatan'),
            ),
            const SizedBox(height: 10),
          ],
          OutlinedButton.icon(
            onPressed: plan.items.isEmpty ? null : () => _showShoppingList(plan),
            icon: const Icon(Icons.shopping_basket_outlined),
            label: const Text('Lihat Daftar Belanja'),
          ),
          const SizedBox(height: 16),
          Text(
            'Menu ini adalah contoh, bukan resep medis. Sesuaikan porsi dengan kebutuhan dan kondisi tubuhmu.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

String _typeLabel(String type) => switch (type) {
  'sarapan' => 'Sarapan',
  'makan_siang' => 'Makan Siang',
  'makan_malam' => 'Makan Malam',
  _ => 'Camilan',
};

class _MealCard extends StatelessWidget {
  final PlannedMeal item;

  const _MealCard({required this.item});

  MealIdea get meal => item.meal;
  String get _label => _typeLabel(meal.mealType);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final photo = menuPhoto(meal.name);
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (photo != null) FoodPhoto(asset: photo, height: 168),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _label,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                              color: scheme.primary,
                            ),
                          ),
                          Text(
                            meal.name,
                            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      '${item.portion == 1 ? '' : '${portionLabel(item.portion)} · '}${formatThousands(item.calories)} kkal',
                      style: const TextStyle(fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  meal.description,
                  style: TextStyle(fontSize: 12, color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _MacroChip(label: 'P ${item.protein}g', color: context.palette.protein),
                    _MacroChip(label: 'K ${item.carbs}g', color: context.palette.carbs),
                    _MacroChip(label: 'L ${item.fat}g', color: context.palette.fat),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MacroChip extends StatelessWidget {
  final String label;
  final Color color;

  const _MacroChip({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 11, color: color, fontWeight: FontWeight.w500),
      ),
    );
  }
}
