import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:image/image.dart' as img;

import 'pil_resize.dart';

/// Tensor input + ukuran foto setelah orientasi EXIF (untuk menggambar hasil).
typedef ScanInput = ({Float32List tensor, int width, int height});

/// Foto hasil decode: piksel RGBA lurus (tidak premultiplied), orientasi EXIF sudah diterapkan.
typedef RgbaPhoto = ({Uint8List rgba, int width, int height});

/// Decode foto (JPEG/PNG/WebP) dengan decoder engine. Hanya di isolate UI: dart:ui tidak bisa jalan di `compute()`.
///
/// Untuk JPEG (termasuk orientasi EXIF) hasilnya sama persis dengan PIL yang dipakai training/ekspor.
Future<RgbaPhoto> decodePhoto(Uint8List bytes) async {
  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(bytes);
    image = (await codec.getNextFrame()).image;
    // shortcut: PNG semi-transparan tidak persis sama dengan PIL (Skia menyimpan premultiplied); foto kamera JPEG tidak terpengaruh.
    final data = await image.toByteData(format: ui.ImageByteFormat.rawStraightRgba);
    if (data == null) throw const FormatException('Foto tidak bisa dibaca.');
    return (
      rgba: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      width: image.width,
      height: image.height,
    );
  } catch (_) {
    throw const FormatException('Foto tidak bisa dibaca.');
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}

/// Ubah foto hasil [decodePhoto] menjadi input RF-DETR: tensor NCHW float32 RGB
/// [size] × [size], dinormalisasi `(x/255 - mean) / std`.
///
/// Harus sama bit-per-bit dengan pra-proses training/ekspor RF-DETR
/// (`ml/food_scanner/scripts/export_model.py preprocess`): decode = decoder engine (sama dengan PIL
/// untuk JPEG termasuk EXIF), resize langsung tanpa menjaga rasio dengan bilinear berantialias yang
/// sama dengan PIL BILINEAR, normalisasi float32 seperti numpy/torch.
ScanInput photoToTensor(
  RgbaPhoto photo, {
  required int size,
  List<double> mean = const [0.485, 0.456, 0.406],
  List<double> std = const [0.229, 0.224, 0.225],
}) {
  final rgb = img.Image.fromBytes(
    width: photo.width,
    height: photo.height,
    bytes: photo.rgba.buffer,
    bytesOffset: photo.rgba.offsetInBytes,
    numChannels: 4,
    order: img.ChannelOrder.rgba,
  ).convert(numChannels: 3);
  final resized = resizeBilinearLikePil(rgb, size, size);
  return (tensor: normalizedTensor(resized, mean: mean, std: std), width: photo.width, height: photo.height);
}

/// Bagian setelah resize; terpisah agar mudah diuji.
Float32List normalizedTensor(img.Image image, {required List<double> mean, required List<double> std}) {
  // Model int8 bisa berbalik keputusan karena beda input 1e-7; numpy/torch menghitung di float32.
  final one = Float32List(1);
  double f32(double x) {
    one[0] = x;
    return one[0];
  }

  final lut = [
    for (var c = 0; c < 3; c++)
      Float32List.fromList([
        for (var v = 0; v < 256; v++) f32(f32(f32(v / 255) - f32(mean[c])) / f32(std[c])),
      ]),
  ];
  final width = image.width;
  final plane = width * image.height;
  final tensor = Float32List(3 * plane);
  for (final pixel in image) {
    final i = pixel.y * width + pixel.x;
    tensor[i] = lut[0][pixel.r.toInt()];
    tensor[plane + i] = lut[1][pixel.g.toInt()];
    tensor[2 * plane + i] = lut[2][pixel.b.toInt()];
  }
  return tensor;
}

/// Versi untuk `compute()` (isolate terpisah di Android/iOS).
ScanInput photoToTensorTask((RgbaPhoto, int, List<double>, List<double>) args) =>
    photoToTensor(args.$1, size: args.$2, mean: args.$3, std: args.$4);
