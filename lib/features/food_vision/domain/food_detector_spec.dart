/// Deskripsi model deteksi makanan di perangkat, dibaca dari
/// `assets/models/food_detector_labels.json` (dibuat oleh
/// `ml/food_detector/scripts/export_onnx.py`).
class FoodDetectorClass {
  final int index;

  /// Nama kelas di dataset training, misalnya "Nasi Goreng".
  final String name;

  /// Nama yang ditampilkan ke pengguna.
  final String label;

  /// Id makanan di database PureFit; null untuk hidangan campuran.
  final String? foodId;

  /// Hidangan campuran (misalnya nasi padang) yang perlu dirinci oleh AI.
  final bool mixedDish;

  /// Threshold khusus kelas ini; null = pakai threshold global model.
  final double? threshold;

  /// Hidangan yang biasanya sudah berisi komponen (nasi goreng, soto, gado-gado, ...).
  final bool composite;

  /// Makanan yang sering menjadi bagian hidangan komposit (nasi putih, telur, tahu, tempe).
  final bool component;

  const FoodDetectorClass({
    required this.index,
    required this.name,
    required this.label,
    this.foodId,
    this.mixedDish = false,
    this.threshold,
    this.composite = false,
    this.component = false,
  });
}

class FoodDetectorSpec {
  final String version;
  final String inputName;
  final int inputSize;
  final String logitsName;
  final String boxesName;
  final int numQueries;

  /// Skor minimum agar deteksi dianggap yakin, untuk kelas tanpa threshold sendiri.
  final double threshold;
  final List<FoodDetectorClass> classes;

  const FoodDetectorSpec({
    required this.version,
    required this.inputName,
    required this.inputSize,
    required this.logitsName,
    required this.boxesName,
    required this.numQueries,
    required this.threshold,
    required this.classes,
  });

  int get numClasses => classes.length;

  /// Threshold yang berlaku untuk kelas [label].
  double thresholdFor(int label) =>
      (label >= 0 && label < classes.length ? classes[label].threshold : null) ?? threshold;

  /// Threshold terendah (global atau per kelas); dipakai untuk menyaring deteksi mentah.
  double get minThreshold => classes.fold(
        threshold,
        (lowest, cls) => cls.threshold != null && cls.threshold! < lowest ? cls.threshold! : lowest,
      );

  factory FoodDetectorSpec.fromJson(Map<String, dynamic> json) {
    final input = (json['input'] as Map?) ?? const {};
    final outputs = (json['outputs'] as Map?) ?? const {};
    final rawClasses = json['classes'];
    if (rawClasses is! List || rawClasses.isEmpty) {
      throw const FormatException('Label model tidak berisi daftar kelas.');
    }
    final classes = [
      for (final raw in rawClasses.whereType<Map>())
        FoodDetectorClass(
          index: (raw['index'] as num).toInt(),
          name: raw['name'].toString(),
          label: (raw['label'] ?? raw['name']).toString(),
          foodId: raw['food_id']?.toString(),
          mixedDish: raw['mixed_dish'] == true,
          threshold: (raw['threshold'] as num?)?.toDouble().clamp(0.05, 0.95).toDouble(),
          composite: raw['composite'] == true,
          component: raw['component'] == true,
        ),
    ]..sort((a, b) => a.index.compareTo(b.index));
    for (var i = 0; i < classes.length; i++) {
      if (classes[i].index != i) {
        throw FormatException('Indeks kelas model tidak berurutan di posisi $i.');
      }
    }
    final threshold = (json['threshold'] as num?)?.toDouble() ?? 0.5;
    return FoodDetectorSpec(
      version: (json['version'] ?? '').toString(),
      inputName: (input['name'] ?? 'pixel_values').toString(),
      inputSize: (input['size'] as num?)?.toInt() ?? 640,
      logitsName: (outputs['logits'] ?? 'logits').toString(),
      boxesName: (outputs['boxes'] ?? 'pred_boxes').toString(),
      numQueries: (outputs['num_queries'] as num?)?.toInt() ?? 300,
      threshold: threshold.clamp(0.05, 0.95).toDouble(),
      classes: List.unmodifiable(classes),
    );
  }
}
