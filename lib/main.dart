import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/ai_coach/presentation/ai_coach_screen.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_log_screen.dart';
import 'package:purefit/features/home/presentation/home_screen.dart';
import 'package:purefit/features/meal_plan/presentation/meal_plan_screen.dart';
import 'package:purefit/features/profile/presentation/profile_screen.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_screen.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inisialisasi Supabase. Ganti nilai ini dengan kredensial project milikmu.
  await Supabase.initialize(
    url: 'https://mwhodzwlierppceoilwe.supabase.co',
    publishableKey: 'sb_publishable_xIZtuhaKNoEkhIzd2osghw_cECZkoQY',
  );

  runApp(
    const ProviderScope(
      child: PureFitApp(),
    ),
  );
}

class PureFitApp extends StatelessWidget {
  const PureFitApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'PureFit',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.system,
      home: const HomeScreen(),
      routes: {
        '/food': (_) => const FoodLogScreen(),
        '/workout': (_) => const WorkoutScreen(),
        '/weight': (_) => const WeightScreen(),
        '/ai': (_) => const AiCoachScreen(),
        '/profile': (_) => const ProfileScreen(),
        '/meal-plan': (_) => const MealPlanScreen(),
      },
    );
  }
}
