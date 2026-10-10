import 'package:flutter/material.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_log_screen.dart';
import 'package:purefit/features/calorie_tracker/presentation/widgets/dashboard_widget.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trackingState = ref.watch(trackingProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text("PureFit"),
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            onPressed: () => Navigator.pushNamed(context, '/profile'),
          )
        ],
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              DashboardWidget(state: trackingState),
              const SizedBox(height: 20),
              Center(
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const FoodLogScreen()));
                  },
                  icon: const Icon(Icons.restaurant),
                  label: const Text("Catat Makanan & Air"),
                ),
              ),
              const SizedBox(height: 20),
              const Text(
                "Grafik Progress Mingguan akan muncul di sini menggunakan fl_chart",
                style: TextStyle(fontStyle: FontStyle.italic, color: Colors.grey),
              ),
              const SizedBox(height: 30),
              // Tombol navigasi ke Fitur Berat Badan (Fase 3)
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const WeightScreen()));
                },
                icon: const Icon(Icons.scale),
                label: const Text("Tracking Berat Badan"),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: _buildBottomNav(context),
      floatingActionButton: FloatingActionButton(
        onPressed: () {
          Navigator.push(context, MaterialPageRoute(builder: (_) => const WeightScreen()));
        },
        tooltip: "Catat Berat",
        child: const Icon(Icons.scale),
      ), // Menambahkan FAC untuk akses cepat ke Fase 3
    );
  }

  BottomNavigationBar _buildBottomNav(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: 0,
      onTap: (index) {
        // Placeholder navigation logic
      },
      items: const [
        BottomNavigationBarItem(icon: Icon(Icons.home), label: "Home"),
        BottomNavigationBarItem(icon: Icon(Icons.restaurant_menu), label: "Makanan"),
        BottomNavigationBarItem(icon: Icon(Icons.fitness_center), label: "Olahraga"),
        BottomNavigationBarItem(icon: Icon(Icons.chat), label: "AI Coach"),
        BottomNavigationBarItem(icon: Icon(Icons.person), label: "Profil"),
      ],
    );
  }
}