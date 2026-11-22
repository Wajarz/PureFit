import 'dart:math' as math;

/// Satu deteksi dari model di perangkat. Koordinat box relatif 0-1.
class RawDetection {
  final int label;
  final double score;
  final double x0;
  final double y0;
  final double x1;
  final double y1;

  const RawDetection({
    required this.label,
    required this.score,
    required this.x0,
    required this.y0,
    required this.x1,
    required this.y1,
  });

  @override
  String toString() => 'RawDetection($label, ${score.toStringAsFixed(3)})';
}

double _sigmoid(double x) => 1 / (1 + math.exp(-x));

double _clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);

/// Post-processing keluaran D-FINE, sama persis dengan
/// `ml/food_detector/scripts/postprocess.py` (diuji dengan fixture dari
/// Python):
///
/// 1. skor = sigmoid(logits) untuk setiap pasangan (query, kelas);
/// 2. ambil [topK] skor tertinggi (seri: indeks kecil dulu);
/// 3. buang skor < [threshold];
/// 4. box (cx, cy, w, h) → (x0, y0, x1, y1), dipotong ke 0-1.
///
/// [logits] berukuran numQueries × numClasses dan [boxes] numQueries × 4,
/// keduanya rata (row-major) seperti keluaran ONNX Runtime.
List<RawDetection> postprocessDetections({
  required List<double> logits,
  required List<double> boxes,
  required int numQueries,
  required int numClasses,
  double threshold = 0.5,
  int topK = 100,
}) {
  final total = numQueries * numClasses;
  if (logits.length != total || boxes.length != numQueries * 4) {
    throw ArgumentError(
      'Ukuran keluaran model tidak cocok: logits=${logits.length} (harus $total), '
      'boxes=${boxes.length} (harus ${numQueries * 4}).',
    );
  }
  final scores = List<double>.generate(total, (i) => _sigmoid(logits[i]));
  final order = List<int>.generate(total, (i) => i)
    ..sort((a, b) {
      final byScore = scores[b].compareTo(scores[a]);
      return byScore != 0 ? byScore : a.compareTo(b);
    });

  final result = <RawDetection>[];
  final limit = math.min(topK, total);
  for (var rank = 0; rank < limit; rank++) {
    final flat = order[rank];
    final score = scores[flat];
    if (score < threshold) break;
    final query = flat ~/ numClasses;
    final label = flat % numClasses;
    final cx = boxes[query * 4];
    final cy = boxes[query * 4 + 1];
    final w = boxes[query * 4 + 2];
    final h = boxes[query * 4 + 3];
    result.add(RawDetection(
      label: label,
      score: score,
      x0: _clamp01(cx - w / 2),
      y0: _clamp01(cy - h / 2),
      x1: _clamp01(cx + w / 2),
      y1: _clamp01(cy + h / 2),
    ));
  }
  return result;
}

/// Satu deteksi (skor tertinggi) per kelas, urutan skor tetap menurun.
List<RawDetection> bestPerLabel(List<RawDetection> detections) {
  final seen = <int>{};
  return [
    for (final detection in detections)
      if (seen.add(detection.label)) detection,
  ];
}
