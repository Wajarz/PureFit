import 'package:flutter/material.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class WeightScreen extends ConsumerWidget {
  const WeightScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackingState = ref.watch(trackingProvider);

    return Scaffold(
      appBar: AppBar(title: const Text("Timbang & Prediksi")),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 1. Form Input Berat Badan
            _buildWeightInputForm(context, ref),

            const Divider(height: 32),

            // 2. Ringkasan Prediksi
            _buildPredictionSummary(trackingState),

            const Divider(height: 32),

            // 3. Grafik Tren
            _buildWeightGraph(),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const WeightScreen()));
        },
        tooltip: "Catat Berat",
        child: const Icon(Icons.scale),
      ),
    );
  }

  // Fungsi helper menerima context sebagai parameter
  Widget _buildWeightInputForm(BuildContext context, WidgetRef ref) {
    final weightController = TextEditingController();
    final formKey = GlobalKey<FormState>();

    return Form(
      key: formKey,
      child: Column(
        children: [
          const Text("Catat Berat Badan Baru", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
          TextFormField(
            controller: weightController,
            keyboardType: TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: "Berat (kg)",
              border: OutlineInputBorder(),
              hintText: "Misal: 75.5",
            ),
            validator: (value) {
              if (value == null || value.isEmpty) return "Harus diisi";
              if (double.tryParse(value) == null) return "Masukkan angka valid";
              return null;
            },
          ),
          const SizedBox(height: 10),
          ElevatedButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text("Berat berhasil dicatat!"))
                );
                weightController.clear();
              }
            },
            child: const Text("Simpan"),
          ),
        ],
      ),
    );
  }

  Widget _buildPredictionSummary(TrackingState state) {
    final dailyTarget = state.targetCalories.toDouble();
    final dailyIntake = state.consumedCalories.toDouble();
    final dailyDeficit = dailyTarget - dailyIntake;
    final weeklyKgChange = dailyDeficit.abs().toInt() / 7700 * 0.45;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text("Prediksi 4 Minggu ke Depan", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  "Defisit/hari: ${dailyDeficit.toInt()} kcal",
                  style: const TextStyle(fontSize: 16),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.deepOrange.withOpacity(0.1),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    "${dailyDeficit > 0 ? 'Turun' : 'Naik'} ${weeklyKgChange.toStringAsFixed(2)} kg/minggu",
                  style: TextStyle(color: Colors.deepOrange, fontSize: 12),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              "Catat berat badan setiap hari untuk akurasi prediksi yang lebih baik.",
              style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey[600]),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWeightGraph() {
    // Data contoh untuk grafik
    final List<FlSpot> weightSpots = const [
      FlSpot(0, 80),
      FlSpot(7, 79.5),
      FlSpot(14, 79),
      FlSpot(21, 78.5),
      FlSpot(28, 78),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: SizedBox(
          height: 200,
          child: LineChart(
            LineChartData(
              lineBarsData: [
                LineChartBarData(
                  spots: weightSpots,
                  isCurved: true,
                  color: Colors.deepOrange,
                  belowBarData: BarAreaData(show: false),
                ),
              ],
              titlesData: FlTitlesData(
                show: true,
                rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                leftTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    interval: 7,
                    getTitlesWidget: (double value, TitleMeta meta) {
                      final week = value.toInt() ~/ 7 + 1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4.0),
                        child: Text(
                          "Minggu $week",
                          style: const TextStyle(fontSize: 10),
                        ),
                      );
                    },
                  ),
                ),
                topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
              ),
              gridData: FlGridData(show: true),
            ),
          ),
        ),
      ),
    );
  }
}