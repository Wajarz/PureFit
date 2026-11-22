import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Ubah foto (JPEG/PNG/WebP) menjadi input model: tensor NCHW float32,
/// RGB, nilai 0-1, ukuran [size] × [size].
///
/// Harus sama dengan pra-proses training (`ml/food_detector/scripts/
/// food_dataset.py`): orientasi EXIF diterapkan, lalu di-resize langsung
/// (tanpa menjaga rasio) dengan interpolasi bilinear, tanpa normalisasi
/// mean/std.
Float32List imageToTensor(Uint8List bytes, {int size = 640}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) {
    throw const FormatException('Foto tidak bisa dibaca.');
  }
  final oriented = img.bakeOrientation(decoded);
  final resized = img.copyResize(
    oriented,
    width: size,
    height: size,
    interpolation: img.Interpolation.linear,
  );
  return rgbImageToTensor(resized);
}

/// Bagian dari [imageToTensor] setelah resize; terpisah agar mudah diuji.
Float32List rgbImageToTensor(img.Image image) {
  final width = image.width;
  final plane = width * image.height;
  final tensor = Float32List(3 * plane);
  for (final pixel in image) {
    final i = pixel.y * width + pixel.x;
    tensor[i] = pixel.rNormalized.toDouble();
    tensor[plane + i] = pixel.gNormalized.toDouble();
    tensor[2 * plane + i] = pixel.bNormalized.toDouble();
  }
  return tensor;
}

/// Versi untuk `compute()` (isolate terpisah di Android/iOS).
Float32List imageToTensorTask((Uint8List, int) args) =>
    imageToTensor(args.$1, size: args.$2);
