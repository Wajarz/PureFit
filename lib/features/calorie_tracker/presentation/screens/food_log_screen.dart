import 'package:flutter/material.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class FoodLogScreen extends ConsumerWidget {
  const FoodLogScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text("Catat Makanan")),
      body: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            _QuickAddSection(
              onAdd: (calories, protein, carbs, fat) {
                ref.read(trackingProvider.notifier).addFoodLog(calories, 'sarapan', protein: protein, carbs: carbs, fat: fat);
              },
            ),
            const Divider(),
            ListTile(
              title: const Text("Minum Air"),
              trailing: DropdownButton<int>(
                value: 250,
                items: [250, 500, 750, 1000].map((ml) => DropdownMenuItem(value: ml, child: Text("$ml ml"))).toList(),
                onChanged: (value) {
                  ref.read(trackingProvider.notifier).addWater(value!);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickAddSection extends StatelessWidget {
  final Function(int, int, int, int) onAdd;
  const _QuickAddSection({required this.onAdd});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _QuickButton(label: "Sarapan", calories: 500, protein: 20, carbs: 50, fat: 20, onAdd: onAdd),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _QuickButton(label: "Siang", calories: 700, protein: 30, carbs: 80, fat: 25, onAdd: onAdd),
        ),
      ],
    );
  }
}

class _QuickButton extends StatelessWidget {
  final String label;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final Function(int, int, int, int) onAdd;
  const _QuickButton({
    required this.label,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return ElevatedButton(
      onPressed: () => onAdd(calories, protein, carbs, fat),
      style: ElevatedButton.styleFrom(
        backgroundColor: color,
        foregroundColor: Colors.white,
        padding: const EdgeInsets.all(8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      ),
      child: Text(label),
    );
  }
}