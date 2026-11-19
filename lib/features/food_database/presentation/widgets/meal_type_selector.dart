import 'package:flutter/material.dart';

/// Waktu makan yang didukung.
class MealType {
  final String key;
  final String label;
  final IconData icon;

  const MealType(this.key, this.label, this.icon);

  static const all = [
    MealType('sarapan', 'Sarapan', Icons.wb_twilight_rounded),
    MealType('makan_siang', 'Makan Siang', Icons.wb_sunny_rounded),
    MealType('makan_malam', 'Makan Malam', Icons.nights_stay_rounded),
    MealType('camilan', 'Camilan', Icons.cookie_rounded),
  ];

  static MealType byKey(String key) =>
      all.firstWhere((meal) => meal.key == key, orElse: () => all.first);

  /// Waktu makan yang paling masuk akal berdasarkan jam sekarang.
  static String suggestedFor(DateTime time) {
    final hour = time.hour;
    if (hour >= 4 && hour < 10) return 'sarapan';
    if (hour >= 10 && hour < 15) return 'makan_siang';
    if (hour >= 17 && hour < 22) return 'makan_malam';
    return 'camilan';
  }
}

/// Pilihan waktu makan berbentuk chip horizontal.
class MealTypeSelector extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;

  const MealTypeSelector({super.key, required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final meal in MealType.all)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                avatar: Icon(meal.icon, size: 18),
                label: Text(meal.label),
                selected: value == meal.key,
                showCheckmark: false,
                onSelected: (_) => onChanged(meal.key),
              ),
            ),
        ],
      ),
    );
  }
}
