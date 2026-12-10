import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:purefit/core/theme/app_theme.dart';
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/core/widgets/food_photo.dart';
import 'package:purefit/features/calorie_tracker/presentation/calorie_providers.dart';
import 'package:purefit/features/food_database/data/food_repository.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_database/domain/food_search.dart';
import 'package:purefit/features/food_database/presentation/widgets/meal_type_selector.dart';
import 'package:purefit/features/food_scanner/data/food_scanner.dart';
import 'package:purefit/features/food_scanner/domain/scan_result.dart';

/// Warna outline tiap makanan di foto (berurutan). Teks label putih: kontras >= 4,5:1.
const scanColors = [
  Color(0xFF2563EB),
  Color(0xFFB93A0A),
  Color(0xFF8A5A00),
  Color(0xFF047857),
  Color(0xFF7C3AED),
  Color(0xFFBE185D),
  Color(0xFF0E7490),
  Color(0xFF4338CA),
];

enum _Phase { pick, scanning, result, empty, error }

/// Pindai makanan: foto → model di HP menandai setiap makanan (outline),
/// menghitung beratnya dari porsi standar, dan langsung menghitung kalori.
///
/// Makanan yang terlewat model bisa ditambahkan dari daftar bawaan, langsung
/// sebesar 1 porsi standar; porsinya diubah dengan tombol yang sama (½×/1×/
/// 1½×/2× atau jumlah potong), tidak pernah dengan mengetik gram. Pengguna
/// juga bisa mengganti ke tebakan model berikutnya atau menghapus item yang
/// salah. Foto tidak pernah dikirim ke server.
class FoodScanScreen extends ConsumerStatefulWidget {
  final String mealType;

  /// Untuk test / berbagi foto: langsung pindai foto ini.
  final Uint8List? initialImage;

  const FoodScanScreen({super.key, required this.mealType, this.initialImage});

  @override
  ConsumerState<FoodScanScreen> createState() => _FoodScanScreenState();
}

class _FoodScanScreenState extends ConsumerState<FoodScanScreen> {
  final _picker = ImagePicker();
  _Phase _phase = _Phase.pick;
  Uint8List? _image;
  ScanResult? _result;
  List<ScanItem> _items = [];
  late String _mealType = widget.mealType;
  String? _error;

  /// Pemilih foto sedang terbuka: ketukan kedua diabaikan (kalau tidak,
  /// image_picker melempar "already_active" dan muncul pesan izin palsu).
  bool _picking = false;

  /// Hasil kosong karena pengguna menghapus semua item, bukan karena model.
  bool _removedAll = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initialImage;
    if (initial != null) {
      _image = initial;
      WidgetsBinding.instance.addPostFrameCallback((_) => _scan());
    } else if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      _recoverLostPhoto();
    }
  }

  /// Android bisa menutup aplikasi saat kamera terbuka (RAM kecil). Foto yang
  /// sudah diambil dipulihkan di sini saat layar pindai dibuka lagi.
  Future<void> _recoverLostPhoto() async {
    try {
      final lost = await _picker.retrieveLostData();
      final file = lost.file;
      if (lost.isEmpty || file == null || !mounted || _phase != _Phase.pick) return;
      final bytes = await file.readAsBytes();
      if (!mounted || _phase != _Phase.pick) return;
      setState(() => _image = bytes);
      await _scan();
    } catch (_) {
      // Tidak ada foto tertinggal, atau plugin tidak tersedia (tes): tetap di layar pilih foto.
    }
  }

  Future<void> _pick(ImageSource source) async {
    if (_picking) return;
    _picking = true;
    try {
      final file = await _picker.pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      if (file == null || !mounted) return;
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      setState(() => _image = bytes);
      await _scan();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = source == ImageSource.camera
            ? 'Kamera tidak bisa dibuka. Pastikan izin kamera sudah diberikan.'
            : 'Foto tidak bisa dibuka. Coba pilih foto lain.';
      });
    } finally {
      _picking = false;
    }
  }

  Future<void> _scan() async {
    final image = _image;
    if (image == null) return;
    setState(() {
      _phase = _Phase.scanning;
      _error = null;
      _removedAll = false;
    });
    try {
      final result = await ref.read(foodScannerProvider).scan(image);
      if (!mounted) return;
      setState(() {
        _result = result;
        _items = List.of(result.items);
        _phase = result.items.isEmpty ? _Phase.empty : _Phase.result;
      });
    } on FoodScannerUnavailable catch (e) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _phase = _Phase.error;
        _error = 'Foto ini tidak bisa dipindai. Coba foto lain.';
      });
    }
  }

  void _reset() => setState(() {
    _phase = _Phase.pick;
    _image = null;
    _result = null;
    _items = [];
    _error = null;
    _removedAll = false;
  });

  NutritionValues get _total => totalOf(_items);

  List<ScanItem> get _included => [
    for (final i in _items)
      if (i.included) i,
  ];

  void _save() {
    final included = _included;
    if (included.isEmpty) return;
    final notifier = ref.read(trackingProvider.notifier);
    for (final item in included) {
      final n = item.nutrition;
      notifier.addFoodLog(
        name: item.food.name,
        calories: n.calories.round(),
        protein: n.protein.round(),
        carbs: n.carbs.round(),
        fat: n.fat.round(),
        mealType: _mealType,
        amount: item.grams,
        unit: item.food.unit,
        foodItemId: item.food.id,
        source: item.isManual ? 'database' : 'ai_photo',
      );
    }
    final messenger = ScaffoldMessenger.of(context);
    final count = included.length;
    final kcal = _total.calories;
    Navigator.of(context).pop();
    messenger.showSnackBar(
      SnackBar(
        content: Text(
          '$count makanan (${formatThousands(kcal)} kkal) ditambahkan ke ${MealType.byKey(_mealType).label}.',
        ),
      ),
    );
  }

  Future<void> _openItem(int index) async {
    final result = _result;
    final spec = ref.read(foodScannerProvider).spec;
    if (result == null) return;
    final item = _items[index];
    final updated = await showModalBottomSheet<_ItemEdit>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ItemSheet(
        item: item,
        color: scanColors[index % scanColors.length],
        swap: (food) => spec == null ? item.copyWith(food: food, grams: food.servingSize) : swapFood(item, food, spec),
      ),
    );
    if (updated == null || !mounted) return;
    setState(() {
      if (updated.remove) {
        _items.removeAt(index);
        if (_items.isEmpty) {
          _phase = _Phase.empty;
          _removedAll = true;
        }
        return;
      }
      // Sudah dicek pengguna -> ikut dihitung.
      _items[index] = updated.item!.copyWith(included: true);
    });
  }

  Future<void> _addMissed() async {
    final food = await showModalBottomSheet<FoodItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => const _AddFoodSheet(),
    );
    if (food == null || !mounted) return;
    setState(() {
      _items.add(manualScanItem(food, ref.read(foodScannerProvider).spec));
      _phase = _Phase.result;
      _removedAll = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Pindai Makanan'),
        actions: [
          if (_phase != _Phase.pick && _phase != _Phase.scanning)
            TextButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Foto lain'),
            ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: const Duration(milliseconds: 250),
        child: switch (_phase) {
          _Phase.pick => _PickView(onPick: _pick),
          _Phase.scanning => _ScanningView(image: _image!),
          _Phase.result => _buildResult(context),
          _Phase.empty => _MessageView(
            key: const ValueKey('empty'),
            image: _image,
            icon: Icons.no_food_outlined,
            title: _removedAll ? 'Semua makanan dihapus dari hasil' : 'Tidak ada makanan yang terdeteksi',
            message: _removedAll
                ? 'Tidak ada yang disimpan. Ambil foto lain jika ingin memindai lagi.'
                : 'Pastikan makanan terlihat jelas dari atas dengan cahaya yang cukup, lalu coba lagi.',
            onRetry: _reset,
            onAdd: _addMissed,
          ),
          _Phase.error => _MessageView(
            key: const ValueKey('error'),
            image: _image,
            icon: Icons.error_outline_rounded,
            title: 'Belum bisa memindai',
            message: _error ?? 'Terjadi kesalahan.',
            onRetry: _reset,
          ),
        },
      ),
      bottomNavigationBar: _phase == _Phase.result ? _buildSaveBar(context) : null,
    );
  }

  Widget _buildResult(BuildContext context) {
    final theme = Theme.of(context);
    final result = _result!;
    final total = _total;
    final anyGuess = _items.any((i) => !i.confident);
    return ListView(
      key: const ValueKey('result'),
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        ScanOverlayImage(
          image: _image!,
          width: result.imageWidth,
          height: result.imageHeight,
          items: _items,
          onTapItem: _openItem,
        ),
        const SizedBox(height: 10),
        TileTheme.hero(context, _TotalCard(total: total, count: _items.length, included: _included.length)),
        const SizedBox(height: 8),
        MacroTiles(
          values: {
            'protein': '${total.protein.round()}',
            'carbs': '${total.carbs.round()}',
            'fat': '${total.fat.round()}',
          },
        ),
        const SizedBox(height: 10),
        Text('Makanan di foto', style: theme.textTheme.titleSmall),
        const SizedBox(height: 6),
        for (var i = 0; i < _items.length; i++)
          _ItemTile(
            item: _items[i],
            color: scanColors[i % scanColors.length],
            onTap: () => _openItem(i),
            onIncluded: (v) => setState(() => _items[i] = _items[i].copyWith(included: v)),
          ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: _addMissed,
          icon: const Icon(Icons.add_rounded),
          label: const Text('Tambah makanan yang terlewat'),
        ),
        const SizedBox(height: 8),
        Text(
          [
            'Berat memakai porsi standar. Makanan per potong (telur, tempe, ayam, dll.) '
                'dihitung dari jumlah potong yang terlihat.',
            if (anyGuess)
              'Item bertanda "perkiraan" kurang pasti dan belum dihitung: centang jika benar, '
                  'atau ketuk untuk mengganti tebakan.',
            'Ketuk makanan untuk mengubah porsi.',
          ].join(' '),
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _buildSaveBar(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            MealTypeSelector(value: _mealType, onChanged: (v) => setState(() => _mealType = v)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: _included.isEmpty ? null : _save,
                icon: const Icon(Icons.check_rounded),
                label: Text('Simpan · ${formatThousands(_total.calories)} kkal'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Foto + outline berwarna tiap makanan + label nama & kalori.
class ScanOverlayImage extends StatelessWidget {
  final Uint8List image;
  final int width;
  final int height;
  final List<ScanItem> items;
  final ValueChanged<int>? onTapItem;

  const ScanOverlayImage({
    super.key,
    required this.image,
    required this.width,
    required this.height,
    required this.items,
    this.onTapItem,
  });

  int? _hit(Offset local, Size size) {
    if (size.isEmpty) return null;
    int? best;
    var bestArea = double.infinity;
    for (var i = 0; i < items.length; i++) {
      final d = items[i].detection;
      if (d == null) continue;
      final x = (local.dx / size.width * d.maskSize).floor().clamp(0, d.maskSize - 1);
      final y = (local.dy / size.height * d.maskSize).floor().clamp(0, d.maskSize - 1);
      if (d.mask[y * d.maskSize + x] != 0 && d.area < bestArea) {
        best = i;
        bestArea = d.area;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) {
    final aspect = (width > 0 && height > 0) ? width / height : 1.0;
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: AspectRatio(
        aspectRatio: aspect.clamp(0.5, 2.0),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            return GestureDetector(
              onTapUp: onTapItem == null
                  ? null
                  : (details) {
                      final hit = _hit(details.localPosition, size);
                      if (hit != null) onTapItem!(hit);
                    },
              child: Stack(
                fit: StackFit.expand,
                children: [
                  Image.memory(image, fit: BoxFit.fill, gaplessPlayback: true),
                  CustomPaint(painter: _MaskPainter(items)),
                  ...() {
                    final idx = [
                      for (var i = 0; i < items.length; i++)
                        if (items[i].detection != null) i,
                    ];
                    final maxTop = size.height - 28;
                    final tops = spreadLabelTops([
                      for (final i in idx)
                        (items[i].detection!.y0 * size.height).clamp(4.0, maxTop),
                    ], maxTop);
                    return [
                      for (var k = 0; k < idx.length; k++)
                        Positioned(
                          left: (items[idx[k]].detection!.x0 * size.width)
                              .clamp(4.0, size.width - 120),
                          top: tops[k],
                          child: _Label(
                              item: items[idx[k]],
                              color: scanColors[idx[k] % scanColors.length]),
                        ),
                    ];
                  }(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _MaskPainter extends CustomPainter {
  final List<ScanItem> items;
  _MaskPainter(this.items);

  @override
  void paint(Canvas canvas, Size size) {
    for (var i = 0; i < items.length; i++) {
      final d = items[i].detection;
      if (d == null) continue;
      final cw = size.width / d.maskSize, ch = size.height / d.maskSize;
      final fill = Path();
      for (var y = 0; y < d.maskSize; y++) {
        var x = 0;
        while (x < d.maskSize) {
          if (d.mask[y * d.maskSize + x] == 0) {
            x++;
            continue;
          }
          final start = x;
          while (x < d.maskSize && d.mask[y * d.maskSize + x] != 0) {
            x++;
          }
          fill.addRect(Rect.fromLTRB(start * cw, y * ch, x * cw, (y + 1) * ch));
        }
      }
      final color = scanColors[i % scanColors.length];
      canvas.drawPath(fill, Paint()..color = color.withValues(alpha: 0.38));
    }
  }

  @override
  bool shouldRepaint(_MaskPainter old) => old.items != items;
}

class _Label extends StatelessWidget {
  final ScanItem item;
  final Color color;
  const _Label({required this.item, required this.color});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
      child: Text(
        '${item.food.name.split(' (').first} · ${formatThousands(item.nutrition.calories)} kkal',
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w500),
      ),
    );
  }
}

class _TotalCard extends StatelessWidget {
  final NutritionValues total;
  final int count;
  final int included;
  const _TotalCard({required this.total, required this.count, required this.included});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      children: [
        Card(
          color: scheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatThousands(total.calories)} kkal',
                        style: theme.textTheme.headlineSmall?.copyWith(color: scheme.primary),
                      ),
                      Text(
                        included == count ? '$count makanan dihitung' : '$included dari $count makanan dihitung',
                        style: theme.textTheme.bodySmall?.copyWith(color: scheme.onPrimaryContainer),
                      ),
                      if (included < count)
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.check_box_outlined, size: 16, color: scheme.onPrimaryContainer),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(
                                  'Centang makanan yang benar untuk menghitung.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: scheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                CircleAvatar(
                  radius: 20,
                  backgroundColor: scheme.surface,
                  child: Icon(Icons.local_fire_department_rounded, color: scheme.onSurface),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _ItemTile extends StatelessWidget {
  final ScanItem item;
  final Color color;
  final VoidCallback onTap;
  final ValueChanged<bool> onIncluded;
  const _ItemTile({required this.item, required this.color, required this.onTap, required this.onIncluded});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: ListTile(
        onTap: onTap,
        // Warna kotak = warna outline makanan ini di foto.
        leading: Checkbox(
          value: item.included,
          onChanged: (v) => onIncluded(v ?? false),
          activeColor: color,
          side: BorderSide(color: color, width: 2),
          semanticLabel: 'Hitung ${item.food.name}',
        ),
        title: Text(item.food.name),
        subtitle: Wrap(
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('± ${formatThousands(item.grams)} ${item.food.unit}'),
            if (item.isManual) const _Tag('ditambahkan') else if (!item.confident) const _Tag('perkiraan'),
            if (!item.mergePieces && item.grams % item.food.servingSize == 0)
              _Tag(_pieceText(item.food, item.grams ~/ item.food.servingSize)),
          ],
        ),
        trailing: Text(
          '${formatThousands(item.nutrition.calories)} kkal',
          style: item.included
              ? theme.textTheme.titleSmall
              : theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  decoration: TextDecoration.lineThrough,
                ),
        ),
      ),
    );
  }
}

final _stepLabels = <double, String>{0.5: '½×', 1.0: '1×', 1.5: '1½×', 2.0: '2×'};

/// "3 potong" untuk porsi "1 potong"; "2 × 1/2 buah" untuk porsi lain.
String _pieceText(FoodItem food, int count) {
  final label = food.servingLabel;
  return label.startsWith('1 ') ? '$count ${label.substring(2)}' : '$count × $label';
}

class _Tag extends StatelessWidget {
  final String text;
  const _Tag(this.text);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(8)),
      child: Text(text, style: TextStyle(fontSize: 11, color: scheme.onSecondaryContainer)),
    );
  }
}

class _ItemEdit {
  final ScanItem? item;
  final bool remove;
  const _ItemEdit({this.item, this.remove = false});
}

/// Ubah satu item: ganti ke tebakan model lain, geser porsi, atau hapus.
class _ItemSheet extends StatefulWidget {
  final ScanItem item;
  final Color color;

  /// Item yang sama dengan makanan lain: porsi dihitung ulang.
  final ScanItem Function(FoodItem food) swap;
  const _ItemSheet({required this.item, required this.color, required this.swap});

  @override
  State<_ItemSheet> createState() => _ItemSheetState();
}

class _ItemSheetState extends State<_ItemSheet> {
  late ScanItem _item = widget.item;

  FoodItem get _food => _item.food;
  double get _grams => _item.grams;

  /// Pilihan cepat (kelipatan porsi standar): ½/1/1½/2 untuk hidangan, 1-4 potong untuk makanan per potong.
  List<double> get _steps => _item.mergePieces ? const [0.5, 1, 1.5, 2] : const [1, 2, 3, 4];

  double get _max => math.max(_grams, _food.servingSize * 4);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final choices = [widget.item.food, ...widget.item.alternatives];
    final nutrition = _food.nutritionFor(_grams);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(radius: 8, backgroundColor: widget.color),
                const SizedBox(width: 10),
                Expanded(child: Text(_food.name, style: theme.textTheme.titleLarge)),
              ],
            ),
            if (choices.length > 1) ...[
              const SizedBox(height: 14),
              Text('Bukan ini? Pilih tebakan lain', style: theme.textTheme.titleSmall),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final f in choices)
                    ChoiceChip(
                      label: Text(f.name),
                      selected: f.id == _food.id,
                      onSelected: (_) => setState(() {
                        _item = f.id == widget.item.food.id ? widget.item : widget.swap(f);
                      }),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Text(
              'Porsi: ${formatThousands(_grams)} ${_food.unit} · ${formatThousands(nutrition.calories)} kkal',
              style: theme.textTheme.titleSmall,
            ),
            Wrap(
              spacing: 8,
              children: [
                for (final k in _steps)
                  ChoiceChip(
                    label: Text(_item.mergePieces ? _stepLabels[k]! : _pieceText(_food, k.round())),
                    selected: _grams == _food.servingSize * k,
                    onSelected: (_) => setState(() => _item = _item.copyWith(grams: _food.servingSize * k)),
                  ),
              ],
            ),
            Slider(
              value: _grams.clamp(5, _max).toDouble(),
              min: 5,
              max: _max,
              divisions: ((_max - 5) / 5).round().clamp(1, 400),
              label: '${formatThousands(_grams)} ${_food.unit}',
              onChanged: (v) => setState(() => _item = _item.copyWith(grams: (v / 5).round() * 5.0)),
            ),
            Text('1 porsi standar = ${_food.servingDescription}', style: theme.textTheme.bodySmall),
            const SizedBox(height: 12),
            OverflowBar(
              alignment: MainAxisAlignment.spaceBetween,
              overflowAlignment: OverflowBarAlignment.end,
              overflowSpacing: 8,
              children: [
                TextButton.icon(
                  onPressed: () => Navigator.pop(context, const _ItemEdit(remove: true)),
                  icon: Icon(Icons.delete_outline_rounded, color: theme.colorScheme.error),
                  label: Text('Hapus dari hasil', style: TextStyle(color: theme.colorScheme.error)),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, _ItemEdit(item: _item)),
                  child: const Text('Terapkan'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _PickView extends StatelessWidget {
  final ValueChanged<ImageSource> onPick;
  const _PickView({required this.onPick});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: const ValueKey('pick'),
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(28),
          child: CustomPaint(
            foregroundPainter: const _CornerPainter(Colors.white),
            child: const FoodPhoto(asset: PhotoBackdrop.nasi, height: 248),
          ),
        ),
        const SizedBox(height: 20),
        Text('Foto, langsung terhitung', style: theme.textTheme.headlineMedium),
        const SizedBox(height: 6),
        Text(
          'Setiap makanan di piring ditandai, beratnya ditaksir, dan kalorinya dihitung langsung di HP-mu.',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: () => onPick(ImageSource.camera),
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text('Ambil foto'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => onPick(ImageSource.gallery),
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('Galeri'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Text('Tips agar hasilnya akurat', style: theme.textTheme.titleSmall),
        const SizedBox(height: 8),
        const _Tip(icon: Icons.crop_free_rounded, text: 'Foto dari atas, seluruh piring/mangkuk terlihat.'),
        const _Tip(icon: Icons.wb_sunny_outlined, text: 'Cahaya terang, hindari bayangan.'),
        const _Tip(icon: Icons.pan_tool_outlined, text: 'Makanan tidak tertutup tangan atau alat makan.'),
        const SizedBox(height: 6),
        Text('Foto diproses di perangkatmu dan tidak dikirim ke server.', style: theme.textTheme.bodySmall),
      ],
    );
  }
}

/// Empat sudut bingkai bidik kamera.
class _CornerPainter extends CustomPainter {
  final Color color;
  const _CornerPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 20.0, length = 24.0, radius = 14.0;
    final corner = Path()
      ..moveTo(inset, inset + length)
      ..lineTo(inset, inset + radius)
      ..arcToPoint(const Offset(inset + radius, inset), radius: const Radius.circular(radius))
      ..lineTo(inset + length, inset);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final (sx, sy) in [(1.0, 1.0), (-1.0, 1.0), (1.0, -1.0), (-1.0, -1.0)]) {
      canvas.save();
      canvas.translate(sx < 0 ? size.width : 0, sy < 0 ? size.height : 0);
      canvas.scale(sx, sy);
      canvas.drawPath(corner, paint);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_CornerPainter old) => old.color != color;
}

class _Tip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Tip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 10),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _ScanningView extends StatelessWidget {
  final Uint8List image;
  const _ScanningView({required this.image});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      key: const ValueKey('scanning'),
      padding: const EdgeInsets.all(20),
      children: [
        Stack(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: Image.memory(image, height: 300, width: double.infinity, fit: BoxFit.cover),
            ),
            const Positioned.fill(child: _ScanLine()),
          ],
        ),
        const SizedBox(height: 22),
        Center(child: Text('Memindai makananmu…', style: theme.textTheme.titleMedium)),
        const SizedBox(height: 6),
        Center(
          child: Text(
            'Menandai makanan dan menghitung kalorinya di perangkat.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall,
          ),
        ),
      ],
    );
  }
}

class _ScanLine extends StatefulWidget {
  const _ScanLine();

  @override
  State<_ScanLine> createState() => _ScanLineState();
}

class _ScanLineState extends State<_ScanLine> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  )..repeat(reverse: true);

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
          builder: (context, _) => Align(
            alignment: Alignment(0, -1 + 2 * _controller.value),
            child: Container(
              height: 3,
              margin: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(3)),
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  final Uint8List? image;
  final IconData icon;
  final String title;
  final String message;
  final VoidCallback onRetry;
  final VoidCallback? onAdd;

  const _MessageView({
    super.key,
    required this.image,
    required this.icon,
    required this.title,
    required this.message,
    required this.onRetry,
    this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (image != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: Image.memory(image!, height: 220, width: double.infinity, fit: BoxFit.cover),
          ),
        const SizedBox(height: 22),
        Icon(icon, size: 40, color: theme.colorScheme.primary),
        const SizedBox(height: 10),
        Text(title, textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        Text(message, textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
        const SizedBox(height: 18),
        Center(
          child: FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.photo_camera_rounded),
            label: const Text('Coba foto lain'),
          ),
        ),
        if (onAdd != null)
          Center(
            child: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: OutlinedButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Tambah makanan manual'),
              ),
            ),
          ),
      ],
    );
  }
}

/// Cari makanan bawaan (offline) untuk ditambahkan; mengembalikan [FoodItem] yang diketuk.
class _AddFoodSheet extends StatefulWidget {
  const _AddFoodSheet();

  @override
  State<_AddFoodSheet> createState() => _AddFoodSheetState();
}

class _AddFoodSheetState extends State<_AddFoodSheet> {
  String _query = '';

  static final _popular = [for (final id in FoodRepository.popularIds) ...indonesianFoods.where((f) => f.id == id)];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final empty = FoodSearch.normalize(_query).isEmpty;
    final foods = empty ? _popular : FoodSearch.search(indonesianFoods, _query, limit: 30);
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * 0.7,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Text('Tambah makanan yang terlewat', style: theme.textTheme.titleLarge),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 6),
              child: TextField(
                autofocus: true,
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Cari: sambal, kerupuk, tempe…',
                  prefixIcon: Icon(Icons.search_rounded),
                ),
              ),
            ),
            if (empty)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
                child: Text('Pilihan populer', style: theme.textTheme.labelLarge),
              ),
            Expanded(
              child: foods.isEmpty
                  ? Center(child: Text('Belum ketemu. Coba kata lain.', style: theme.textTheme.bodyMedium))
                  : ListView.builder(
                      itemCount: foods.length,
                      itemBuilder: (context, i) {
                        final f = foods[i];
                        return ListTile(
                          title: Text(f.name),
                          subtitle: Text('${f.servingDescription} · ${formatThousands(f.perServing.calories)} kkal'),
                          onTap: () => Navigator.pop(context, f),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Pushes overlapping label tops apart (at least [gap] between neighbours),
/// keeping them within [4, maxTop]. Returns one top per input, in input order.
List<double> spreadLabelTops(List<double> wanted, double maxTop, {double gap = 24}) {
  final order = List<int>.generate(wanted.length, (i) => i)
    ..sort((a, b) {
      final c = wanted[a].compareTo(wanted[b]);
      return c != 0 ? c : a.compareTo(b);
    });
  final tops = List<double>.of(wanted);
  for (var k = 1; k < order.length; k++) {
    final prev = tops[order[k - 1]];
    if (tops[order[k]] < prev + gap) tops[order[k]] = prev + gap;
  }
  for (var k = order.length - 1; k >= 0; k--) {
    var t = tops[order[k]] > maxTop ? maxTop : tops[order[k]];
    if (k + 1 < order.length) {
      final limit = tops[order[k + 1]] - gap;
      if (t > limit) t = limit;
    }
    tops[order[k]] = t < 4 ? 4 : t;
  }
  return tops;
}
