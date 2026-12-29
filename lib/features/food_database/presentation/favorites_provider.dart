import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/storage/local_json_store.dart';
import 'package:purefit/features/auth/presentation/auth_providers.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';

// shortcut: favorit hanya di perangkat ini, pindah ke tabel jika perlu sinkron antar perangkat.
class FavoritesNotifier extends StateNotifier<List<FoodItem>> {
  static const maxFavorites = 30;

  final LocalJsonStore _store;
  final String _key;

  FavoritesNotifier(this._store, String? userId)
      : _key = 'favorites_${userId ?? 'demo'}',
        super(const []);

  static String keyOf(FoodItem f) => f.id.isNotEmpty ? f.id : '${f.source}:${f.name}';

  Future<void> load() async {
    try {
      final raw = await _store.read(_key);
      if (!mounted || raw is! List) return;
      state = [
        for (final item in raw)
          if (item is Map) FoodItem.fromJson(Map<String, dynamic>.from(item)),
      ];
    } catch (error) {
      debugPrint('Gagal memuat favorit: $error');
    }
  }

  bool isFavorite(FoodItem f) => state.any((e) => keyOf(e) == keyOf(f));

  Future<void> toggle(FoodItem f) async {
    state = isFavorite(f)
        ? state.where((e) => keyOf(e) != keyOf(f)).toList()
        : [f, ...state].take(maxFavorites).toList();
    try {
      await _store.write(_key, [for (final e in state) e.toJson()]);
    } catch (error) {
      debugPrint('Gagal menyimpan favorit: $error');
    }
  }
}

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<FoodItem>>((ref) {
  // Reset saat ganti akun.
  final userId = ref.watch(currentUserIdProvider);
  final notifier = FavoritesNotifier(ref.watch(localJsonStoreProvider), userId);
  notifier.load();
  return notifier;
});
