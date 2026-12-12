import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/supabase/supabase_provider.dart';
import 'package:purefit/features/ai_coach/engine/nutrition_needs.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/data/food_log_repository.dart';
import 'package:purefit/features/calorie_tracker/data/water_repository.dart';
import 'package:purefit/features/calorie_tracker/domain/food_merge.dart';
import 'package:purefit/features/profile/presentation/profile_provider.dart';
import 'package:purefit/features/workout_tracker/presentation/workout_provider.dart';

class FoodEntry {
  final String id;
  final String name;

  /// Total untuk semua porsi (per porsi × [servings]).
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

  /// Jumlah porsi; catatan yang sama persis digabung jadi satu baris ×N.
  final int servings;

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
    this.servings = 1,
  });

  bool get isPending => id.startsWith('local-');

  double get caloriesPerServing => calories / servings;
  double get proteinPerServing => protein / servings;
  double get carbsPerServing => carbs / servings;
  double get fatPerServing => fat / servings;

  /// Catatan yang sama dengan [count] porsi (total ikut diskalakan).
  FoodEntry withServings(int count) {
    final n = count.clamp(1, maxServings);
    int scale(int total) => (total * n / servings).round();
    return copyWith(
      servings: n,
      calories: scale(calories),
      protein: scale(protein),
      carbs: scale(carbs),
      fat: scale(fat),
    );
  }

  FoodEntry copyWith({
    String? id,
    String? name,
    int? calories,
    int? protein,
    int? carbs,
    int? fat,
    int? servings,
    String? mealType,
    DateTime? time,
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
        time: time ?? this.time,
        foodItemId: foodItemId,
        amount: amount ?? this.amount,
        unit: unit,
        source: source,
        servings: servings ?? this.servings,
      );
}

/// Hasil menambah makanan: catatan baru, atau catatan lama yang porsinya
/// bertambah ([previous] = keadaan sebelum digabung, untuk "Batalkan").
class FoodAddResult {
  final FoodEntry entry;
  final FoodEntry? previous;

  const FoodAddResult(this.entry, {this.previous});

  bool get merged => previous != null;
}

class TrackingState {
  final List<FoodEntry> foodLogs;
  final int targetCalories;

  /// Berat badan untuk batas protein; null = tanpa batas.
  final int burnedCalories;
  final int waterMl;
  final DateTime date;
  final bool isLoading;

  /// Pesan jika ada catatan yang gagal tersimpan ke server.
  final String? syncError;

  const TrackingState({
    this.foodLogs = const [],
    this.targetCalories = 2000,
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

  Map<String, int> get macroTargets => NutritionNeeds.macrosFor(targetCalories);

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

final waterRepositoryProvider = Provider<WaterRepository?>((ref) {
  final client = ref.watch(supabaseClientProvider);
  final userId = ref.watch(currentUserIdProvider);
  if (client == null || userId == null) return null;
  return SupabaseWaterRepository(client, userId);
});

final trackingProvider =
    StateNotifierProvider<TrackingNotifier, TrackingState>((ref) {
  // Reset saat ganti user, termasuk saat repository tetap null (Mode Demo).
  ref.watch(currentUserIdProvider);
  final repository = ref.watch(foodLogRepositoryProvider);
  final profile = ref.read(userProfileProvider);
  final today = DateTime.now();
  final notifier = TrackingNotifier(
    TrackingState(
      targetCalories: profile.dailyCalorieTarget,
      date: today,
    ),
    repository: repository,
    waterRepository: ref.watch(waterRepositoryProvider),
  );
  ref.listen<UserProfile>(userProfileProvider, (_, next) {
    notifier.setTargetCalories(next.dailyCalorieTarget);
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
  final WaterRepository? _waterRepository;
  int _localCount = 0; // jam saja bisa kembar saat menyimpan banyak makanan sekaligus
  Timer? _waterSave;

  /// Catatan yang gagal disimpan ke server; dikirim ulang saat [loadToday]
  /// berhasil (mis. tarik ke bawah setelah internet kembali). Hanya di memori.
  final _unsaved = <String>{};

  TrackingNotifier(super.initialState, {this._repository, this._waterRepository});

  Future<void> loadToday() async {
    _loadWater();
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

  /// Tambah makanan hari ini. Jika makanan yang sama persis sudah ada di
  /// waktu makan itu, porsinya yang dinaikkan (lihat food_merge.dart).
  FoodAddResult addFoodLog({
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
    bool merge = true,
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
    final target = merge ? findMergeTarget(entry, state.foodLogs) : null;
    if (target != null) {
      final merged = mergeInto(target, entry);
      _replace(merged);
      _persistUpdate(merged);
      return FoodAddResult(merged, previous: target);
    }
    state = state.copyWith(foodLogs: [...state.foodLogs, entry]);
    _persist(entry);
    return FoodAddResult(entry);
  }

  void _replace(FoodEntry entry) {
    state = state.copyWith(
      foodLogs: [for (final item in state.foodLogs) item.id == entry.id ? entry : item],
    );
  }

  /// Batalkan penggabungan: kembalikan porsi sebelumnya.
  void undoMerge(FoodAddResult result) {
    final previous = result.previous;
    if (previous == null || !state.foodLogs.any((e) => e.id == previous.id)) return;
    final current = state.foodLogs.firstWhere((e) => e.id == previous.id);
    final restored = current.withServings(current.servings - result.entry.servings + previous.servings);
    // Total persis seperti sebelum digabung jika tidak ada perubahan lain.
    final exact = current.servings == result.entry.servings ? previous : restored;
    _replace(exact);
    _persistUpdate(exact);
  }

  /// Ubah jumlah porsi (tombol − dan + di lembar detail).
  void setServings(String id, int servings) {
    final entry = state.foodLogs.where((e) => e.id == id).firstOrNull;
    if (entry == null || servings < 1 || servings == entry.servings) return;
    final updated = entry.withServings(servings);
    _replace(updated);
    _persistUpdate(updated);
  }

  /// Pecah catatan ×N jadi N catatan terpisah.
  void splitFoodLog(String id) {
    final entry = state.foodLogs.where((e) => e.id == id).firstOrNull;
    if (entry == null || entry.servings <= 1) return;
    final now = DateTime.now();
    final parts = splitEntry(
      entry,
      idFor: (i) => 'local-${now.microsecondsSinceEpoch}-${_localCount++}',
    );
    state = state.copyWith(
      foodLogs: [
        for (final item in state.foodLogs) ...(item.id == id ? parts : [item]),
      ],
    );
    _persistUpdate(parts.first);
    for (final part in parts.skip(1)) {
      _persist(part);
    }
  }

  Future<void> _persistUpdate(FoodEntry entry) async {
    final repository = _repository;
    // Catatan yang masih tersimpan disesuaikan di _persist setelah insert selesai.
    if (repository == null || entry.isPending) return;
    try {
      await repository.update(entry);
      if (mounted) state = state.copyWith(clearSyncError: true);
    } catch (error) {
      debugPrint('Gagal mengubah catatan makan: $error');
      if (mounted) {
        state = state.copyWith(
          syncError: 'Perubahan "${entry.name}" belum tersimpan ke server. Cek koneksi internetmu.',
        );
      }
    }
  }

  Future<void> _persist(FoodEntry entry) async {
    final repository = _repository;
    if (repository == null) return;
    _unsaved.remove(entry.id);
    try {
      final saved = await repository.insert(entry);
      if (!mounted) return;
      // Porsi bisa berubah selagi insert berjalan (misalnya ketuk dua kali).
      final current = state.foodLogs.where((e) => e.id == entry.id).firstOrNull;
      final latest = current == null
          ? saved
          : current.copyWith(id: saved.id);
      state = state.copyWith(
        foodLogs: [
          for (final item in state.foodLogs) item.id == entry.id ? latest : item,
        ],
        clearSyncError: true,
      );
      if (current == null) {
        // Sudah dihapus sebelum tersimpan.
        await repository.delete(saved.id);
      } else if (current.servings != saved.servings || current.calories != saved.calories) {
        await _persistUpdate(latest);
      }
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
    final entry = hideFoodLog(id);
    if (entry != null) commitDelete(entry);
  }

  /// Sembunyikan dulu (untuk tombol "Batalkan"); hapus di server lewat [commitDelete].
  FoodEntry? hideFoodLog(String id) {
    final entry = state.foodLogs.where((e) => e.id == id).firstOrNull;
    if (entry != null) {
      state = state.copyWith(foodLogs: state.foodLogs.where((e) => e.id != id).toList());
    }
    return entry;
  }

  void restoreFoodLog(FoodEntry entry) {
    if (state.foodLogs.any((e) => e.id == entry.id)) return;
    final logs = [...state.foodLogs, entry]..sort((a, b) => a.time.compareTo(b.time));
    state = state.copyWith(foodLogs: logs);
  }

  Future<void> commitDelete(FoodEntry entry) async {
    _unsaved.remove(entry.id);
    final repository = _repository;
    if (repository == null || entry.isPending) return;
    try {
      await repository.delete(entry.id);
    } catch (error) {
      debugPrint('Gagal menghapus catatan makan: $error');
      if (mounted) {
        restoreFoodLog(entry);
        state = state.copyWith(syncError: '"${entry.name}" belum terhapus. Cek koneksi internetmu.');
      }
    }
  }

  Future<void> _loadWater() async {
    final repository = _waterRepository;
    if (repository == null) return;
    try {
      final ml = await repository.fetchDay(state.date);
      // Jangan timpa yang sudah ditambah sebelum data selesai dimuat.
      if (mounted && state.waterMl == 0) state = state.copyWith(waterMl: ml);
    } catch (error) {
      debugPrint('Gagal memuat air minum: $error');
    }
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
    final value = (state.waterMl + ml).clamp(0, 10000);
    state = state.copyWith(waterMl: value);
    // Ketuk beberapa kali cepat = satu kali simpan.
    if (_waterRepository == null) return;
    _waterSave?.cancel();
    _waterSave = Timer(const Duration(milliseconds: 600), _saveWater);
  }

  Future<void> _saveWater() async {
    final repository = _waterRepository;
    if (repository == null) return;
    try {
      await repository.save(state.date, state.waterMl);
    } catch (error) {
      debugPrint('Gagal menyimpan air minum: $error');
    }
  }

  void setBurnedCalories(int calories) {
    state = state.copyWith(burnedCalories: calories < 0 ? 0 : calories);
  }

  void setTargetCalories(int target) {
    state = state.copyWith(targetCalories: target);
  }

  void dismissSyncError() {
    state = state.copyWith(clearSyncError: true);
  }

  void resetDay() {
    state = TrackingState(
      targetCalories: state.targetCalories,
      date: DateTime.now(),
    );
  }

  @override
  void dispose() {
    // Simpan air minum yang masih tertunda.
    if (_waterSave?.isActive ?? false) {
      _waterSave!.cancel();
      _saveWater();
    }
    super.dispose();
  }
}
