import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/meal_plan/data/indonesian_meals.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';

class MealPlanScreen extends ConsumerStatefulWidget {
  const MealPlanScreen({super.key});

  @override
  ConsumerState<MealPlanScreen> createState() => _MealPlanScreenState();
}

class _MealPlanScreenState extends ConsumerState<MealPlanScreen> {
  static const _mealOrder = ['sarapan', 'makan_siang', 'makan_malam', 'camilan'];

  final Map<String, MealIdea> _plan = {};
  int _seed = 0;
  int _target = 2000;

  @override
  void initState() {
    super.initState();
    _buildPlan();
  }

  void _buildPlan() {
    final target = ref.read(userProfileProvider).dailyCalorieTarget;
    final random = Random(_seed);
    final plan = <String, MealIdea>{};
    for (final type in _mealOrder) {
      final options =
          indonesianMeals.where((meal) => meal.mealType == type).toList();
      if (options.isEmpty) continue;
      plan[type] = options[random.nextInt(options.length)];
    }
    _plan
      ..clear()
      ..addAll(plan);
    _target = target;
  }

  void _shuffle() {
    setState(() {
      _seed++;
      _buildPlan();
    });
  }

  int get _totalCalories =>
      _plan.values.fold(0, (total, meal) => total + meal.calories);

  void _addToLog() {
    final notifier = ref.read(trackingProvider.notifier);
    for (final meal in _plan.values) {
      notifier.addFoodLog(
        name: meal.name,
        calories: meal.calories,
        mealType: meal.mealType,
        protein: meal.protein,
        carbs: meal.carbs,
        fat: meal.fat,
        source: 'meal_plan',
      );
    }
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Menu hari ini berhasil ditambahkan ke catatan.')),
    );
  }

  void _showShoppingList() {
    final ingredients = <String>{};
    for (final meal in _plan.values) {
      ingredients.addAll(meal.ingredients);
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
                const Text(
                  'Daftar Belanja',
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w500),
                ),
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
    final total = _totalCalories;
    final rawProgress = _target <= 0 ? 0.0 : total / _target;
    final progress = rawProgress < 0
        ? 0.0
        : (rawProgress > 1 ? 1.0 : rawProgress);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Rekomendasi Menu'),
        actions: [
          IconButton(
            onPressed: _shuffle,
            tooltip: 'Ganti menu',
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
        children: [
          Card(
          color: Theme.of(context).colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.restaurant_menu,
                          color: Theme.of(context).colorScheme.primary),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Menu Seimbang Hari Ini',
                          style: TextStyle(
                              fontSize: 17, fontWeight: FontWeight.w500),
                        ),
                      ),
                      Text(
                        '$total kcal',
                        style: TextStyle(
                          fontWeight: FontWeight.w500,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 10,
                      backgroundColor: Theme.of(context)
                          .colorScheme
                          .primary
                          .withValues(alpha: 0.10),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Target harian $_target kcal. Menu ini bisa disesuaikan dengan budget dan selera.',
                    style: TextStyle(
                      fontSize: 12,
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          ..._mealOrder.map((type) {
            final meal = _plan[type];
            if (meal == null) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: _MealCard(meal: meal),
            );
          }),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _addToLog,
            icon: const Icon(Icons.playlist_add_check),
            label: const Text('Tambahkan Semua ke Catatan'),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: _showShoppingList,
            icon: const Icon(Icons.shopping_basket_outlined),
            label: const Text('Lihat Daftar Belanja'),
          ),
          const SizedBox(height: 16),
          Text(
            'Menu ini adalah contoh, bukan resep medis. Sesuaikan porsi dengan kebutuhan dan kondisi tubuhmu.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _MealCard extends StatelessWidget {
  final MealIdea meal;

  const _MealCard({required this.meal});

  String get _label {
    switch (meal.mealType) {
      case 'sarapan':
        return 'Sarapan';
      case 'makan_siang':
        return 'Makan Siang';
      case 'makan_malam':
        return 'Makan Malam';
      default:
        return 'Camilan';
    }
  }

  IconData get _icon {
    switch (meal.mealType) {
      case 'sarapan':
        return Icons.wb_sunny_outlined;
      case 'makan_siang':
        return Icons.lunch_dining_outlined;
      case 'makan_malam':
        return Icons.nightlight_outlined;
      default:
        return Icons.apple_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: scheme.primaryContainer,
                  child: Icon(_icon, color: scheme.primary),
                ),
                const SizedBox(width: 12),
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
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w500),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Text(
                  '${meal.calories} kcal',
                  style: const TextStyle(fontWeight: FontWeight.w500),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              meal.description,
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _MacroChip(label: 'P ${meal.protein}g', color: context.palette.protein),
                _MacroChip(label: 'K ${meal.carbs}g', color: context.palette.carbs),
                _MacroChip(label: 'L ${meal.fat}g', color: context.palette.fat),
              ],
            ),
          ],
        ),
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
        style: TextStyle(
            fontSize: 11, color: color, fontWeight: FontWeight.w500),
      ),
    );
  }
}
