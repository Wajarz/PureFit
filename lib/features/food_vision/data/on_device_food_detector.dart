import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_vision/data/image_tensor.dart';
import 'package:purefit/features/food_vision/domain/food_detector_postprocess.dart';
import 'package:purefit/features/food_vision/domain/food_detector_spec.dart';
import 'package:purefit/features/food_vision/domain/on_device_detection.dart';

/// Mengenali makanan langsung di perangkat (tanpa internet, tanpa biaya AI).
abstract class FoodDetector {
  Future<OnDeviceDetection> detect(Uint8List imageBytes);
}

class FoodDetectorUnavailable implements Exception {
  final String message;
  const FoodDetectorUnavailable(this.message);

  @override
  String toString() => message;
}

/// Model D-FINE (ONNX) yang dijalankan dengan ONNX Runtime lewat
/// `flutter_onnxruntime`. Model dimuat saat pertama dipakai.
class OnnxFoodDetector implements FoodDetector {
  static const modelAsset = 'assets/models/food_detector.onnx';
  static const labelsAsset = 'assets/models/food_detector_labels.json';

  final AssetBundle _bundle;
  final Map<String, FoodItem> _foodsById;
  Future<(FoodDetectorSpec, OrtSession)>? _loading;

  OnnxFoodDetector({AssetBundle? bundle, Iterable<FoodItem>? foods})
      : _bundle = bundle ?? rootBundle,
        _foodsById = {for (final food in foods ?? indonesianFoods) food.id: food};

  Future<(FoodDetectorSpec, OrtSession)> _load() {
    return _loading ??= () async {
      try {
        final spec = FoodDetectorSpec.fromJson(
          jsonDecode(await _bundle.loadString(labelsAsset)) as Map<String, dynamic>,
        );
        final session = await OnnxRuntime().createSessionFromAsset(modelAsset);
        return (spec, session);
      } catch (error) {
        _loading = null; // boleh dicoba lagi nanti
        debugPrint('Model deteksi makanan gagal dimuat: $error');
        throw const FoodDetectorUnavailable('Pengenal makanan di perangkat belum siap.');
      }
    }();
  }

  @override
  Future<OnDeviceDetection> detect(Uint8List imageBytes) async {
    final (spec, session) = await _load();
    final size = spec.inputSize;
    // Decode + resize foto cukup berat: jalankan di isolate (web: thread utama).
    final tensor = kIsWeb
        ? imageToTensor(imageBytes, size: size)
        : await compute(imageToTensorTask, (imageBytes, size));

    final values = <OrtValue>[];
    try {
      final input = await OrtValue.fromList(tensor, [1, 3, size, size]);
      values.add(input);
      final outputs = await session.run({spec.inputName: input});
      values.addAll(outputs.values);
      final logits = outputs[spec.logitsName];
      final boxes = outputs[spec.boxesName];
      if (logits == null || boxes == null) {
        throw const FoodDetectorUnavailable('Keluaran model tidak lengkap.');
      }
      final detections = postprocessDetections(
        logits: _toDoubles(await logits.asFlattenedList()),
        boxes: _toDoubles(await boxes.asFlattenedList()),
        numQueries: spec.numQueries,
        numClasses: spec.numClasses,
        // Ambil sedikit di bawah threshold terendah; penyaringan akhir di interpret.
        threshold: spec.minThreshold * 0.5,
        topK: 50,
      );
      return interpretDetections(detections, spec, _foodsById);
    } finally {
      for (final value in values) {
        unawaited(value.dispose());
      }
    }
  }

  static List<double> _toDoubles(List<dynamic> values) =>
      [for (final v in values) (v as num).toDouble()];

  Future<void> dispose() async {
    final loading = _loading;
    _loading = null;
    if (loading == null) return;
    try {
      final (_, session) = await loading;
      await session.close();
    } catch (_) {}
  }
}

/// Detektor di perangkat. Di-override di test (null = tidak tersedia).
final onDeviceFoodDetectorProvider = Provider<FoodDetector?>((ref) {
  final detector = OnnxFoodDetector();
  ref.onDispose(detector.dispose);
  return detector;
});
