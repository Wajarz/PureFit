import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/workout_tracker/data/workout_repository.dart';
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
}
