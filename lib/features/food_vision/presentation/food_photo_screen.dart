import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:purefit/core/demo/demo_mode.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/domain/food_search.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';
import 'package:purefit/features/food_vision/data/food_vision_repository.dart';
import 'package:purefit/features/food_vision/data/on_device_food_detector.dart';
import 'package:purefit/features/food_vision/domain/food_detection.dart';
import 'package:purefit/features/food_vision/domain/on_device_detection.dart';

/// Foto makanan → deteksi (di perangkat, atau AI di server) → koreksi porsi
/// → simpan ke catatan.
///
/// Makanan umum dikenali langsung di perangkat (model D-FINE, tanpa internet).
/// Jika model ragu atau melihat hidangan campuran, foto dianalisis AI di
/// server (Claude) yang juga memperkirakan porsi; pengguna juga bisa memintanya.
class FoodPhotoScreen extends ConsumerStatefulWidget {
  final String mealType;

  const FoodPhotoScreen({super.key, required this.mealType});

  @override
  ConsumerState<FoodPhotoScreen> createState() => _FoodPhotoScreenState();
}

enum _Phase { pick, analyzing, result, error }

/// Asal hasil yang sedang ditampilkan.
enum _Source { onDevice, ai }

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
  final _noteController = TextEditingController();
  late String _mealType = widget.mealType;
  _Phase _phase = _Phase.pick;
  Uint8List? _image;
  String _mediaType = 'image/jpeg';
  FoodDetection? _detection;
  _Source _source = _Source.ai;
  List<_ItemState> _items = const [];
  String? _error;

  static final Map<String, FoodItem> _foodsById = {
    for (final food in indonesianFoods) food.id: food,
  };

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  static String _mediaTypeFor(XFile file) {
    final mime = file.mimeType;
    if (mime != null && mime.startsWith('image/')) return mime;
    final path = file.name.toLowerCase();
    if (path.endsWith('.png')) return 'image/png';
    if (path.endsWith('.webp')) return 'image/webp';
    return 'image/jpeg';
  }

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
      setState(() {
        _image = bytes;
        _mediaType = _mediaTypeFor(file);
      });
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

  /// Deteksi di perangkat dulu; AI di server jika perlu.
  Future<void> _analyze() async {
    final image = _image;
    if (image == null) return;
    // Catatan untuk AI (mis. "nasinya setengah porsi") hanya dipahami AI di
    // server, jadi langsung ke sana jika tersedia.
    if (_noteController.text.trim().isNotEmpty &&
        ref.read(foodVisionRepositoryProvider) != null) {
      await _analyzeWithAi();
      return;
    }
    setState(() {
      _phase = _Phase.analyzing;
      _error = null;
    });

    final onDevice = await _detectOnDevice(image);
    if (!mounted) return;
    if (onDevice != null && !onDevice.needsFullAnalysis) {
      _showOnDevice(onDevice);
      return;
    }

    if (ref.read(foodVisionRepositoryProvider) != null) {
      await _analyzeWithAi();
      return;
    }
    // Tanpa server (Mode Demo / belum terhubung): tampilkan yang dikenali saja.
    if (onDevice != null && onDevice.items.isNotEmpty) {
      _showOnDevice(onDevice);
      return;
    }
    setState(() {
      _phase = _Phase.error;
      final reason = onDevice == null
          ? 'Pengenal makanan di perangkat belum tersedia di sini.'
          : onDevice.mixedDishes.isNotEmpty
              ? '${onDevice.mixedDishes.join(', ')} perlu dirinci oleh AI di server.'
              : 'Makanan di foto ini belum dikenali di perangkat.';
      _error = ref.read(demoModeProvider)
          ? '$reason Analisis AI lengkap belum tersedia di Mode Demo.'
          : '$reason Server belum terhubung, coba lagi nanti.';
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
      _source = _Source.onDevice;
      _detection = detection;
      _items = [
        for (final item in detection.items)
          _ItemState(item, _foodsById[item.foodId], useMatch: true),
      ];
      _phase = _Phase.result;
    });
  }

  /// Analisis lengkap oleh AI di server (porsi & rincian lauk).
  Future<void> _analyzeWithAi() async {
    final image = _image;
    final repository = ref.read(foodVisionRepositoryProvider);
    if (image == null || repository == null) return;
    setState(() {
      _phase = _Phase.analyzing;
      _error = null;
    });
    try {
      final detection = await repository.analyze(image, _mediaType, note: _noteController.text);
      if (!mounted) return;
      setState(() {
        _source = _Source.ai;
        _detection = detection;
        _items = [
          for (final item in detection.items)
            _ItemState(item, FoodSearch.bestMatch(indonesianFoods, item.name)),
        ];
        _phase = _Phase.result;
      });
    } on FoodVisionException catch (error) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = error.message;
      });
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
          if (_phase == _Phase.result || _phase == _Phase.error)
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
          _Phase.error => _buildError(context),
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
                      'Foto, lalu biarkan AI menghitung',
                      style: theme.textTheme.titleLarge?.copyWith(color: Colors.white),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'AI mengenali makanan di piringmu dan memperkirakan porsi serta kalorinya.',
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
        const SizedBox(height: 16),
        TextField(
          controller: _noteController,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'Catatan untuk AI (opsional)',
            hintText: 'Misal: nasinya setengah porsi, ayam tanpa kulit',
            prefixIcon: Icon(Icons.sticky_note_2_outlined),
            counterText: '',
          ),
        ),
        const SizedBox(height: 18),
        Text('Tips foto yang akurat', style: theme.textTheme.titleSmall),
        const SizedBox(height: 10),
        const _Tip(icon: Icons.wb_sunny_outlined, text: 'Gunakan cahaya yang terang, hindari bayangan.'),
        const _Tip(icon: Icons.crop_free_rounded, text: 'Ambil dari atas dan pastikan seluruh piring terlihat.'),
        const _Tip(icon: Icons.restaurant_rounded, text: 'Sendok atau tangan di foto membantu AI menebak ukuran porsi.'),
        const SizedBox(height: 8),
        Text(
          'Makanan umum dikenali langsung di perangkatmu. Jika belum dikenali, foto '
          'dikirim ke server PureFit untuk dianalisis AI dan tidak disimpan.',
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
        Center(child: Text('Menganalisis makananmu…', style: theme.textTheme.titleMedium)),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Mengenali makanan, menebak porsi, dan menghitung gizinya.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }

  Widget _buildError(BuildContext context) {
    return ListView(
      key: const ValueKey('error'),
      padding: const EdgeInsets.all(20),
      children: [
        if (_image != null) _buildImagePreview(height: 180),
        EmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Analisis belum berhasil',
          message: _error,
          action: Wrap(
            spacing: 8,
            children: [
              if (_image != null)
                FilledButton.icon(
                  onPressed: _analyze,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Coba lagi'),
                ),
              OutlinedButton(onPressed: _reset, child: const Text('Pilih foto lain')),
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
              Icon(
                _source == _Source.onDevice
                    ? Icons.offline_bolt_rounded
                    : Icons.auto_awesome_rounded,
                size: 18,
                color: AppColors.coach,
              ),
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
          if (_source == _Source.onDevice) ...[
            _FullAnalysisCard(
              onAnalyze: ref.watch(foodVisionRepositoryProvider) == null ? null : _analyzeWithAi,
            ),
            const SizedBox(height: 14),
          ],
          const SizedBox(height: 4),
          Text('Waktu makan', style: theme.textTheme.titleSmall),
          const SizedBox(height: 8),
          MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
          const SizedBox(height: 12),
          Text(
            _source == _Source.onDevice
                ? 'Pengenalan otomatis bisa keliru. Periksa makanan dan porsinya sebelum menyimpan.'
                : 'Estimasi AI bisa meleset. Periksa dan sesuaikan porsinya sebelum menyimpan.',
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

/// Ajakan analisis AI lengkap di bawah hasil deteksi di perangkat.
class _FullAnalysisCard extends StatelessWidget {
  /// Null jika server tidak tersedia (misalnya Mode Demo).
  final VoidCallback? onAnalyze;

  const _FullAnalysisCard({required this.onAnalyze});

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
            onAnalyze == null
                ? 'Porsi memakai ukuran standar. Analisis AI lengkap (porsi & lauk) butuh akun dan internet.'
                : 'Porsi memakai ukuran standar. Mau porsi dan lauk yang lebih rinci?',
            style: theme.textTheme.bodySmall?.copyWith(height: 1.4),
          ),
          if (onAnalyze != null) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onAnalyze,
              icon: const Icon(Icons.auto_awesome_rounded, size: 18),
              label: const Text('Analisis lengkap dengan AI'),
            ),
          ],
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
