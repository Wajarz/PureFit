import 'package:flutter/material.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

class DashboardWidget extends StatelessWidget {
  final TrackingState state;

  const DashboardWidget({
    super.key, 
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Kalori Hari Ini",
                  style: TextStyle(fontSize: 16, color: Colors.grey[600]),
                ),
                Text(
                  "${state.consumedCalories} / ${state.targetCalories} kcal",
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Simple progress bar instead of fl_chart pie chart
            LinearProgressIndicator(
              value: state.targetCalories > 0 
                  ? state.consumedCalories / state.targetCalories 
                  : 0.0,
              minHeight: 10,
              borderRadius: BorderRadius.circular(8),
              backgroundColor: isDark ? Colors.grey[800] : Colors.grey[300],
              valueColor: AlwaysStoppedAnimation<Color>(
                isDark ? Colors.amber : Colors.deepOrange,
              ),
            ),
            const SizedBox(height: 10),

            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                _buildInfoChip('P', state.macrosConsumed['protein']!, Colors.blue),
                _buildInfoChip('K', state.macrosConsumed['carbs']!, Colors.orange),
                _buildInfoChip('L', state.macrosConsumed['fat']!, Colors.brown),
              ],
            ),
            const SizedBox(height: 10),

            Row(
              children: [
                const Text("Air: "),
                Container(
                  height: 8,
                  width: 150,
                  decoration: BoxDecoration(
                    color: Colors.blue[100],
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: state.waterMl / 2500.0,
                    child: Container(
                      color: Colors.blue,
                      width: 100,
                    ),
                  ),
                ),
                Text(
                  "${state.waterMl}ml",
                  style: const TextStyle(fontSize: 12, color: Colors.blue),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoChip(String label, int value, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        "$label: $value",
        style: TextStyle(color: color, fontSize: 12),
      ),
    );
  }
}