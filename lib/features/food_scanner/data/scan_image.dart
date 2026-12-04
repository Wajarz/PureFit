import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'pil_resize.dart';

/// Tensor input + ukuran foto setelah orientasi EXIF (untuk menggambar hasil).
typedef ScanInput = ({Float32List tensor, int width, int height});

/// Ubah foto (JPEG/PNG/WebP) menjadi input RF-DETR: tensor NCHW float32 RGB
/// [size] × [size], dinormalisasi `(x/255 - mean) / std`.
///
/// Harus sama dengan pra-proses training/ekspor RF-DETR: orientasi EXIF
/// diterapkan, resize langsung tanpa menjaga rasio dengan bilinear
/// berantialias yang sama dengan PIL BILINEAR (dipakai training/val RF-DETR dan
/// `ml/food_scanner/scripts/export_model.py preprocess`), normalisasi mean/std
/// ImageNet.
ScanInput scanImageToTensor(
  Uint8List bytes, {
  required int size,
  List<double> mean = const [0.485, 0.456, 0.406],
  List<double> std = const [0.229, 0.224, 0.225],
}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Foto tidak bisa dibaca.');
  }
  final baked = img.bakeOrientation(decoded);
  // PNG abu-abu (1-2 kanal): g & b terbaca 0 -> jadikan RGB dulu.
  final oriented = baked.numChannels < 3 ? baked.convert(numChannels: 3) : baked;
  final resized = resizeBilinearLikePil(oriented, size, size);
  return (tensor: normalizedTensor(resized, mean: mean, std: std), width: oriented.width, height: oriented.height);
}

/// Bagian setelah resize; terpisah agar mudah diuji.
Float32List normalizedTensor(img.Image image, {required List<double> mean, required List<double> std}) {
  final width = image.width;
  final plane = width * image.height;
  final tensor = Float32List(3 * plane);
  for (final pixel in image) {
    final i = pixel.y * width + pixel.x;
    tensor[i] = (pixel.rNormalized - mean[0]) / std[0];
    tensor[plane + i] = (pixel.gNormalized - mean[1]) / std[1];
    tensor[2 * plane + i] = (pixel.bNormalized - mean[2]) / std[2];
  }
  return tensor;
}

/// Versi untuk `compute()` (isolate terpisah di Android/iOS).
ScanInput scanImageToTensorTask((Uint8List, int, List<double>, List<double>) args) =>
    scanImageToTensor(args.$1, size: args.$2, mean: args.$3, std: args.$4);
