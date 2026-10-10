import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/home/presentation/home_screen.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() async {
  // Inisialisasi Supabase
  // Ganti URL dan anonKey dengan project Supabase Anda yang sudah dibuat di Fase 0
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
      theme: ThemeData(
        brightness: Brightness.light,
        useMaterial3: true,
        colorScheme: const ColorScheme.light(
          primary: Colors.deepOrange,
          secondary: Colors.amber,
          surface: Colors.white,
          onSurface: Colors.black87,
        ),
      ),
      darkTheme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        colorScheme: const ColorScheme.dark(
          primary: Colors.amber,
          secondary: Colors.deepOrange,
          surface: Colors.black87,
          onSurface: Colors.white,
        ),
      ),
      // Halaman awal langsung ke HomeScreen (Fase 2)
      // Anda bisa mengganti dengan OnboardingScreen jika belum login
      home: const HomeScreen(),
      // home: const AuthScreen(), // Alternatif untuk Fase 1
      themeMode: ThemeMode.system, // Mengikuti setting sistem (light/dark mode)
    );
  }
}