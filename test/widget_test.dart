import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/core/theme/theme_mode_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/profile/data/profile_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/profile/presentation/profile_screen.dart';
import 'package:purefit/main.dart';

import 'helpers/fakes.dart';

Future<void> _pumpApp(
  WidgetTester tester, {
  required FakeAuthRepository auth,
  ProfileRepository? profiles,
}) async {
  tester.view.physicalSize = const Size(1080, 2340);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(auth),
        profileRepositoryProvider.overrideWithValue(profiles ?? InMemoryProfileRepository()),
      ],
      child: const PureFitApp(),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Belum login: tampil layar masuk dengan email & Google', (tester) async {
    await _pumpApp(tester, auth: FakeAuthRepository());

    expect(find.text('Selamat datang kembali'), findsOneWidget);
    expect(find.text('Masuk'), findsOneWidget);
    expect(find.text('Lanjutkan dengan Google'), findsOneWidget);
    expect(find.text('Daftar gratis'), findsOneWidget);
  });

  testWidgets('Form login memvalidasi input dan menampilkan error', (tester) async {
    final auth = FakeAuthRepository();
    await _pumpApp(tester, auth: auth);

    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Email wajib diisi.'), findsOneWidget);
    expect(auth.signInCalls, 0);

    await tester.enterText(find.byType(TextFormField).at(0), 'rina@contoh.id');
    await tester.enterText(find.byType(TextFormField).at(1), 'salah');
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();
    expect(find.text('Email atau password salah.'), findsOneWidget);
  });

  testWidgets('Login berhasil tanpa profil → masuk ke onboarding quiz', (tester) async {
    final auth = FakeAuthRepository();
    await _pumpApp(tester, auth: auth);

    await tester.enterText(find.byType(TextFormField).at(0), 'rina@contoh.id');
    await tester.enterText(find.byType(TextFormField).at(1), 'benar123');
    await tester.tap(find.text('Masuk'));
    await tester.pumpAndSettle();

    expect(find.text('Hai! Yuk kenalan dulu'), findsOneWidget);

    // Tombol lanjut nonaktif sampai persetujuan data kesehatan dicentang.
    final lanjut = find.widgetWithText(FilledButton, 'Lanjut');
    expect(tester.widget<FilledButton>(lanjut).onPressed, isNull);
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(lanjut).onPressed, isNotNull);

    await tester.tap(lanjut);
    await tester.pumpAndSettle();
    expect(find.text('Siapa nama panggilanmu?'), findsOneWidget);
  });

  testWidgets('Onboarding lengkap → profil tersimpan → Beranda', (tester) async {
    final profiles = InMemoryProfileRepository();
    await _pumpApp(tester, auth: FakeAuthRepository(user: testUser), profiles: profiles);

    Future<void> next() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Lanjut'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await next(); // nama
    await tester.enterText(find.byType(TextField), 'Rina');
    await tester.pumpAndSettle();
    await next(); // gender
    await tester.tap(find.text('Perempuan'));
    await tester.pumpAndSettle();
    await next(); // usia
    await next(); // tinggi & berat
    await next(); // tujuan
    await tester.tap(find.text('Jaga berat'));
    await tester.pumpAndSettle();
    await next(); // aktivitas
    await tester.tap(find.text('Aktif sedang'));
    await tester.pumpAndSettle();
    await next(); // preferensi (opsional)
    await tester.tap(find.text('Halal'));
    await tester.pumpAndSettle();
    await next(); // ringkasan

    expect(find.text('Rencanamu siap, Rina!'), findsOneWidget);
    expect(find.text('Target kalori harian'), findsOneWidget);

    await tester.tap(find.text('Mulai Perjalananku'));
    await tester.pumpAndSettle();

    final saved = await profiles.fetch(testUser.id);
    expect(saved?.onboardingCompleted, isTrue);
    expect(saved?.profile.activityLevel, 'moderately_active');
    expect(saved?.profile.dietPreferences, ['Halal']);
    expect(find.text('Ringkasan Hari Ini'), findsOneWidget);
  });

  testWidgets('Sudah onboarding: Beranda, navigasi, dan logout', (tester) async {
    final auth = FakeAuthRepository(user: testUser);
    final profiles = InMemoryProfileRepository({
      testUser.id: const ProfileRecord(profile: testProfile, onboardingCompleted: true),
    });
    await _pumpApp(tester, auth: auth, profiles: profiles);

    expect(find.text('Ringkasan Hari Ini'), findsOneWidget);
    expect(find.textContaining('Rina!'), findsOneWidget);
    expect(find.text('Makanan'), findsOneWidget);
    expect(find.text('AI Coach'), findsWidgets);

    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();
    final profileList = find
        .descendant(of: find.byType(ProfileScreen), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(find.text('Keluar'), 300, scrollable: profileList);
    await tester.drag(profileList, const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
    await tester.pumpAndSettle();

    expect(find.text('Selamat datang kembali'), findsOneWidget);
  });

  testWidgets('Profil: pilih Gelap langsung berlaku dan diingat', (tester) async {
    FlutterSecureStorage.setMockInitialValues({});
    await _pumpApp(
      tester,
      auth: FakeAuthRepository(user: testUser),
      profiles: InMemoryProfileRepository({
        testUser.id: const ProfileRecord(profile: testProfile, onboardingCompleted: true),
      }),
    );
    Brightness brightness() => Theme.of(tester.element(find.byType(NavigationBar))).brightness;
    expect(brightness(), Brightness.light);

    await tester.tap(find.text('Profil').last);
    await tester.pumpAndSettle();
    final list = find
        .descendant(of: find.byType(ProfileScreen), matching: find.byType(Scrollable))
        .first;
    await tester.scrollUntilVisible(find.text('Gelap'), 300, scrollable: list);
    await tester.drag(list, const Offset(0, -200));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gelap'));
    await tester.pumpAndSettle();

    expect(brightness(), Brightness.dark);
    expect(await ThemeModeNotifier.load(), ThemeMode.dark);

    FlutterSecureStorage.setMockInitialValues({'purefit.theme_mode': 'rusak'});
    expect(await ThemeModeNotifier.load(), ThemeMode.system);
  });

  testWidgets('Mode Demo: tanpa akun → onboarding → Beranda → keluar demo', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);

    // Tanpa override auth: sama seperti app asli saat server tidak tersedia.
    await tester.pumpWidget(const ProviderScope(child: PureFitApp()));
    await tester.pumpAndSettle();

    final demoButton = find.text('Coba Mode Demo (tanpa akun)');
    await tester.ensureVisible(demoButton);
    await tester.tap(demoButton);
    await tester.pumpAndSettle();
    expect(find.text('Hai! Yuk kenalan dulu'), findsOneWidget);

    Future<void> next() async {
      await tester.tap(find.widgetWithText(FilledButton, 'Lanjut'));
      await tester.pumpAndSettle();
    }

    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await next();
    await tester.enterText(find.byType(TextField), 'Budi');
    await tester.pumpAndSettle();
    await next();
    await tester.tap(find.text('Laki-laki'));
    await tester.pumpAndSettle();
    await next();
    await next();
    await next();
    await tester.tap(find.text('Jaga berat'));
    await tester.pumpAndSettle();
    await next();
    await tester.tap(find.text('Aktif ringan'));
    await tester.pumpAndSettle();
    await next();
    await tester.tap(find.widgetWithText(FilledButton, 'Lewati'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mulai Perjalananku'));
    await tester.pumpAndSettle();

    expect(find.text('Ringkasan Hari Ini'), findsOneWidget);
    expect(find.textContaining('Mode Demo'), findsOneWidget);
    expect(find.textContaining('Budi!'), findsOneWidget);

    // Tiap tab terbuka tanpa error (Pindai dilewati: butuh kamera).
    for (final tab in ['Makanan', 'AI Coach', 'Profil', 'Beranda']) {
      await tester.tap(find.descendant(of: find.byType(NavigationBar), matching: find.text(tab)));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: tab);
    }

    await tester.tap(find.widgetWithText(TextButton, 'Keluar'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Keluar'));
    await tester.pumpAndSettle();
    expect(find.text('Selamat datang kembali'), findsOneWidget);
  });
}
