import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/core/utils/calorie_calculator.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/data/food_log_repository.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

class FoodEntry {
  final String id;
  final String name;
  final int calories;
  final int protein;
  final int carbs;
  final int fat;
  final String mealType;
  final DateTime time;

  /// Id makanan di database (jika dicatat dari database makanan).
  final String? foodItemId;

  /// Jumlah porsi dalam gram/ml (jika diketahui).
  final double? amount;
  final String? unit;

  /// 'manual', 'database', 'ai_photo', 'meal_plan', 'quick_add'.
  final String source;

  const FoodEntry({
    required this.id,
    required this.name,
    required this.calories,
    required this.protein,
    required this.carbs,
    required this.fat,
    required this.mealType,
    required this.time,
    this.foodItemId,
    this.amount,
    this.unit,
    this.source = 'manual',
  });

  bool get isPending => id.startsWith('local-');

  FoodEntry copyWith({
    String? id,
    String? name,
    int? calories,
    int? protein,
    int? carbs,
    int? fat,
    String? mealType,
    double? amount,
  }) =>
      FoodEntry(
        id: id ?? this.id,
        name: name ?? this.name,
        calories: calories ?? this.calories,
        protein: protein ?? this.protein,
        carbs: carbs ?? this.carbs,
        fat: fat ?? this.fat,
        mealType: mealType ?? this.mealType,
        time: time,
        foodItemId: foodItemId,
        amount: amount ?? this.amount,
        unit: unit,
        source: source,
      );
}

class TrackingState {
  final List<FoodEntry> foodLogs;
  final int targetCalories;

  /// Berat badan untuk batas protein; null = tanpa batas.
  final double? weightKg;
  final int burnedCalories;
  final int waterMl;
  final DateTime date;
  final bool isLoading;

  /// Pesan jika ada catatan yang gagal tersimpan ke server.
  final String? syncError;

  const TrackingState({
    this.foodLogs = const [],
    this.targetCalories = 2000,
    this.weightKg,
    this.burnedCalories = 0,
    this.waterMl = 0,
    required this.date,
    this.isLoading = false,
    this.syncError,
  });

  static const waterTargetMl = 2500;

  int get consumedCalories =>
      foodLogs.fold(0, (total, entry) => total + entry.calories);

  int get remainingCalories {
    final value = targetCalories + burnedCalories - consumedCalories;
    return value < 0 ? 0 : value;
  }

  /// Selisih tanpa dibatasi nol (negatif = melewati target).
  int get calorieBalance => targetCalories + burnedCalories - consumedCalories;

  Map<String, int> get macrosConsumed {
    var protein = 0;
    var carbs = 0;
    var fat = 0;
    for (final entry in foodLogs) {
      protein += entry.protein;
      carbs += entry.carbs;
      fat += entry.fat;
    }
    return {'protein': protein, 'carbs': carbs, 'fat': fat};
  }

  Map<String, int> get macroTargets =>
      CalorieCalculator.calculateMacros(targetCalories, weightKg: weightKg);

  double get rawCalorieProgress {
    if (targetCalories <= 0) return 0;
    return consumedCalories / targetCalories;
  }

  double get calorieProgress {
    if (targetCalories <= 0) return 0;
    final value = consumedCalories / targetCalories;
    if (value < 0) return 0;
    if (value > 1) return 1;
    return value;
  }

  double get waterProgress => (waterMl / waterTargetMl).clamp(0.0, 1.0);

  List<FoodEntry> entriesForMeal(String mealType) {
    return foodLogs.where((entry) => entry.mealType == mealType).toList();
  }

  int caloriesForMeal(String mealType) {
    return entriesForMeal(mealType)
        .fold(0, (total, entry) => total + entry.calories);
  }

  TrackingState copyWith({
    List<FoodEntry>? foodLogs,
    int? targetCalories,
    double? weightKg,
    int? burnedCalories,
    int? waterMl,
    DateTime? date,
    bool? isLoading,
    String? syncError,
    bool clearSyncError = false,
  }) {
    return TrackingState(
      foodLogs: foodLogs ?? this.foodLogs,
      targetCalories: targetCalories ?? this.targetCalories,
      weightKg: weightKg ?? this.weightKg,
      burnedCalories: burnedCalories ?? this.burnedCalories,
      waterMl: waterMl ?? this.waterMl,
      date: date ?? this.date,
      isLoading: isLoading ?? this.isLoading,
      syncError: clearSyncError ? null : (syncError ?? this.syncError),
    );
  }
}

final foodLogRepositoryProvider = Provider<FoodLogRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseFoodLogRepository(client, userId);
});

final trackingProvider =
    StateNotifierProvider<TrackingNotifier, TrackingState>((ref) {
  // Reset saat ganti user, termasuk saat repository tetap null (Mode Demo).
  ref.watch(currentUserIdProvider);
  final repository = ref.watch(foodLogRepositoryProvider);
  final profile = ref.read(userProfileProvider);
  final notifier = TrackingNotifier(
    TrackingState(
      targetCalories: profile.dailyCalorieTarget,
      weightKg: profile.currentWeightKg,
      date: DateTime.now(),
    ),
    repository: repository,
  );
  ref.listen<UserProfile>(userProfileProvider, (_, next) {
    notifier.setTargetCalories(next.dailyCalorieTarget, weightKg: next.currentWeightKg);
  });
  // select history: timer sesi berjalan tidak memicu; hanya sesi tersimpan yang dihitung.
  ref.listen<List<WorkoutSession>>(
    workoutProvider.select((s) => s.history),
    (_, history) => notifier.setBurnedCalories(todayBurnedKcal(history, DateTime.now())),
    fireImmediately: true,
  );
  notifier.loadToday();
  return notifier;
});

/// Total kalori per hari lokal selama 28 hari terakhir (hari ini tidak dihitung).
final intakeHistoryProvider = FutureProvider.autoDispose<Map<DateTime, int>>((ref) async {
  final repository = ref.watch(foodLogRepositoryProvider);
  if (repository == null) return <DateTime, int>{};
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final from = DateTime(today.year, today.month, today.day - 28);
  final entries = await repository
      .fetchRange(from, today)
      .catchError((Object _) => <FoodEntry>[]);
  final result = <DateTime, int>{};
  for (final e in entries) {
    final key = DateTime(e.time.year, e.time.month, e.time.day);
    result[key] = (result[key] ?? 0) + e.calories;
  }
  return result;
});

/// Makanan yang terakhir dicatat (unik berdasarkan nama), untuk akses cepat.
final recentFoodsProvider = FutureProvider.autoDispose<List<FoodEntry>>((ref) async {
  final repository = ref.watch(foodLogRepositoryProvider);
  final today = ref.watch(trackingProvider.select((s) => s.foodLogs));
  final remote = repository == null
      ? <FoodEntry>[]
      : await repository.fetchRecent().catchError((Object _) => <FoodEntry>[]);
  final seen = <String>{};
  final result = <FoodEntry>[];
  for (final entry in [...today.reversed, ...remote]) {
    if (seen.add(entry.name.toLowerCase())) result.add(entry);
    if (result.length >= 8) break;
  }
  return result;
});

class TrackingNotifier extends StateNotifier<TrackingState> {
  final FoodLogRepository? _repository;
  int _localCount = 0; // jam saja bisa kembar saat menyimpan banyak makanan sekaligus

  /// Catatan yang gagal disimpan ke server; dikirim ulang saat [loadToday]
  /// berhasil (mis. tarik ke bawah setelah internet kembali). Hanya di memori.
  final _unsaved = <String>{};

  TrackingNotifier(super.initialState, {this._repository});

  Future<void> loadToday() async {
    final repository = _repository;
    if (repository == null) return;
    state = state.copyWith(isLoading: true);
    try {
      final entries = await repository.fetchDay(state.date);
      if (!mounted) return;
      final pending = state.foodLogs.where((e) => e.isPending);
      state = state.copyWith(
        foodLogs: [...entries, ...pending],
        isLoading: false,
        clearSyncError: true,
      );
      // Server terjangkau lagi: kirim ulang yang tadi gagal (bukan yang masih dikirim).
      for (final entry in [...pending.where((e) => _unsaved.contains(e.id))]) {
        await _persist(entry);
      }
    } catch (error) {
      debugPrint('Gagal memuat catatan makan: $error');
      if (mounted) {
        state = state.copyWith(
          isLoading: false,
          syncError: 'Catatan makan belum bisa dimuat dari server.',
        );
      }
    }
  }

  void addFoodLog({
    required String name,
    required int calories,
    required String mealType,
    int protein = 0,
    int carbs = 0,
    int fat = 0,
    String? foodItemId,
    double? amount,
    String? unit,
    String source = 'manual',
  }) {
    final now = DateTime.now();
    final entry = FoodEntry(
      id: 'local-${now.microsecondsSinceEpoch}-${_localCount++}',
      name: name.trim().isEmpty ? 'Makanan' : name.trim(),
      calories: calories < 0 ? 0 : calories,
      protein: protein < 0 ? 0 : protein,
      carbs: carbs < 0 ? 0 : carbs,
      fat: fat < 0 ? 0 : fat,
      mealType: mealType,
      time: now,
      foodItemId: foodItemId,
      amount: amount,
      unit: unit,
      source: source,
    );
    state = state.copyWith(foodLogs: [...state.foodLogs, entry]);
    _persist(entry);
  }

  Future<void> _persist(FoodEntry entry) async {
    final repository = _repository;
    if (repository == null) return;
    _unsaved.remove(entry.id);
    try {
      final saved = await repository.insert(entry);
      if (!mounted) return;
      state = state.copyWith(
        foodLogs: [
          for (final item in state.foodLogs) item.id == entry.id ? saved : item,
        ],
        clearSyncError: true,
      );
    } catch (error) {
      debugPrint('Gagal menyimpan catatan makan: $error');
      if (mounted && state.foodLogs.any((e) => e.id == entry.id)) {
        _unsaved.add(entry.id);
        state = state.copyWith(
          syncError: '"${entry.name}" belum tersimpan ke server. Cek koneksi internetmu, lalu tarik layar ke '
              'bawah untuk mencoba lagi. Catatan ini hilang jika aplikasi ditutup sebelum tersimpan.',
        );
      }
    }
  }

  void removeFoodLog(String id) {
    _unsaved.remove(id);
    state = state.copyWith(
      foodLogs: state.foodLogs.where((entry) => entry.id != id).toList(),
    );
    final repository = _repository;
    if (repository == null || id.startsWith('local-')) return;
    repository.delete(id).catchError((Object error) {
      debugPrint('Gagal menghapus catatan makan: $error');
    });
  }

  /// Batal hapus: baris di server sudah terhapus, jadi disimpan sebagai catatan baru.
  void restoreFoodLog(FoodEntry entry) {
    final restored = entry.copyWith(
      id: 'local-${DateTime.now().microsecondsSinceEpoch}-${_localCount++}',
    );
    state = state.copyWith(foodLogs: [...state.foodLogs, restored]);
    _persist(restored);
  }

  Future<void> updateFoodLog(FoodEntry updated) async {
    state = state.copyWith(
      foodLogs: [
        for (final item in state.foodLogs) item.id == updated.id ? updated : item,
      ],
    );
    final repository = _repository;
    // Belum tersimpan: _persist yang akan mengirim; UI tidak menawarkan ubah untuk ini.
    if (repository == null || updated.isPending) return;
    try {
      final saved = await repository.update(updated);
      if (!mounted) return;
      state = state.copyWith(
        foodLogs: [
          for (final item in state.foodLogs) item.id == saved.id ? saved : item,
        ],
      );
    } catch (error) {
      debugPrint('Gagal mengubah catatan makan: $error');
      if (mounted) {
        state = state.copyWith(
          syncError: '"${updated.name}" belum tersimpan ke server. Cek koneksi internetmu.',
        );
      }
    }
  }

  void addWater(int ml) {
    final value = state.waterMl + ml;
    state = state.copyWith(waterMl: value < 0 ? 0 : value);
  }

  void setBurnedCalories(int kcal) {
    state = state.copyWith(burnedCalories: kcal < 0 ? 0 : kcal);
  }

  void setTargetCalories(int target, {double? weightKg}) {
    state = state.copyWith(targetCalories: target, weightKg: weightKg);
  }

  void dismissSyncError() {
    state = state.copyWith(clearSyncError: true);
  }

  void resetDay() {
    state = TrackingState(
      targetCalories: state.targetCalories,
      weightKg: state.weightKg,
      date: DateTime.now(),
    );
  }
}
