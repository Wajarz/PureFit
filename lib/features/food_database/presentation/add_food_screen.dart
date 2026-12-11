import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/domain/food_search.dart';
import 'package:purefit/features/food_database/presentation/favorites_provider.dart';
import 'package:purefit/features/food_database/presentation/food_providers.dart';
import 'package:purefit/features/food_database/presentation/widgets/food_portion_sheet.dart';
import 'package:purefit/features/food_database/presentation/widgets/manual_food_sheet.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';
import 'package:purefit/features/food_scanner/presentation/food_scan_screen.dart';

/// Layar pencarian database makanan untuk mencatat makan.
class AddFoodScreen extends ConsumerStatefulWidget {
  final String mealType;

  const AddFoodScreen({super.key, required this.mealType});

  @override
  ConsumerState<AddFoodScreen> createState() => _AddFoodScreenState();
}

class _AddFoodScreenState extends ConsumerState<AddFoodScreen> {
  final _searchController = TextEditingController();
  late String _mealType = widget.mealType;
  String _query = '';
  String? _category;
  Timer? _debounce;

  List<FoodItem> _remote = const [];
  bool _remoteLoading = false;
  List<FoodItem> _packaged = const [];
  bool _packagedLoading = false;
  bool _packagedSearched = false;
  String? _packagedError;
  int _addedCount = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    setState(() {
      _query = value;
      _packaged = const [];
      _packagedSearched = false;
      _packagedError = null;
    });
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _searchRemote(value));
  }

  Future<void> _searchRemote(String query) async {
    if (query.trim().length < 2) {
      if (mounted) setState(() => _remote = const []);
      return;
    }
    setState(() => _remoteLoading = true);
    try {
      final results = await ref.read(foodRepositoryProvider).searchRemote(query);
      if (mounted && query == _query) setState(() => _remote = results);
    } catch (_) {
      // Pencarian server opsional; data lokal tetap tampil.
    } finally {
      if (mounted) setState(() => _remoteLoading = false);
    }
  }

  Future<void> _searchPackaged() async {
    setState(() {
      _packagedLoading = true;
      _packagedError = null;
    });
    try {
      final results =
          await ref.read(foodRepositoryProvider).searchOpenFoodFacts(_query);
      if (mounted) {
        setState(() {
          _packaged = results;
          _packagedSearched = true;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _packagedError =
            'Open Food Facts tidak bisa dihubungi. Coba lagi nanti.');
      }
    } finally {
      if (mounted) setState(() => _packagedLoading = false);
    }
  }

  Future<void> _pickFood(FoodItem food) async {
    final selection = await showFoodPortionSheet(context, food: food, mealType: _mealType);
    if (selection == null || !mounted) return;
    final nutrition = selection.nutrition;
    ref.read(trackingProvider.notifier).addFoodLog(
          name: food.brand == null ? food.name : '${food.name} (${food.brand})',
          calories: nutrition.calories.round(),
          protein: nutrition.protein.round(),
          carbs: nutrition.carbs.round(),
          fat: nutrition.fat.round(),
          mealType: selection.mealType,
          foodItemId: food.id,
          amount: selection.amount,
          unit: food.unit,
          source: food.source == 'recent' ? 'quick_add' : 'database',
        );
    setState(() {
      _mealType = selection.mealType;
      _addedCount++;
    });
    _showAdded(food.name, selection.mealType);
  }

  Future<void> _manualEntry() async {
    final repository = ref.read(foodRepositoryProvider);
    FoodItem? picked;
    final input = await showManualFoodSheet(
      context,
      mealType: _mealType,
      initialName: _query.trim(),
      suggest: (query) => repository.searchLocal(query, limit: 3),
      onUseFood: (food) => picked = food,
      estimate: repository.canEstimateWithAi
          ? (name, grams) => repository.estimateWithAi(name, grams: grams)
          : null,
    );
    if (!mounted) return;
    if (picked != null) return _pickFood(picked!);
    if (input == null) return;
    ref.read(trackingProvider.notifier).addFoodLog(
          name: input.name,
          calories: input.calories,
          protein: input.protein.round(),
          carbs: input.carbs.round(),
          fat: input.fat.round(),
          mealType: input.mealType,
          amount: input.grams,
          unit: input.grams != null ? 'g' : null,
          source: 'manual',
        );
    setState(() => _addedCount++);
    _showAdded(input.name, input.mealType);

    if (input.saveToDatabase) {
      try {
        await ref.read(foodRepositoryProvider).createCustomFood(input.toCustomFood());
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('"${input.name}" tersimpan di Makananku.')),
          );
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Makanan belum bisa disimpan ke database.')),
          );
        }
      }
    }
  }

  Future<void> _editCustom(FoodItem food) async {
    final messenger = ScaffoldMessenger.of(context);
    final input = await showManualFoodSheet(
      context,
      mealType: _mealType,
      initialFood: food,
    );
    if (input == null || !mounted) return;
    try {
      final saved = await ref.read(foodRepositoryProvider).updateCustomFood(
            FoodItem.fromJson({...input.toCustomFood().toInsertJson(), 'id': food.id}),
          );
      if (!mounted) return;
      setState(() => _remote = [for (final f in _remote) f.id == saved.id ? saved : f]);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('"${saved.name}" diperbarui.')));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Belum bisa diperbarui. Cek koneksi internetmu.')));
    }
  }

  Future<void> _deleteCustom(FoodItem food) async {
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        content: Text('Hapus "${food.name}" dari Makananku? Catatan makan yang sudah ada tidak berubah.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Hapus')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await ref.read(foodRepositoryProvider).deleteCustomFood(food.id);
      if (!mounted) return;
      setState(() => _remote = _remote.where((f) => f.id != food.id).toList());
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text('"${food.name}" dihapus dari Makananku.')));
    } catch (_) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Belum bisa dihapus. Cek koneksi internetmu.')));
    }
  }

  void _showAdded(String name, String mealType) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('$name ditambahkan ke ${MealType.byKey(mealType).label}.'),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final repository = ref.watch(foodRepositoryProvider);
    final hasQuery = FoodSearch.normalize(_query).isNotEmpty;

    final local = hasQuery
        ? repository.searchLocal(_query)
        : (_category == null ? repository.popular() : repository.searchLocal('', category: _category));
    final results = hasQuery ? FoodSearch.mergeUnique([local, _remote]) : local;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tambah Makanan'),
        actions: [
          if (_addedCount > 0)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: FilledButton.tonal(
                onPressed: () => Navigator.of(context).pop(),
                child: Text('Selesai ($_addedCount)'),
              ),
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
          const SizedBox(height: 12),
          TextField(
            controller: _searchController,
            onChanged: _onQueryChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Cari: nasi goreng, tempe, kopi susu…',
              prefixIcon: const Icon(Icons.search_rounded),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Hapus pencarian',
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () {
                        _searchController.clear();
                        _onQueryChanged('');
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          IntrinsicHeight(
            child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _ActionCard(
                  icon: Icons.document_scanner_rounded,
                  title: 'Pindai foto',
                  subtitle: 'Kalori langsung terhitung',
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => FoodScanScreen(mealType: _mealType)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _ActionCard(
                  icon: Icons.edit_note_rounded,
                  title: 'Input manual',
                  subtitle: 'Ketik nama, pilih porsi',
                  onTap: _manualEntry,
                ),
              ),
            ],
            ),
          ),
          const SizedBox(height: 18),
          if (!hasQuery) ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: const Text('Populer'),
                      selected: _category == null,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _category = null),
                    ),
                  ),
                  for (final category in FoodCategories.all)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        avatar: Icon(foodCategoryIcon(category), size: 16),
                        label: Text(category),
                        selected: _category == category,
                        showCheckmark: false,
                        onSelected: (_) => setState(() => _category = category),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (_category == null) ...[
              _FavoriteFoods(onPick: _pickFood),
              _RecentFoods(onPick: _pickFood),
            ],
            SectionHeader(title: _category ?? 'Pilihan populer'),
          ] else
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${results.length} hasil untuk "${_query.trim()}"',
                      style: theme.textTheme.titleSmall,
                    ),
                  ),
                  if (_remoteLoading)
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
            ),
          if (hasQuery && results.isEmpty && !_remoteLoading)
            EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Belum ketemu',
              message: 'Coba kata lain, cari produk kemasan, atau input manual.',
            ),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < results.length; i++) ...[
                  if (i > 0) const Divider(indent: 72),
                  _FoodTile(
                    food: results[i],
                    onTap: () => _pickFood(results[i]),
                    onEdit: () => _editCustom(results[i]),
                    onDelete: () => _deleteCustom(results[i]),
                  ),
                ],
              ],
            ),
          ),
          if (hasQuery) ...[
            const SizedBox(height: 18),
            _PackagedSection(
              loading: _packagedLoading,
              searched: _packagedSearched,
              error: _packagedError,
              results: _packaged,
              onSearch: _searchPackaged,
              onPick: _pickFood,
              onManual: _manualEntry,
            ),
          ],
          const SizedBox(height: 12),
          Text(
            'Sumber: data bawaan PureFit (TKPI & referensi gizi umum), makanan buatanmu, dan Open Food Facts. Nilai gizi adalah perkiraan.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: Ink(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                Icon(icon, color: scheme.primary, size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: TextStyle(fontWeight: FontWeight.w500, color: scheme.onSurface)),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FoodTile extends StatelessWidget {
  final FoodItem food;
  final VoidCallback onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  const _FoodTile({required this.food, required this.onTap, this.onEdit, this.onDelete});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final perServing = food.perServing;
    return ListTile(
      onTap: onTap,
      leading: IconBadge(
        icon: food.isCustom ? Icons.person_rounded : foodCategoryIcon(food.category),
        color: foodCategoryColor(food.category),
        size: 42,
      ),
      title: Text(
        food.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontWeight: FontWeight.w500),
      ),
      subtitle: Text(
        [
          if (food.brand != null) food.brand!,
          food.servingDescription,
          if (food.isCustom) 'Buatanmu',
        ].join(' · '),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatThousands(perServing.calories),
                style: TextStyle(fontWeight: FontWeight.w500, color: scheme.primary, fontSize: 15),
              ),
              Text('kkal', style: TextStyle(fontSize: 11, color: scheme.onSurfaceVariant)),
            ],
          ),
          if (food.isCustom && onEdit != null && onDelete != null)
            PopupMenuButton<String>(
              tooltip: 'Lainnya',
              onSelected: (value) => value == 'edit' ? onEdit!() : onDelete!(),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'edit', child: Text('Ubah')),
                PopupMenuItem(value: 'delete', child: Text('Hapus')),
              ],
            ),
        ],
      ),
    );
  }
}

class _FavoriteFoods extends ConsumerWidget {
  final ValueChanged<FoodItem> onPick;

  const _FavoriteFoods({required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites = ref.watch(favoritesProvider);
    if (favorites.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Favorit'),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: favorites.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final food = favorites[index];
              return ActionChip(
                avatar: const Icon(Icons.star_rounded, size: 16),
                label: Text(food.name),
                onPressed: () => onPick(food),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

class _RecentFoods extends ConsumerWidget {
  final ValueChanged<FoodItem> onPick;

  const _RecentFoods({required this.onPick});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(recentFoodsProvider);
    final recent = async.valueOrNull ?? const <FoodEntry>[];
    // Sisakan tinggi yang sama selama memuat supaya daftar tidak melompat.
    if (async.isLoading && !async.hasValue) {
      return const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SectionHeader(title: 'Terakhir dicatat'),
          SizedBox(height: 44),
          SizedBox(height: 18),
        ],
      );
    }
    if (recent.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(title: 'Terakhir dicatat'),
        SizedBox(
          height: 44,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: recent.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final entry = recent[index];
              return ActionChip(
                avatar: const Icon(Icons.history_rounded, size: 16),
                label: Text('${entry.name} · ${entry.calories}'),
                onPressed: () => onPick(foodItemFromEntry(
                  name: entry.name,
                  calories: entry.calories,
                  protein: entry.protein,
                  carbs: entry.carbs,
                  fat: entry.fat,
                  amount: entry.amount,
                  unit: entry.unit,
                )),
              );
            },
          ),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

class _PackagedSection extends StatelessWidget {
  final bool loading;
  final bool searched;
  final String? error;
  final List<FoodItem> results;
  final VoidCallback onSearch;
  final ValueChanged<FoodItem> onPick;
  final VoidCallback onManual;

  const _PackagedSection({
    required this.loading,
    required this.searched,
    required this.error,
    required this.results,
    required this.onSearch,
    required this.onPick,
    required this.onManual,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (searched && results.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SectionHeader(title: 'Produk kemasan (Open Food Facts)'),
          Card(
            child: Column(
              children: [
                for (var i = 0; i < results.length; i++) ...[
                  if (i > 0) const Divider(indent: 72),
                  _FoodTile(food: results[i], onTap: () => onPick(results[i])),
                ],
              ],
            ),
          ),
        ],
      );
    }
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Tidak menemukan yang dicari?', style: theme.textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(
              searched
                  ? 'Produk kemasan tidak ditemukan. Coba nama merek, atau input manual dari label gizi.'
                  : 'Cari produk kemasan dari database terbuka Open Food Facts, atau catat manual.',
              style: theme.textTheme.bodySmall,
            ),
            if (error != null) ...[
              const SizedBox(height: 6),
              Text(error!, style: TextStyle(color: theme.colorScheme.error, fontSize: 12.5)),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                FilledButton.tonalIcon(
                  onPressed: loading ? null : onSearch,
                  icon: loading
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.inventory_2_outlined, size: 18),
                  label: const Text('Cari produk kemasan'),
                ),
                OutlinedButton.icon(
                  onPressed: onManual,
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: const Text('Buat sendiri'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
