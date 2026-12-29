import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Resize RGB 8-bit setara PIL `Image.resize(size, BILINEAR)`: package:image `linear` tidak antialias saat
/// mengecilkan, sedangkan RF-DETR dilatih dengan PIL (separable, filter segitiga selebar skala, bobot fixed-point).
img.Image resizeBilinearLikePil(img.Image src, int width, int height) {
  final rgb = src.convert(numChannels: 3, format: img.Format.uint8);
  final data = rgb.getBytes(order: img.ChannelOrder.rgb);
  final h = _pass(data, rgb.width, rgb.height, width, horizontal: true);
  final v = _pass(h, width, rgb.height, height, horizontal: false);
  return img.Image.fromBytes(width: width, height: height, bytes: v.buffer, numChannels: 3);
}

const _bits = 22; // PRECISION_BITS Pillow

/// Satu pass 1-D; [horizontal] -> ubah lebar ke [outSize], kalau tidak ubah tinggi. Layout RGB interleaved.
Uint8List _pass(Uint8List src, int w, int h, int outSize, {required bool horizontal}) {
  final inSize = horizontal ? w : h;
  if (inSize == outSize) return src;
  final scale = inSize / outSize;
  final fscale = scale < 1 ? 1.0 : scale;
  final support = fscale; // dukungan filter bilinear = 1.0
  final stride = (support * 2).ceil() + 1;
  final starts = Int32List(outSize);
  final counts = Int32List(outSize);
  final weights = Int32List(outSize * stride);
  final tmp = Float64List(stride);
  for (var x = 0; x < outSize; x++) {
    final center = (x + 0.5) * scale;
    final lo = (center - support + 0.5).toInt().clamp(0, inSize);
    final hi = (center + support + 0.5).toInt().clamp(0, inSize);
    final n = hi - lo;
    var sum = 0.0;
    for (var j = 0; j < n; j++) {
      final d = ((j + lo - center + 0.5) / fscale).abs();
      tmp[j] = d < 1 ? 1 - d : 0;
      sum += tmp[j];
    }
    starts[x] = lo;
    counts[x] = n;
    for (var j = 0; j < n; j++) {
      final k = sum == 0 ? tmp[j] : tmp[j] / sum;
      weights[x * stride + j] = (k < 0 ? -0.5 + k * (1 << _bits) : 0.5 + k * (1 << _bits)).toInt();
    }
  }
  final outW = horizontal ? outSize : w;
  final outH = horizontal ? h : outSize;
  final out = Uint8List(outW * outH * 3);
  for (var y = 0; y < outH; y++) {
    for (var x = 0; x < outW; x++) {
      final o = horizontal ? starts[x] : starts[y];
      final n = horizontal ? counts[x] : counts[y];
      final wi = (horizontal ? x : y) * stride;
      for (var c = 0; c < 3; c++) {
        var acc = 1 << (_bits - 1);
        for (var j = 0; j < n; j++) {
          final idx = horizontal ? (y * w + o + j) * 3 + c : ((o + j) * w + x) * 3 + c;
          acc += src[idx] * weights[wi + j];
        }
        out[(y * outW + x) * 3 + c] = (acc >> _bits).clamp(0, 255);
      }
    }
  }
  return out;
}
