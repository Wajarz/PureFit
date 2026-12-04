import 'dart:math' as math;
import 'dart:typed_data';

import 'package:purefit/features/food_scanner/domain/scanner_spec.dart';

/// Satu objek yang ditemukan model: makanan, piring, atau mangkuk.
class ScanDetection {
  final int query;
  final int classIndex;
  final double score;

  /// Kelas alternatif (makanan saja) untuk query yang sama, urut skor:
  /// dipakai untuk "ganti tebakan" di layar hasil.
  final List<(int, double)> alternatives;

  /// Box relatif 0-1 terhadap foto (x0, y0, x1, y1).
  final double x0, y0, x1, y1;

  /// Mask biner [maskSize] × [maskSize] untuk SELURUH foto (1 = bagian objek).
  final Uint8List mask;
  final int maskSize;

  /// Jumlah piksel mask (cache).
  final int maskPixels;

  const ScanDetection({
    required this.query,
    required this.classIndex,
    required this.score,
    required this.alternatives,
    required this.x0,
    required this.y0,
    required this.x1,
    required this.y1,
    required this.mask,
    required this.maskSize,
    required this.maskPixels,
  });

  /// Luas mask sebagai bagian dari foto (0-1).
  double get area => maskPixels / (maskSize * maskSize);

  /// Bagian mask ini yang berada di dalam mask [other] (0-1).
  double insideFraction(ScanDetection other) {
    if (maskPixels == 0 || other.maskSize != maskSize) return 0;
    var inside = 0;
    for (var i = 0; i < mask.length; i++) {
      if (mask[i] != 0 && other.mask[i] != 0) inside++;
    }
    return inside / maskPixels;
  }

  double maskIou(ScanDetection other) {
    if (other.maskSize != maskSize) return 0;
    var inter = 0;
    for (var i = 0; i < mask.length; i++) {
      if (mask[i] != 0 && other.mask[i] != 0) inter++;
    }
    final union = maskPixels + other.maskPixels - inter;
    return union == 0 ? 0 : inter / union;
  }
}

/// Gabungkan potongan makanan yang sama menjadi satu objek: mask & box
/// gabungan; kelas, skor, query & alternatif dari potongan pertama
/// (skor tertinggi).
ScanDetection mergeDetections(List<ScanDetection> parts) {
  final first = parts.first;
  final mask = Uint8List(first.mask.length);
  var pixels = 0;
  for (var i = 0; i < mask.length; i++) {
    if (parts.any((p) => p.mask[i] != 0)) {
      mask[i] = 1;
      pixels++;
    }
  }
  return ScanDetection(
    query: first.query,
    classIndex: first.classIndex,
    score: first.score,
    alternatives: first.alternatives,
    x0: parts.map((p) => p.x0).reduce(math.min),
    y0: parts.map((p) => p.y0).reduce(math.min),
    x1: parts.map((p) => p.x1).reduce(math.max),
    y1: parts.map((p) => p.y1).reduce(math.max),
    mask: mask,
    maskSize: first.maskSize,
    maskPixels: pixels,
  );
}

/// Skor minimum sebuah kelas makanan untuk jadi tebakan lain ("Bukan ini?").
const minAlternativeScore = 0.15;

/// Hidangan lengkap: porsi standarnya sudah termasuk nasi, lauk, telur, tahu, dll.
const wholeMealFoodIds = {'nasi_padang', 'gado_gado', 'siomay', 'batagor'};

/// Hidangan yang porsi database-nya sudah memuat semua isi piring: hidangan tidak pernah dibuang, isinya selalu.
const alwaysWholeFoodIds = {'siomay', 'batagor'};

double _sigmoid(double x) => 1 / (1 + math.exp(-x));

/// Bagian mask yang lebih kecil yang berada di dalam mask yang lebih besar.
double _smallerInside(ScanDetection a, ScanDetection b) =>
    a.maskPixels <= b.maskPixels ? a.insideFraction(b) : b.insideFraction(a);

/// Ubah keluaran mentah RF-DETR-Seg menjadi daftar objek (sama dengan
/// `ml/food_scanner/scripts/scan_rules.py`, diuji dengan fixture).
///
/// - [logits]: (numQueries × numLogits), sigmoid per kelas; kolom setelah
///   kelas terakhir diabaikan.
/// - [boxes]: (numQueries × 4) cx, cy, w, h relatif 0-1.
/// - [masks]: (numQueries × maskSize × maskSize) logit; > 0 = bagian objek.
///
/// Tiap query diberi kelas dengan skor tertinggi. Makanan disimpan jika
/// skornya ≥ [minScore], piring/mangkuk jika ≥ [containerScore]. Duplikat
/// (kelas sama, IoU mask > 0,5 atau yang lebih kecil ≥ 80% di dalam yang
/// lebih besar; piring/mangkuk: IoU > 0,7) dibuang.
List<ScanDetection> postprocessScan({
  required List<double> logits,
  required List<double> boxes,
  required List<double> masks,
  required ScannerSpec spec,
  int maxDetections = 20,
}) {
  final nq = spec.numQueries;
  final nl = spec.numLogits;
  final nc = spec.classes.length;
  final ms = spec.maskSize;
  if (logits.length != nq * nl || boxes.length != nq * 4 || masks.length != nq * ms * ms) {
    throw const FormatException('Bentuk keluaran model tidak sesuai spesifikasi.');
  }
  final candidates = <ScanDetection>[];
  for (var q = 0; q < nq; q++) {
    var best = -1;
    var bestScore = 0.0;
    final foodScores = <(int, double)>[];
    for (var c = 0; c < nc; c++) {
      final p = _sigmoid(logits[q * nl + c]);
      if (p > bestScore) {
        bestScore = p;
        best = c;
      }
      if (!spec.classes[c].isContainer && p >= minAlternativeScore) foodScores.add((c, p));
    }
    if (best < 0) continue;
    final isContainer = spec.classes[best].isContainer;
    if (bestScore < (isContainer ? spec.containerScore : spec.minScore)) continue;
    foodScores.sort((a, b) => b.$2.compareTo(a.$2));
    final mask = Uint8List(ms * ms);
    var pixels = 0;
    final base = q * ms * ms;
    for (var i = 0; i < ms * ms; i++) {
      if (masks[base + i] > 0) {
        mask[i] = 1;
        pixels++;
      }
    }
    if (pixels < (ms * ms) * 0.002) continue; // terlalu kecil / mask kosong
    final cx = boxes[q * 4], cy = boxes[q * 4 + 1], w = boxes[q * 4 + 2], h = boxes[q * 4 + 3];
    candidates.add(
      ScanDetection(
        query: q,
        classIndex: best,
        score: bestScore,
        alternatives: isContainer ? const [] : foodScores.take(4).toList(),
        x0: (cx - w / 2).clamp(0.0, 1.0),
        y0: (cy - h / 2).clamp(0.0, 1.0),
        x1: (cx + w / 2).clamp(0.0, 1.0),
        y1: (cy + h / 2).clamp(0.0, 1.0),
        mask: mask,
        maskSize: ms,
        maskPixels: pixels,
      ),
    );
  }
  // Urut stabil: skor menurun, lalu nomor query.
  candidates.sort((a, b) {
    final byScore = b.score.compareTo(a.score);
    return byScore != 0 ? byScore : a.query.compareTo(b.query);
  });
  final kept = <ScanDetection>[];
  for (final d in candidates) {
    final container = spec.classes[d.classIndex].isContainer;
    final duplicate = kept.any((k) {
      final kContainer = spec.classes[k.classIndex].isContainer;
      if (container != kContainer) return false;
      if (container) return d.maskIou(k) > 0.7;
      return k.classIndex == d.classIndex && (d.maskIou(k) > 0.5 || _smallerInside(d, k) >= 0.8);
    });
    if (!duplicate) kept.add(d);
    if (kept.length >= maxDetections) break;
  }
  return _dropWholeMealOverlaps(kept, spec);
}

/// Hidangan lengkap vs isinya (jangan dihitung dobel): jika isi yang terlihat
/// menutup >= 50% mask hidangan, hidangannya dibuang; jika tidak, isinya yang dibuang.
/// Untuk [alwaysWholeFoodIds] (siomay, batagor) isinya selalu yang dibuang.
List<ScanDetection> _dropWholeMealOverlaps(List<ScanDetection> kept, ScannerSpec spec) {
  final dropped = <ScanDetection>{};
  for (final w in kept) {
    if (!wholeMealFoodIds.contains(spec.classes[w.classIndex].foodId) || dropped.contains(w)) continue;
    final parts = [
      for (final p in kept)
        if (!dropped.contains(p) &&
            !spec.classes[p.classIndex].isContainer &&
            p.classIndex != w.classIndex &&
            p.maskPixels < w.maskPixels &&
            p.insideFraction(w) >= 0.5)
          p,
    ];
    if (parts.isEmpty) continue;
    var covered = 0;
    if (!alwaysWholeFoodIds.contains(spec.classes[w.classIndex].foodId)) {
      for (var i = 0; i < w.mask.length; i++) {
        if (w.mask[i] != 0 && parts.any((p) => p.mask[i] != 0)) covered++;
      }
    }
    if (covered / w.maskPixels >= 0.5) {
      dropped.add(w);
    } else {
      dropped.addAll(parts);
    }
  }
  return [
    for (final d in kept)
      if (!dropped.contains(d)) d,
  ];
}
