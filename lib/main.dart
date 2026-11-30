import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/config/app_config.dart';
import 'package:purefit/core/supabase/secure_session_storage.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/features/ai_coach/presentation/ai_coach_screen.dart';
import 'package:purefit/features/auth/presentation/auth_gate.dart';
import 'package:purefit/features/calorie_tracker/presentation/screens/food_log_screen.dart';
import 'package:purefit/features/meal_plan/presentation/meal_plan_screen.dart';
import 'package:purefit/features/profile/presentation/profile_screen.dart';
import 'package:purefit/features/weight_prediction/presentation/weight_screen.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  _registerLicenses();

  try {
    await Supabase.initialize(
      url: AppConfig.supabaseUrl,
      publishableKey: AppConfig.supabasePublishableKey,
      authOptions: FlutterAuthClientOptions(
        // Web memakai penyimpanan bawaan browser.
        localStorage: kIsWeb ? null : SecureSessionStorage(),
        pkceAsyncStorage: kIsWeb ? null : SecurePkceStorage(),
      ),
    );
    AppConfig.supabaseReady = true;
  } catch (error) {
    debugPrint('Supabase gagal diinisialisasi: $error');
  }

  runApp(const ProviderScope(child: PureFitApp()));
}

/// Lisensi model pemindai makanan & datasetnya (Apache-2.0 / MIT / CC BY 4.0) font Rubik (OFL 1.1),
/// dan foto makanan (CC0 / CC BY) tampil di halaman lisensi aplikasi (Profil → Tentang → Lihat lisensi).
void _registerLicenses() {
  LicenseRegistry.addLicense(() async* {
    final text = await rootBundle.loadString('assets/models/THIRD_PARTY_NOTICES.txt');
    yield LicenseEntryWithLineBreaks(const ['Model pemindai makanan PureFit (RF-DETR-Seg)'], text);
    final font = await rootBundle.loadString('assets/fonts/OFL.txt');
    yield LicenseEntryWithLineBreaks(const ['Rubik'], font);
    final photos = await rootBundle.loadString('assets/images/CREDITS.txt');
    yield LicenseEntryWithLineBreaks(const ['Foto makanan'], photos);
  });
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
      home: const AuthGate(),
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
