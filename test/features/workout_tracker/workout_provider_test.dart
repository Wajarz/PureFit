import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:purefit/features/workout_tracker/data/location_source.dart';
import 'package:purefit/features/workout_tracker/data/workout_repository.dart';
import 'package:purefit/features/workout_tracker/domain/gps_track.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

class _FailingInsert extends InMemoryWorkoutRepository {
  @override
  Future<WorkoutSession> insert(WorkoutSession session) async =>
      throw Exception('offline');
}

class _FailingFetch extends InMemoryWorkoutRepository {
  @override
  Future<List<WorkoutSession>> fetchRecent({int limit = 100}) async =>
      throw Exception('tabel belum ada');
}

WorkoutNotifier _notifier([
  WorkoutRepository? repo,
  double Function()? weight,
]) {
  final n = WorkoutNotifier(repository: repo, weightKg: weight);
  addTearDown(n.dispose);
  return n;
}

Future<bool> _add(WorkoutNotifier n) =>
    n.addManualSession(type: 'gym', minutes: 30, distanceKm: 0, calories: 150);

void main() {
  setUp(() => debugPrint = (String? m, {int? wrapWidth}) {});
  tearDown(() => debugPrint = debugPrintThrottled);

  test('validateWorkout', () {
    expect(validateWorkout(minutes: 0), isNotNull);
    expect(validateWorkout(minutes: 0.5), isNotNull);
    expect(validateWorkout(minutes: 601), isNotNull);
    expect(validateWorkout(minutes: 30), isNull);
    expect(validateWorkout(minutes: 600), isNull);
    expect(validateWorkout(minutes: 60, distanceKm: 301), isNotNull);
    expect(validateWorkout(minutes: 60, distanceKm: 61), isNotNull);
    expect(validateWorkout(minutes: 60, distanceKm: 60), isNull);
    expect(validateWorkout(minutes: 60, calories: 5001), isNotNull);
    expect(validateWorkout(minutes: 60, calories: 0), isNull);
  });

  test('kalori otomatis memakai berat user', () async {
    final n = _notifier(null, () => 100);
    await n.addManualSession(
      type: 'gym',
      minutes: 60,
      distanceKm: 0,
      calories: 0,
    );
    expect(n.state.history.single.calories, closeTo(525, 0.01));
  });

  test('tersimpan ke repository, dimuat ulang, dan bisa dihapus', () async {
    final repo = InMemoryWorkoutRepository();
    final n = _notifier(repo);
    expect(await _add(n), isTrue);
    expect(repo.sessions, hasLength(1));
    expect(n.state.history.single.id.startsWith('local-'), isFalse);

    final other = _notifier(repo);
    await other.load();
    expect(other.state.history, hasLength(1));
    expect(other.state.history.single.calories, 150);

    await other.removeSession(other.state.history.single.id);
    expect(repo.sessions, isEmpty);
    expect(other.state.history, isEmpty);
  });

  test('gagal insert: false, sesi lokal tetap dan dihitung', () async {
    final n = _notifier(_FailingInsert());
    expect(await _add(n), isFalse);
    expect(n.state.history.single.id.startsWith('local-'), isTrue);
    expect(todayBurnedKcal(n.state.history, DateTime.now()), 150);
  });

  test('gagal fetch: load tidak melempar, riwayat memori tetap', () async {
    final n = _notifier(_FailingFetch());
    await _add(n);
    await n.load();
    expect(n.state.history, hasLength(1));
  });

  test(
    'load menggabungkan sesi lokal tertunda dengan baris tersimpan',
    () async {
      final repo = InMemoryWorkoutRepository();
      await repo.insert(
        WorkoutSession(
          id: '',
          type: 'running',
          durationMinutes: 20,
          distanceKm: 3,
          calories: 200,
          date: DateTime.now().subtract(const Duration(days: 1)),
        ),
      );
      final failing = _notifier(_FailingInsert());
      await _add(failing); // lokal-only
      final n = _notifier(repo);
      n.state = n.state.copyWith(history: failing.state.history);
      await n.load();
      expect(n.state.history, hasLength(2));
      expect(n.state.history.map((s) => s.id).toSet(), hasLength(2));
    },
  );

  test('hapus selagi menyimpan: baris di server ikut dihapus', () async {
    final repo = InMemoryWorkoutRepository();
    final n = _notifier(repo);
    final saving = _add(n);
    await n.removeSession(n.state.history.single.id); // masih id local-
    await saving;
    expect(n.state.history, isEmpty);
    expect(repo.sessions, isEmpty);
  });

  group('GPS', () {
    final t0 = DateTime.utc(2026, 1, 1);
    // Titik tiap ~30 m dan 10 detik ke utara.
    TrackPoint pt(int i) => TrackPoint(
      lat: i * 30 / 111194.9,
      lng: 100,
      accuracy: 5,
      time: t0.add(Duration(seconds: i * 10)),
    );
    Future<void> pump() => Future<void>.delayed(Duration.zero);

    test('izin ditolak: pesan dikembalikan dan tidak mulai', () async {
      final src = FakeLocationSource(
        permissionMessage: 'Izin lokasi diperlukan untuk merekam rute.',
      );
      final n = WorkoutNotifier(locationSource: src);
      addTearDown(n.dispose);
      expect(await n.startTracking('running'), src.permissionMessage);
      expect(n.state.isTracking, isFalse);
    });

    test('Mulai ditekan dua kali saat izin diperiksa: Stop menghentikan GPS', () async {
      final src = FakeLocationSource();
      final n = WorkoutNotifier(locationSource: src);
      addTearDown(n.dispose);
      final a = n.startTracking('running');
      final b = n.startTracking('running');
      await a;
      await b;
      n.stopTracking();
      expect(src.controller.hasListener, isFalse);
    });

    test('titik GPS menambah jarak; draf gps; berhenti menjadi no-op', () async {
      final src = FakeLocationSource();
      final n = WorkoutNotifier(locationSource: src);
      addTearDown(n.dispose);
      expect(await n.startTracking('running'), isNull);
      expect(n.state.isTracking, isTrue);
      for (var i = 0; i <= 40; i++) {
        src.controller.add(pt(i));
      }
      await pump();
      expect(n.state.distance, closeTo(1.2, 0.01));

      final draft = n.stopTracking();
      expect(draft.source, 'gps');
      expect(draft.distanceKm, closeTo(1.2, 0.01));
      expect(draft.route, isNotEmpty);
      expect(draft.splitSeconds, hasLength(1));

      src.controller.add(pt(60));
      await pump();
      expect(n.state.distance, closeTo(1.2, 0.01));
    });

    group('pesan GPS', () {
      Future<(WorkoutNotifier, FakeLocationSource)> started(String type) async {
        final src = FakeLocationSource();
        final n = WorkoutNotifier(locationSource: src);
        addTearDown(n.dispose);
        await n.startTracking(type);
        return (n, src);
      }

      test('pengawas sinyal: menunggu, hilang saat ada titik, muncul lagi', () async {
        final (n, src) = await started('running');
        n.checkGpsSignal(DateTime.now().add(const Duration(seconds: 21)));
        expect(n.state.gpsMessage, contains('Menunggu sinyal GPS'));

        src.controller.add(pt(0));
        await pump();
        expect(n.state.gpsMessage, isNull);

        n.checkGpsSignal(DateTime.now().add(const Duration(seconds: 31)));
        expect(n.state.gpsMessage, contains('Menunggu sinyal GPS'));
        n.stopTracking();
        expect(n.state.gpsMessage, isNull);
      });

      test('error aliran GPS menjadi pesan', () async {
        final (n, src) = await started('running');
        src.controller.addError(const LocationServiceDisabledException());
        await pump();
        expect(n.state.gpsMessage, contains('Lokasi HP mati'));
      });

      test('jenis non-GPS tidak pernah dapat pesan', () async {
        final (n, _) = await started('gym');
        n.checkGpsSignal(DateTime.now().add(const Duration(minutes: 5)));
        expect(n.state.gpsMessage, isNull);
      });
    });

    test('jenis non-GPS tetap demo', () async {
      final n = WorkoutNotifier(locationSource: FakeLocationSource());
      addTearDown(n.dispose);
      await n.startTracking('gym');
      expect(n.stopTracking().source, 'demo');
    });
  });
}
