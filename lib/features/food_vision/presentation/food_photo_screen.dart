import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/presentation/add_food_screen.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';
import 'package:purefit/features/food_vision/data/on_device_food_detector.dart';
import 'package:purefit/features/food_vision/domain/food_detection.dart';
import 'package:purefit/features/food_vision/domain/on_device_detection.dart';

/// Foto makanan → pengenalan di perangkat → koreksi porsi → simpan ke catatan.
///
/// Makanan dikenali langsung di perangkat oleh model D-FINE (tanpa internet,
/// foto tidak dikirim ke server). Jika belum dikenali, atau hidangannya
/// campuran (nasi padang), pengguna memilih makanannya dari database PureFit.
class FoodPhotoScreen extends ConsumerStatefulWidget {
  final String mealType;

  const FoodPhotoScreen({super.key, required this.mealType});

  @override
  ConsumerState<FoodPhotoScreen> createState() => _FoodPhotoScreenState();
}

enum _Phase { pick, analyzing, result, unrecognized, error }

class _ItemState {
  final DetectedFood item;
  final FoodItem? match;
  bool selected = true;
  bool useMatch;
  double grams;

  _ItemState(this.item, this.match, {this.useMatch = false}) : grams = item.estimatedGrams;

  NutritionValues get nutrition =>
      useMatch && match != null ? match!.nutritionFor(grams) : item.nutritionFor(grams);
}

class _FoodPhotoScreenState extends ConsumerState<FoodPhotoScreen> {
  final _picker = ImagePicker();
  late String _mealType = widget.mealType;
  _Phase _phase = _Phase.pick;
  Uint8List? _image;
  FoodDetection? _detection;
  List<_ItemState> _items = const [];
  String? _error;

  static final Map<String, FoodItem> _foodsById = {
    for (final food in indonesianFoods) food.id: food,
  };

  Future<void> _pick(ImageSource source) async {
    try {
      final file = await _picker.pickImage(
        source: source,
        maxWidth: 1280,
        maxHeight: 1280,
        imageQuality: 80,
      );
      if (file == null) return;
      final bytes = await file.readAsBytes();
      setState(() => _image = bytes);
      await _analyze();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = source == ImageSource.camera
            ? 'Kamera tidak bisa dibuka. Pastikan izin kamera sudah diberikan.'
            : 'Foto tidak bisa dibuka. Coba pilih foto lain.';
      });
    }
  }

  /// Kenali makanan di perangkat; jika belum dikenali, arahkan ke database.
  Future<void> _analyze() async {
    final image = _image;
    if (image == null) return;
    setState(() {
      _phase = _Phase.analyzing;
      _error = null;
    });

    final onDevice = await _detectOnDevice(image);
    if (!mounted) return;
    if (onDevice != null && onDevice.items.isNotEmpty) {
      _showOnDevice(onDevice);
      return;
    }
    setState(() {
      _phase = _Phase.unrecognized;
      _error = onDevice == null
          ? 'Pengenal makanan di perangkat belum tersedia di sini. Pilih makananmu dari database.'
          : onDevice.mixedDishes.isNotEmpty
              ? 'Terlihat ${onDevice.mixedDishes.join(', ')}. Pilih nasi dan lauknya dari database makanan.'
              : 'Makanan di foto ini belum dikenali. Cari dan pilih dari database makanan.';
    });
  }

  /// Null jika model di perangkat tidak tersedia atau gagal.
  Future<OnDeviceDetection?> _detectOnDevice(Uint8List image) async {
    final detector = ref.read(onDeviceFoodDetectorProvider);
    if (detector == null) return null;
    try {
      return await detector.detect(image);
    } catch (error) {
      debugPrint('Deteksi di perangkat gagal: $error');
      return null;
    }
  }

  void _showOnDevice(OnDeviceDetection result) {
    final detection = result.toFoodDetection();
    setState(() {
      _detection = detection;
      _items = [
        for (final item in detection.items)
          _ItemState(item, _foodsById[item.foodId], useMatch: true),
      ];
      _phase = _Phase.result;
    });
  }

  /// Buka pencarian database makanan. [replace]: ganti layar foto (tidak ada
  /// hasil yang perlu disimpan); jika tidak, layar foto tetap ada di belakang.
  void _openFoodSearch({required bool replace}) {
    final route = MaterialPageRoute<void>(builder: (_) => AddFoodScreen(mealType: _mealType));
    final navigator = Navigator.of(context);
    if (replace) {
      navigator.pushReplacement(route);
    } else {
      navigator.push(route);
    }
  }

  void _reset() {
    setState(() {
      _phase = _Phase.pick;
      _image = null;
      _detection = null;
      _items = const [];
      _error = null;
    });
  }

  NutritionValues get _total => _items
      .where((item) => item.selected)
      .fold(NutritionValues.zero, (sum, item) => sum + item.nutrition);

  void _save() {
    final selected = _items.where((item) => item.selected).toList();
    if (selected.isEmpty) return;
    final notifier = ref.read(trackingProvider.notifier);
    for (final item in selected) {
      final nutrition = item.nutrition;
      notifier.addFoodLog(
        name: item.useMatch && item.match != null ? item.match!.name : item.item.name,
        calories: nutrition.calories.round(),
        protein: nutrition.protein.round(),
        carbs: nutrition.carbs.round(),
        fat: nutrition.fat.round(),
        mealType: _mealType,
        amount: item.grams,
        unit: 'g',
        foodItemId: item.useMatch ? item.match?.id : null,
        source: 'ai_photo',
      );
    }
    final messenger = ScaffoldMessenger.of(context);
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '${selected.length} makanan (${formatThousands(_total.calories)} kkal) ditambahkan ke ${MealType.byKey(_mealType).label}.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Foto Makanan'),
        actions: [
          if (_phase == _Phase.result || _phase == _Phase.unrecognized || _phase == _Phase.error)
            TextButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Foto lain'),
            ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 300),
        child: switch (_phase) {
          _Phase.pick => _buildPick(context),
          _Phase.analyzing => _buildAnalyzing(context),
          _Phase.result => _buildResult(context),
          _Phase.unrecognized || _Phase.error => _buildError(context),
        },
      ),
      bottomNavigationBar: _phase == _Phase.result && (_detection?.isFood ?? false)
          ? _buildSaveBar(context)
          : null,
    );
  }

  Widget _buildPick(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: const ValueKey('pick'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        Container(
          height: 220,
          decoration: BoxDecoration(
            gradient: AppColors.coachGradient,
            borderRadius: BorderRadius.circular(28),
          ),
          child: Stack(
            children: [
              Positioned(
                right: -30,
                top: -30,
                child: Container(
                  width: 150,
                  height: 150,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    const Icon(Icons.document_scanner_rounded, color: Colors.white, size: 44),
                    const SizedBox(height: 12),
                    Text(
                      'Foto, lalu kenali makanannya',
                      style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Makanan umum dikenali langsung di HP-mu, lalu kalorinya dihitung dari porsi standar.',
                      style: TextStyle(color: Colors.white70, height: 1.4),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => _pick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text('Ambil foto'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galeri'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('Tips foto yang akurat', style: theme.textTheme.titleSmall),
        const SizedBox(height: 10),
        const _Tip(icon: Icons.wb_sunny_outlined, text: 'Gunakan cahaya yang terang, hindari bayangan.'),
        const _Tip(icon: Icons.crop_free_rounded, text: 'Ambil dari atas dan pastikan seluruh piring terlihat.'),
        const _Tip(icon: Icons.restaurant_rounded, text: 'Satu piring per foto, makanan tidak tertutup tangan atau alat makan.'),
        const SizedBox(height: 8),
        Text(
          'Makanan umum dikenali langsung di perangkatmu; foto tidak dikirim ke server. '
          'Jika belum dikenali, kamu bisa memilihnya dari database makanan.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildImagePreview({double height = 220}) {
    final image = _image;
    if (image == null) return const SizedBox.shrink();
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Image.memory(image, height: height, width: double.infinity, fit: BoxFit.cover),
    );
  }

  Widget _buildAnalyzing(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: const ValueKey('analyzing'),
      padding: const EdgeInsets.all(20),
      children: [
        Stack(
          children: [
            _buildImagePreview(height: 280),
            const Positioned.fill(child: _ScanOverlay()),
          ],
        ),
        const SizedBox(height: 24),
        Center(child: Text('Mengenali makananmu…', style: theme.textTheme.titleMedium)),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Mengenali makanan di perangkat dan menghitung gizinya.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _buildError(BuildContext context) {
    final unrecognized = _phase == _Phase.unrecognized;
    return ListView(
      key: const ValueKey('error'),
      padding: const EdgeInsets.all(20),
      children: [
        if (_image != null) _buildImagePreview(height: 180),
        EmptyState(
          icon: unrecognized ? Icons.search_rounded : Icons.error_outline_rounded,
          title: unrecognized ? 'Belum dikenali' : 'Foto tidak bisa dipakai',
          message: _error,
          action: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              FilledButton.icon(
                onPressed: () => _openFoodSearch(replace: true),
                icon: const Icon(Icons.search_rounded),
                label: const Text('Cari di database'),
              ),
              OutlinedButton(onPressed: _reset, child: const Text('Foto lain')),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildResult(BuildContext context) {
    final theme = Theme.of(context);
    final detection = _detection!;
    return ListView(
      key: const ValueKey('result'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _buildImagePreview(height: 180),
        const SizedBox(height: 14),
        if (!detection.isFood)
          EmptyState(
            icon: Icons.no_food_rounded,
            title: 'Tidak ada makanan terdeteksi',
            message: detection.notes.isEmpty
                ? 'Coba foto makanan dengan lebih jelas.'
                : detection.notes,
          )
        else ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${detection.items.length} makanan terdeteksi',
                  style: theme.textTheme.titleMedium,
                ),
              ),
              const Icon(Icons.offline_bolt_rounded, size: 18, color: AppColors.coach),
            ],
          ),
          if (detection.notes.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(detection.notes, style: theme.textTheme.bodySmall),
          ],
          const SizedBox(height: 12),
          for (final item in _items)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _DetectedItemCard(
                state: item,
                onChanged: () => setState(() {}),
              ),
            ),
          _OnDeviceInfoCard(onAddMore: () => _openFoodSearch(replace: false)),
          const SizedBox(height: 14),
          const SizedBox(height: 4),
          Text('Waktu makan', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
          const SizedBox(height: 12),
          Text(
            'Pengenalan otomatis bisa keliru. Periksa makanan dan porsinya sebelum menyimpan.',
            style: theme.textTheme.bodySmall,
          ),
        ],
      ],
    );
  }

  Widget _buildSaveBar(BuildContext context) {
    final theme = Theme.of(context);
    final total = _total;
    final count = _items.where((item) => item.selected).length;
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: theme.cardTheme.color,
          border: Border(top: BorderSide(color: theme.colorScheme.outlineVariant)),
        ),
        child: Row(
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${formatThousands(total.calories)} kkal',
                  style: theme.textTheme.titleLarge?.copyWith(color: theme.colorScheme.primary),
                ),
                Text(
                  'P${total.protein.round()} · K${total.carbs.round()} · L${total.fat.round()} g',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            const SizedBox(width: 16),
            Expanded(
              child: FilledButton.icon(
                onPressed: count == 0 ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: Text('Simpan $count item'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetectedItemCard extends StatelessWidget {
  final _ItemState state;
  final VoidCallback onChanged;

  const _DetectedItemCard({required this.state, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final item = state.item;
    final nutrition = state.nutrition;
    final maxGrams = (item.estimatedGrams * 3).clamp(100, 1500).toDouble();
    final confidenceColor = switch (item.confidence) {
      'tinggi' => AppColors.brand,
      'rendah' => scheme.error,
      _ => AppColors.carbs,
    };

    return Card(
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 200),
        opacity: state.selected ? 1 : 0.55,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 6, 14, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Checkbox(
                    value: state.selected,
                    onChanged: (value) {
                      state.selected = value ?? false;
                      onChanged();
                    },
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(item.name, style: theme.textTheme.titleSmall),
                        if (item.portionDescription.isNotEmpty)
                          Text(item.portionDescription, style: theme.textTheme.bodySmall),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: confidenceColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      'Yakin ${item.confidence}',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700,
                        color: confidenceColor,
                      ),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Row(
                  children: [
                    Text(
                      '${formatThousands(nutrition.calories)} kkal',
                      style: TextStyle(fontWeight: FontWeight.w800, color: scheme.primary, fontSize: 16),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'P${nutrition.protein.round()} · K${nutrition.carbs.round()} · L${nutrition.fat.round()} g',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    Text(
                      '${state.grams.round()} g',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
              Slider(
                value: state.grams.clamp(10, maxGrams),
                min: 10,
                max: maxGrams,
                onChanged: state.selected
                    ? (value) {
                        state.grams = (value / 5).round() * 5.0;
                        onChanged();
                      }
                    : null,
              ),
              if (state.match != null)
                Padding(
                  padding: const EdgeInsets.only(left: 12),
                  child: Row(
                    children: [
                      Icon(Icons.dataset_linked_outlined, size: 16, color: scheme.onSurfaceVariant),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Pakai data PureFit: ${state.match!.name} (${state.match!.caloriesPer100.round()} kkal/100 g)',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                      Switch(
                        value: state.useMatch,
                        onChanged: state.selected
                            ? (value) {
                                state.useMatch = value;
                                onChanged();
                              }
                            : null,
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Info di bawah hasil: porsi standar + tambah makanan yang terlewat.
class _OnDeviceInfoCard extends StatelessWidget {
  final VoidCallback onAddMore;

  const _OnDeviceInfoCard({required this.onAddMore});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.coach.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.coach.withValues(alpha: 0.22)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.offline_bolt_rounded, size: 18, color: AppColors.coach),
              const SizedBox(width: 8),
              Expanded(
                child: Text('Dikenali di perangkat', style: theme.textTheme.titleSmall),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'Porsi memakai ukuran standar, geser untuk menyesuaikan. '
            'Ada makanan yang belum terdeteksi? Tambahkan dari database.',
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: onAddMore,
            icon: const Icon(Icons.add_rounded, size: 18),
            label: const Text('Tambah dari database'),
          ),
        ],
      ),
    );
  }
}

class _Tip extends StatelessWidget {
  final IconData icon;
  final String text;

  const _Tip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        children: [
          IconBadge(icon: icon, color: AppColors.coach, size: 34),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: const TextStyle(fontSize: 13.5))),
        ],
      ),
    );
  }
}

/// Garis pemindai yang bergerak naik-turun di atas foto.
class _ScanOverlay extends StatefulWidget {
  const _ScanOverlay();

  @override
  State<_ScanOverlay> createState() => _ScanOverlayState();
}

class _ScanOverlayState extends State<_ScanOverlay> with SingleTickerProviderStateMixin {
  late final AnimationController _controller =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))
        ..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: Container(
        color: Colors.black.withValues(alpha: 0.25),
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            return Align(
              alignment: Alignment(0, -1 + 2 * _controller.value),
              child: Container(
                height: 3,
                margin: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(3),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.coach.withValues(alpha: 0.9),
                      blurRadius: 16,
                      spreadRadius: 4,
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
