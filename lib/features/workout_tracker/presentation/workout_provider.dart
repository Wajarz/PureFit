import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';

class WorkoutSession {
  final String id;
  final String type;
  final double durationMinutes;
  final double distanceKm;
  final double calories;
  final DateTime date;

  const WorkoutSession({
    required this.id,
    required this.type,
    required this.durationMinutes,
    required this.distanceKm,
    required this.calories,
    required this.date,
  });
}

class WorkoutState {
  final String activityType;
  final bool isTracking;
  final double duration;
  final double distance;
  final double caloriesBurned;
  final DateTime startTime;
  final List<WorkoutSession> history;

  const WorkoutState({
    this.activityType = 'running',
    this.isTracking = false,
    this.duration = 0,
    this.distance = 0,
    this.caloriesBurned = 0,
    required this.startTime,
    this.history = const [],
  });

  WorkoutState copyWith({
    String? activityType,
    bool? isTracking,
    double? duration,
    double? distance,
    double? caloriesBurned,
    DateTime? startTime,
    List<WorkoutSession>? history,
  }) {
    return WorkoutState(
      activityType: activityType ?? this.activityType,
      isTracking: isTracking ?? this.isTracking,
      duration: duration ?? this.duration,
      distance: distance ?? this.distance,
      caloriesBurned: caloriesBurned ?? this.caloriesBurned,
      startTime: startTime ?? this.startTime,
      history: history ?? this.history,
    );
  }
}

/// Kalori terbakar hari ini (hari kalender lokal) dari sesi yang sudah tersimpan.
int todayBurnedKcal(List<WorkoutSession> history, DateTime now) {
  var total = 0.0;
  for (final s in history) {
    if (s.date.year == now.year && s.date.month == now.month && s.date.day == now.day) {
      total += s.calories;
    }
  }
  return total.round();
}

final workoutProvider =
    StateNotifierProvider<WorkoutNotifier, WorkoutState>((ref) {
  // Reset saat ganti user, seperti trackingProvider.
  ref.watch(currentUserIdProvider);
  return WorkoutNotifier();
});

class WorkoutNotifier extends StateNotifier<WorkoutState> {
  WorkoutNotifier() : super(WorkoutState(startTime: DateTime.now()));

  Timer? _timer;

  void setActivityType(String type) {
    if (state.isTracking) return;
    state = state.copyWith(activityType: type);
  }

  void startTracking(String type) {
    _timer?.cancel();
    final now = DateTime.now();
    state = state.copyWith(
      activityType: type,
      isTracking: true,
      startTime: now,
      duration: 0,
      distance: 0,
      caloriesBurned: 0,
    );

    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final minutes =
          DateTime.now().difference(state.startTime).inSeconds / 60;
      state = state.copyWith(
        duration: minutes,
        distance: _estimateDistance(minutes, state.activityType),
        caloriesBurned: _calculateCalories(minutes, state.activityType),
      );
    });
  }

  void stopTracking() {
    _timer?.cancel();
    _timer = null;
    final minutes = DateTime.now().difference(state.startTime).inSeconds / 60;
    final distance = _estimateDistance(minutes, state.activityType);
    final calories = _calculateCalories(minutes, state.activityType);
    final session = WorkoutSession(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: state.activityType,
      durationMinutes: minutes,
      distanceKm: distance,
      calories: calories,
      date: DateTime.now(),
    );

    state = state.copyWith(
      isTracking: false,
      duration: minutes,
      distance: distance,
      caloriesBurned: calories,
      history: [...state.history, session],
    );
  }

  void addManualSession({
    required String type,
    required double minutes,
    required double distanceKm,
    required double calories,
  }) {
    final session = WorkoutSession(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      type: type,
      durationMinutes: minutes,
      distanceKm: distanceKm,
      calories: calories > 0 ? calories : _calculateCalories(minutes, type),
      date: DateTime.now(),
    );
    state = state.copyWith(history: [...state.history, session]);
  }

  void resetSummary() {
    _timer?.cancel();
    _timer = null;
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
    };
    final met = metValues[type] ?? 3.5;
    // kcal = MET * berat_kg * 0.0175 * menit
    return met * 70 * 0.0175 * minutes;
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}
