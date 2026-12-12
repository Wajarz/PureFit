import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/workout_tracker/data/location_source.dart';
import 'package:purefit/features/workout_tracker/data/workout_repository.dart';
import 'package:purefit/features/workout_tracker/domain/gps_track.dart';
import 'package:purefit/features/workout_tracker/domain/workout_log.dart';

class WorkoutSession {
  final String id;
  final String type;
  final double durationMinutes;
  final double distanceKm;
  final double calories;
  final DateTime date;
  final String source;
  // Data GPS (null untuk sesi manual/demo); dipakai layar detail nanti.
  final List<List<double>>? route;
  final double? elevationGainM;
  final List<int>? splitSeconds;

  const WorkoutSession({
    required this.id,
    required this.type,
    required this.durationMinutes,
    required this.distanceKm,
    required this.calories,
    required this.date,
    this.source = 'manual',
    this.route,
    this.elevationGainM,
    this.splitSeconds,
  });
}

class WorkoutState {
  final String activityType;
  final bool isTracking;
  final double duration;
  final double distance;
  final double caloriesBurned;
  final double elevationGainM;
  final DateTime startTime;
  final List<WorkoutSession> history;
  // Masalah GPS yang perlu dilihat user saat merekam; null bila normal.
  final String? gpsMessage;

  const WorkoutState({
    this.activityType = 'running',
    this.isTracking = false,
    this.duration = 0,
    this.distance = 0,
    this.caloriesBurned = 0,
    this.elevationGainM = 0,
    required this.startTime,
    this.history = const [],
    this.gpsMessage,
  });

  /// Riwayat dalam bentuk yang dibaca check-in, XP, badge, dan AI Coach.
  List<WorkoutLog> get logs => [for (final s in history) _asLog(s)];

  WorkoutWeekSummary weekSummary(DateTime now) => WorkoutWeekSummary.of(logs, now);

  WorkoutState copyWith({
    String? activityType,
    bool? isTracking,
    double? duration,
    double? distance,
    double? caloriesBurned,
    double? elevationGainM,
    DateTime? startTime,
    List<WorkoutSession>? history,
    String? gpsMessage,
    bool clearGpsMessage = false,
  }) {
    return WorkoutState(
      activityType: activityType ?? this.activityType,
      isTracking: isTracking ?? this.isTracking,
      duration: duration ?? this.duration,
      distance: distance ?? this.distance,
      caloriesBurned: caloriesBurned ?? this.caloriesBurned,
      elevationGainM: elevationGainM ?? this.elevationGainM,
      startTime: startTime ?? this.startTime,
      history: history ?? this.history,
      gpsMessage: clearGpsMessage ? null : (gpsMessage ?? this.gpsMessage),
    );
  }
}

/// Kalori terbakar hari ini (hari kalender lokal) dari sesi yang sudah tersimpan.
// Jenis sesi aplikasi <-> aktivitas MET milik check-in dan AI Coach.
const _activityByType = {
  'running': 'jogging',
  'walking': 'jalan_cepat',
  'cycling': 'bersepeda_santai',
  'yoga': 'yoga',
  'swimming': 'renang',
  'gym': 'angkat_beban',
};

// shortcut: senam, lompat tali dan "lainnya" tersimpan sebagai Gym; tambah jenis
// sesi baru (dan labelnya) kalau pengguna perlu membedakannya di riwayat.
String _typeForActivity(String id) => switch (id) {
      'jalan_santai' || 'jalan_cepat' => 'walking',
      'jogging' => 'running',
      'bersepeda_santai' || 'bersepeda' => 'cycling',
      'yoga' => 'yoga',
      'renang' => 'swimming',
      _ => 'gym',
    };

WorkoutLog _asLog(WorkoutSession s) {
  final activity = activityById(_activityByType[s.type] ?? 'lainnya');
  return WorkoutLog(
    id: s.id,
    activityId: activity.id,
    activityName: activity.name,
    minutes: s.durationMinutes.round(),
    distanceKm: s.distanceKm > 0 ? s.distanceKm : null,
    calories: s.calories.round(),
    loggedAt: s.date,
  );
}

int todayBurnedKcal(List<WorkoutSession> history, DateTime now) {
  var total = 0.0;
  for (final s in history) {
    if (s.date.year == now.year &&
        s.date.month == now.month &&
        s.date.day == now.day) {
      total += s.calories;
    }
  }
  return total.round();
}

/// Validasi bersama form manual dan dialog Stop; batasnya sama dengan tabel workouts.
String? validateWorkout({
  required double minutes,
  double distanceKm = 0,
  double calories = 0,
}) {
  if (minutes < 1) return 'Durasi minimal 1 menit.';
  if (minutes > 600) return 'Durasi maksimal 600 menit (10 jam).';
  if (distanceKm < 0 || distanceKm > 300) {
    return 'Jarak harus antara 0 dan 300 km.';
  }
  if (distanceKm / (minutes / 60) > 60) {
    return 'Jarak tidak masuk akal untuk durasi ini (lebih dari 60 km/jam).';
  }
  if (calories < 0 || calories > 5000) {
    return 'Kalori harus antara 0 dan 5000 kkal (kosongkan untuk dihitung otomatis).';
  }
  return null;
}

final workoutRepositoryProvider = Provider<WorkoutRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseWorkoutRepository(client, userId);
});

final workoutProvider = StateNotifierProvider<WorkoutNotifier, WorkoutState>((
  ref,
) {
  // Reset saat ganti user, seperti trackingProvider.
  ref.watch(currentUserIdProvider);
  final notifier = WorkoutNotifier(
    repository: ref.watch(workoutRepositoryProvider),
    weightKg: () => ref.read(userProfileProvider).currentWeightKg,
    locationSource: ref.watch(locationSourceProvider),
  );
  notifier.load();
  return notifier;
});

class WorkoutNotifier extends StateNotifier<WorkoutState> {
  final WorkoutRepository? _repository;
  final double Function()? _weightKg;
  final LocationSource? _locationSource;

  WorkoutNotifier({
    this._repository,
    this._weightKg,
    this._locationSource,
  }) : super(WorkoutState(startTime: DateTime.now()));

  Timer? _timer;
  StreamSubscription<TrackPoint>? _sub;
  GpsTrack? _track;
  DateTime? _lastFixAt;

  static const _gpsTypes = {'running', 'walking', 'cycling'};

  /// Titik GPS sesi berjalan; kosong bila tidak merekam GPS.
  List<TrackPoint> get livePoints => _track?.points ?? const [];

  Future<void> load() async {
    final repository = _repository;
    if (repository == null) return;
    try {
      final saved = await repository.fetchRecent();
      if (!mounted) return;
      // Pertahankan sesi lokal yang belum selesai tersimpan.
      final pending = state.history.where((s) => s.id.startsWith('local-'));
      state = state.copyWith(
        history: [...saved, ...pending]
          ..sort((a, b) => a.date.compareTo(b.date)),
      );
    } catch (error) {
      // Tabel belum tentu ada; riwayat di memori tetap dipakai.
      debugPrint('Gagal memuat riwayat olahraga: $error');
    }
  }

  void setActivityType(String type) {
    if (state.isTracking) return;
    state = state.copyWith(activityType: type);
  }

  /// Mengembalikan pesan error (izin/GPS) bila gagal mulai, null bila berjalan.
  Future<String?> startTracking(String type) async {
    if (state.isTracking) return null;
    _timer?.cancel();
    // Kosongkan sebelum await, supaya panggilan kedua tidak menimpa sesi baru.
    final oldSub = _sub;
    _sub = null;
    _track = null;
    _lastFixAt = null;
    await oldSub?.cancel();
    final source = _locationSource;
    final useGps = source != null && _gpsTypes.contains(type);
    if (useGps) {
      final message = await source.ensurePermission();
      if (message != null) return message;
    }
    // Mulai ditekan lagi selama menunggu: sesi pertama sudah jalan.
    if (!mounted || state.isTracking) return null;
    final now = DateTime.now();
    state = state.copyWith(
      activityType: type,
      isTracking: true,
      startTime: now,
      duration: 0,
      distance: 0,
      caloriesBurned: 0,
      elevationGainM: 0,
      clearGpsMessage: true,
    );

    if (useGps) {
      final track = _track = GpsTrack(type);
      _sub = source.positions().listen((p) {
        track.add(p);
        _lastFixAt = DateTime.now();
        state = state.copyWith(
          distance: track.distanceMeters / 1000,
          elevationGainM: track.elevationGainMeters,
          clearGpsMessage: true,
        );
      }, onError: (Object e) {
        debugPrint('Error GPS: $e');
        state = state.copyWith(gpsMessage: gpsErrorMessage(e));
      });
    }

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (useGps) checkGpsSignal(DateTime.now());
      final minutes = DateTime.now().difference(state.startTime).inSeconds / 60;
      state = state.copyWith(
        duration: minutes,
        // Jarak GPS hanya berubah dari titik lokasi, bukan timer.
        distance: useGps ? null : _estimateDistance(minutes, state.activityType),
        caloriesBurned: _calculateCalories(minutes, state.activityType),
      );
    });
    return null;
  }

  /// Pengawas sinyal GPS: bila belum ada titik 20 dtk setelah mulai, atau
  /// titik terakhir sudah 30 dtk lalu, user diberi tahu (kecuali sudah ada pesan).
  @visibleForTesting
  void checkGpsSignal(DateTime now) {
    if (_track == null || !state.isTracking || state.gpsMessage != null) return;
    final last = _lastFixAt;
    final stale = last == null
        ? now.difference(state.startTime) >= const Duration(seconds: 20)
        : now.difference(last) >= const Duration(seconds: 30);
    if (stale) {
      state = state.copyWith(
        gpsMessage:
            'Menunggu sinyal GPS... Pastikan lokasi HP aktif dan coba di luar ruangan.',
      );
    }
  }

  /// Menghentikan timer dan mengembalikan draf; belum masuk riwayat sampai user menyimpan.
  WorkoutSession stopTracking() {
    _timer?.cancel();
    _timer = null;
    _sub?.cancel();
    _sub = null;
    final track = _track;
    _track = null;
    _lastFixAt = null;
    final minutes = DateTime.now().difference(state.startTime).inSeconds / 60;
    final distance = track != null
        ? track.distanceMeters / 1000
        : _estimateDistance(minutes, state.activityType);
    final calories = _calculateCalories(minutes, state.activityType);
    state = state.copyWith(
      isTracking: false,
      duration: minutes,
      distance: distance,
      caloriesBurned: calories,
      clearGpsMessage: true,
    );
    return WorkoutSession(
      id: '',
      type: state.activityType,
      durationMinutes: minutes,
      distanceKm: distance,
      calories: calories,
      date: DateTime.now(),
      source: track != null ? 'gps' : 'demo',
      route: track?.simplifiedRoute(),
      elevationGainM: track?.elevationGainMeters,
      splitSeconds: track?.splitSeconds,
    );
  }

  Future<bool> saveSession(WorkoutSession draft) => _add(draft);

  /// Latihan dari kartu AI Coach: kalori dan durasi mengikuti kartunya.
  Future<bool> add(WorkoutLog log) => _add(
        WorkoutSession(
          id: '',
          type: _typeForActivity(log.activityId),
          durationMinutes: log.minutes.toDouble(),
          distanceKm: log.distanceKm ?? 0,
          calories: log.calories.toDouble(),
          date: log.loggedAt,
        ),
      );

  Future<bool> addManualSession({
    required String type,
    required double minutes,
    required double distanceKm,
    required double calories,
  }) {
    return _add(
      WorkoutSession(
        id: '',
        type: type,
        durationMinutes: minutes,
        distanceKm: distanceKm,
        calories: calories > 0 ? calories : _calculateCalories(minutes, type),
        date: DateTime.now(),
      ),
    );
  }

  /// Tampil di riwayat seketika; simpan ke server menyusul.
  Future<bool> _add(WorkoutSession session) async {
    final local = WorkoutSession(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}',
      type: session.type,
      durationMinutes: session.durationMinutes,
      distanceKm: session.distanceKm,
      calories: session.calories,
      date: session.date,
      source: session.source,
      route: session.route,
      elevationGainM: session.elevationGainM,
      splitSeconds: session.splitSeconds,
    );
    state = state.copyWith(history: [...state.history, local]);

    final repository = _repository;
    if (repository == null) return true;
    try {
      final saved = await repository.insert(local);
      if (!mounted) return true;
      // Dihapus user selagi menyimpan: hapus juga di server.
      if (!state.history.any((s) => s.id == local.id)) {
        await repository.delete(saved.id);
        return true;
      }
      state = state.copyWith(
        history: [for (final s in state.history) s.id == local.id ? saved : s],
      );
      return true;
    } catch (error) {
      debugPrint('Gagal menyimpan olahraga: $error');
      return false;
    }
  }

  Future<void> removeSession(String id) async {
    state = state.copyWith(
      history: state.history.where((s) => s.id != id).toList(),
    );
    final repository = _repository;
    if (repository == null || id.startsWith('local-')) return;
    try {
      await repository.delete(id);
    } catch (error) {
      debugPrint('Gagal menghapus olahraga: $error');
    }
  }

  void resetSummary() {
    _timer?.cancel();
    _timer = null;
    _sub?.cancel();
    _sub = null;
    _track = null;
    _lastFixAt = null;
    state = WorkoutState(
      activityType: state.activityType,
      startTime: DateTime.now(),
      history: state.history,
    );
  }

  double _estimateDistance(double minutes, String type) {
    final speeds = {
      'running': 8.0,
      'walking': 4.5,
      'cycling': 16.0,
      'gym': 0.0,
      'yoga': 0.0,
      'swimming': 0.0,
    };
    final speed = speeds[type] ?? 4.5;
    return speed * minutes / 60;
  }

  double _calculateCalories(double minutes, String type) {
    final metValues = {
      'running': 8.0,
      'walking': 3.5,
      'cycling': 6.0,
      'gym': 5.0,
      'yoga': 2.5,
      'swimming': 6.0,
    };
    final met = metValues[type] ?? 3.5;
    // kcal = MET * berat_kg * 0.0175 * menit
    return met * (_weightKg?.call() ?? 70) * 0.0175 * minutes;
  }

  @override
  void dispose() {
    _timer?.cancel();
    _sub?.cancel();
    super.dispose();
  }
}
