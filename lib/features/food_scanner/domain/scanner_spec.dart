/// Spesifikasi model pemindai makanan, dibaca dari
/// `assets/models/food_scanner_labels.json` (dibuat oleh
/// `ml/food_scanner/scripts/export_model.py`).
class ScannerClass {
  final int index;
  final String label;

  /// Id makanan di database PureFit; kosong untuk piring/mangkuk.
  final String foodId;

  /// 'food', 'plate', atau 'bowl'.
  final String kind;

  /// Rasio luas makanan ÷ luas piring/mangkuk untuk SATU porsi standar
  /// database (median dari data training). 0 = tidak diketahui.
  final double refRatio;

  /// true jika porsi standar bukan satu potong (bakso 1 mangkuk, sate
  /// 10 tusuk): semua potongan makanan ini di wadah yang sama dihitung satu
  /// item, dan [refRatio] diukur dari gabungan potongan itu.
  final bool mergePieces;

  const ScannerClass({
    required this.index,
    required this.label,
    required this.foodId,
    required this.kind,
    this.refRatio = 0,
    this.mergePieces = false,
  });

  bool get isContainer => kind != 'food';
}

class ScannerSpec {
  final String inputName;
  final int inputSize;
  final List<double> mean;
  final List<double> std;
  final String boxesName;
  final String logitsName;
  final String masksName;
  final int numQueries;

  /// Jumlah kolom logit per query (bisa lebih dari jumlah kelas).
  final int numLogits;
  final int maskSize;

  /// Skor minimum agar makanan ditampilkan sebagai "yakin".
  final double threshold;

  /// Skor minimum agar makanan tetap ditampilkan sebagai perkiraan.
  final double minScore;

  /// Skor minimum piring/mangkuk (dipakai sebagai skala porsi).
  final double containerScore;
  final List<ScannerClass> classes;

  /// Sidik isi file model (16 heksa pertama sha256). Berubah tiap model baru,
  /// supaya salinan model lama di cache perangkat dibuang.
  final String modelId;

  const ScannerSpec({
    required this.inputName,
    required this.inputSize,
    required this.mean,
    required this.std,
    required this.boxesName,
    required this.logitsName,
    required this.masksName,
    required this.numQueries,
    required this.numLogits,
    required this.maskSize,
    required this.threshold,
    required this.minScore,
    required this.containerScore,
    required this.classes,
    this.modelId = '',
  });

  factory ScannerSpec.fromJson(Map<String, dynamic> json) {
    final input = json['input'] as Map<String, dynamic>;
    final outputs = json['outputs'] as Map<String, dynamic>;
    final classes = [
      for (final c in json['classes'] as List)
        ScannerClass(
          index: (c['index'] as num).toInt(),
          label: c['label'] as String,
          foodId: (c['food_id'] as String?) ?? '',
          kind: (c['kind'] as String?) ?? 'food',
          refRatio: ((c['ref_ratio'] as num?) ?? 0).toDouble(),
          mergePieces: (c['merge_pieces'] as bool?) ?? false,
        ),
    ]..sort((a, b) => a.index.compareTo(b.index));
    for (var i = 0; i < classes.length; i++) {
      if (classes[i].index != i) {
        throw FormatException('Indeks kelas tidak berurutan: ${classes[i].index}');
      }
    }
    List<double> doubles(Object? v, List<double> fallback) =>
        v == null ? fallback : [for (final x in v as List) (x as num).toDouble()];
    return ScannerSpec(
      inputName: input['name'] as String,
      inputSize: (input['size'] as num).toInt(),
      mean: doubles(input['mean'], const [0.485, 0.456, 0.406]),
      std: doubles(input['std'], const [0.229, 0.224, 0.225]),
      boxesName: outputs['boxes'] as String,
      logitsName: outputs['logits'] as String,
      masksName: outputs['masks'] as String,
      numQueries: (outputs['num_queries'] as num).toInt(),
      numLogits: (outputs['num_logits'] as num?)?.toInt() ?? classes.length,
      maskSize: (outputs['mask_size'] as num).toInt(),
      threshold: (json['threshold'] as num).toDouble(),
      minScore: ((json['min_score'] as num?) ?? 0.3).toDouble(),
      containerScore: ((json['container_score'] as num?) ?? 0.4).toDouble(),
      classes: classes,
      modelId: (json['model_id'] as String?) ?? '',
    );
  }
}
