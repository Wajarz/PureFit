import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/calorie_tracker/data/food_log_repository.dart';
import 'package:purefit/features/calorie_tracker/domain/food_history.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';

/// Riwayat makanan hari-hari sebelumnya. Catatan hari ini tidak disimpan di
/// sini: layar membacanya langsung dari [trackingProvider] supaya selalu sama
/// dengan layar Catat Makanan (termasuk catatan yang belum tersinkron).
class FoodHistoryState {
  /// Catatan sebelum hari ini yang sudah dimuat.
  final List<FoodEntry> past;

  /// Hari terlama yang sudah dimuat (inklusif).
  final DateTime? loadedFrom;
  final bool hasMore;
  final bool isLoading;
  final bool isLoadingMore;

  /// False di Mode Demo (tanpa server): hanya catatan hari ini yang ada.
  final bool canEditPast;
  final String? error;

  /// Kata kunci pencarian; kosong = tidak sedang mencari.
  final String query;

  /// Hasil pencarian sebelum hari ini (hari ini dicocokkan dari [trackingProvider]).
  final List<FoodEntry> searchResults;
  final bool isSearching;

  const FoodHistoryState({
    this.past = const [],
    this.loadedFrom,
    this.hasMore = true,
    this.isLoading = false,
    this.isLoadingMore = false,
    this.canEditPast = true,
    this.error,
    this.query = '',
    this.searchResults = const [],
    this.isSearching = false,
  });

  bool get inSearch => query.trim().isNotEmpty;

  FoodHistoryState copyWith({
    List<FoodEntry>? past,
    DateTime? loadedFrom,
    bool? hasMore,
    bool? isLoading,
    bool? isLoadingMore,
    String? error,
    bool clearError = false,
    String? query,
    List<FoodEntry>? searchResults,
    bool? isSearching,
  }) {
    return FoodHistoryState(
      past: past ?? this.past,
      loadedFrom: loadedFrom ?? this.loadedFrom,
      hasMore: hasMore ?? this.hasMore,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      canEditPast: canEditPast,
      error: clearError ? null : (error ?? this.error),
      query: query ?? this.query,
      searchResults: searchResults ?? this.searchResults,
      isSearching: isSearching ?? this.isSearching,
    );
  }
}

class FoodHistoryNotifier extends StateNotifier<FoodHistoryState> {
  /// Hari yang dimuat sekali jalan.
  static const pageDays = 30;

  final FoodLogRepository? _repository;
  final TrackingNotifier Function() _tracking;
  final DateTime Function() _now;
  int _searchToken = 0;

  FoodHistoryNotifier({
    required FoodLogRepository? repository,
    required this._tracking,
    DateTime Function()? now,
  })  : _repository = repository,
        _now = now ?? DateTime.now,
        super(FoodHistoryState(canEditPast: repository != null, hasMore: repository != null));

  DateTime get _today => dayOf(_now());

  bool _isToday(DateTime time) => isSameDay(time, _today);

  /// Muat ulang dari awal: [pageDays] hari terakhir.
  Future<void> load() async {
    final repository = _repository;
    if (repository == null) return;
    final from = addDays(_today, -(pageDays - 1));
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final rows = await repository.fetchRange(from, _today);
      if (!mounted) return;
      state = state.copyWith(past: rows, loadedFrom: from, hasMore: true, isLoading: false);
    } catch (error) {
      debugPrint('Gagal memuat riwayat makanan: $error');
      if (mounted) {
        state = state.copyWith(
          isLoading: false,
          error: 'Riwayat belum bisa dimuat. Cek koneksi internetmu lalu tarik ke bawah.',
        );
      }
    }
  }

  /// Muat [pageDays] hari berikutnya ke belakang. Jika rentang itu kosong,
  /// langsung lompat ke catatan terakhir sebelumnya (jeda panjang tidak
  /// menghentikan riwayat).
  Future<void> loadMore() async {
    final repository = _repository;
    final loadedFrom = state.loadedFrom;
    if (repository == null || loadedFrom == null) return;
    if (!state.hasMore || state.isLoading || state.isLoadingMore) return;
    state = state.copyWith(isLoadingMore: true, clearError: true);
    try {
      var end = loadedFrom;
      var start = addDays(end, -pageDays);
      var rows = await repository.fetchRange(start, end);
      var hasMore = true;
      if (rows.isEmpty) {
        final latest = await repository.latestBefore(start);
        if (latest == null) {
          hasMore = false;
        } else {
          end = addDays(dayOf(latest), 1);
          start = addDays(end, -pageDays);
          rows = await repository.fetchRange(start, end);
        }
      }
      if (!mounted) return;
      state = state.copyWith(
        past: [...state.past, ...rows],
        loadedFrom: start,
        hasMore: hasMore,
        isLoadingMore: false,
      );
    } catch (error) {
      debugPrint('Gagal memuat riwayat lama: $error');
      if (mounted) {
        state = state.copyWith(
          isLoadingMore: false,
          error: 'Riwayat lama belum bisa dimuat. Coba lagi.',
        );
      }
    }
  }

  /// Cari nama makanan di seluruh riwayat.
  Future<void> search(String query) async {
    final token = ++_searchToken;
    final text = query.trim();
    if (text.isEmpty || sanitizeSearch(text).isEmpty) {
      state = state.copyWith(query: text, searchResults: const [], isSearching: false);
      return;
    }
    state = state.copyWith(query: text, isSearching: true, clearError: true);
    final repository = _repository;
    if (repository == null) {
      state = state.copyWith(searchResults: const [], isSearching: false);
      return;
    }
    try {
      final rows = await repository.search(text);
      if (!mounted || token != _searchToken) return;
      state = state.copyWith(
        searchResults: rows.where((e) => !_isToday(e.time)).toList(),
        isSearching: false,
      );
    } catch (error) {
      debugPrint('Gagal mencari riwayat: $error');
      if (mounted && token == _searchToken) {
        state = state.copyWith(
          isSearching: false,
          error: 'Pencarian gagal. Cek koneksi internetmu.',
        );
      }
    }
  }

  void clearSearch() => search('');

  /// Catat ulang makanan lama ke hari ini.
  void relogToday(FoodEntry entry, {required String mealType}) {
    _tracking().addFoodLog(
      name: entry.name,
      calories: entry.calories,
      protein: entry.protein,
      carbs: entry.carbs,
      fat: entry.fat,
      mealType: mealType,
      foodItemId: entry.foodItemId,
      amount: entry.amount,
      unit: entry.unit,
      source: 'quick_add',
    );
  }

  /// Tambah makanan ke [day]. Hari ini lewat [trackingProvider]; hari
  /// sebelumnya langsung disimpan ke server. Mengembalikan false jika gagal.
  Future<bool> addToDay(
    DateTime day, {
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
  }) async {
    if (_isToday(day)) {
      _tracking().addFoodLog(
        name: name,
        calories: calories,
        mealType: mealType,
        protein: protein,
        carbs: carbs,
        fat: fat,
        foodItemId: foodItemId,
        amount: amount,
        unit: unit,
        source: source,
      );
      return true;
    }
    final repository = _repository;
    if (repository == null || dayOf(day).isAfter(_today)) return false;
    final entry = FoodEntry(
      id: 'local-history',
      name: name.trim().isEmpty ? 'Makanan' : name.trim(),
      calories: calories < 0 ? 0 : calories,
      protein: protein < 0 ? 0 : protein,
      carbs: carbs < 0 ? 0 : carbs,
      fat: fat < 0 ? 0 : fat,
      mealType: mealType,
      time: timeForPastMeal(day, mealType),
      foodItemId: foodItemId,
      amount: amount,
      unit: unit,
      source: source,
    );
    try {
      final saved = await repository.insert(entry);
      if (!mounted) return true;
      final loadedFrom = state.loadedFrom;
      // Hari di luar rentang yang dimuat akan muncul saat digulir ke sana.
      final visible = loadedFrom == null || !dayOf(day).isBefore(loadedFrom);
      state = state.copyWith(
        past: visible ? [...state.past, saved] : state.past,
        searchResults: state.inSearch && matchesQuery(saved, state.query)
            ? [...state.searchResults, saved]
            : state.searchResults,
        clearError: true,
      );
      return true;
    } catch (error) {
      debugPrint('Gagal menambah catatan ke riwayat: $error');
      if (mounted) {
        state = state.copyWith(
          error: '"${entry.name}" belum tersimpan. Cek koneksi internetmu.',
        );
      }
      return false;
    }
  }

  /// Hapus satu catatan. Hari ini lewat [trackingProvider].
  Future<bool> delete(FoodEntry entry) async {
    if (_isToday(entry.time)) {
      _tracking().removeFoodLog(entry.id);
      return true;
    }
    final repository = _repository;
    if (repository == null) return false;
    final before = state;
    state = state.copyWith(
      past: state.past.where((e) => e.id != entry.id).toList(),
      searchResults: state.searchResults.where((e) => e.id != entry.id).toList(),
    );
    try {
      await repository.delete(entry.id);
      return true;
    } catch (error) {
      debugPrint('Gagal menghapus catatan lama: $error');
      if (mounted) {
        state = before.copyWith(error: '"${entry.name}" belum terhapus. Cek koneksi internetmu.');
      }
      return false;
    }
  }

  void dismissError() => state = state.copyWith(clearError: true);
}

final foodHistoryProvider =
    StateNotifierProvider.autoDispose<FoodHistoryNotifier, FoodHistoryState>((ref) {
  ref.watch(currentUserIdProvider);
  final notifier = FoodHistoryNotifier(
    repository: ref.watch(foodLogRepositoryProvider),
    tracking: () => ref.read(trackingProvider.notifier),
  );
  notifier.load();
  return notifier;
});
