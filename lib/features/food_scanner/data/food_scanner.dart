import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_database/domain/food_item.dart';
import 'package:purefit/features/food_scanner/data/scan_image.dart';
import 'package:purefit/features/food_scanner/domain/scan_postprocess.dart';
import 'package:purefit/features/food_scanner/domain/scan_result.dart';
import 'package:purefit/features/food_scanner/domain/scanner_spec.dart';

/// Memindai foto makanan langsung di perangkat (tanpa internet, tanpa API key).
abstract class FoodScanner {
  ScannerSpec? get spec;
  Future<ScanResult> scan(Uint8List imageBytes);
}

class FoodScannerUnavailable implements Exception {
  final String message;
  const FoodScannerUnavailable(this.message);

  @override
  String toString() => message;
}

/// Model RF-DETR-Seg (ONNX, int8) yang dijalankan dengan ONNX Runtime lewat
/// `flutter_onnxruntime`. Dimuat saat pertama dipakai.
class OnnxFoodScanner implements FoodScanner {
  static const modelAsset = 'assets/models/food_scanner.onnx';
  static const labelsAsset = 'assets/models/food_scanner_labels.json';

  final AssetBundle _bundle;
  final Map<String, FoodItem> _foodsById;
  Future<(ScannerSpec, OrtSession)>? _loading;
  ScannerSpec? _spec;

  OnnxFoodScanner({AssetBundle? bundle, Iterable<FoodItem>? foods})
    : _bundle = bundle ?? rootBundle,
      _foodsById = {for (final food in foods ?? indonesianFoods) food.id: food};

  @override
  ScannerSpec? get spec => _spec;

  Future<(ScannerSpec, OrtSession)> _load() {
    return _loading ??= () async {
      try {
        final spec = ScannerSpec.fromJson(jsonDecode(await _bundle.loadString(labelsAsset)) as Map<String, dynamic>);
        if (!kIsWeb && spec.modelId.isNotEmpty) {
          await dropStaleModelCopy(await getTemporaryDirectory(), modelAsset.split('/').last, spec.modelId);
        }
        final session = await OnnxRuntime().createSessionFromAsset(modelAsset);
        _spec = spec;
        return (spec, session);
      } catch (error) {
        _loading = null; // boleh dicoba lagi nanti
        debugPrint('Model pemindai makanan gagal dimuat: $error');
        throw const FoodScannerUnavailable('Pemindai makanan belum siap di perangkat ini.');
      }
    }();
  }

  @override
  Future<ScanResult> scan(Uint8List imageBytes) async {
    final (spec, session) = await _load();
    final size = spec.inputSize;
    final photo = await decodePhoto(imageBytes);
    final args = (photo, size, spec.mean, spec.std);
    final prepared = kIsWeb ? photoToTensorTask(args) : await compute(photoToTensorTask, args);
    final values = <OrtValue>[];
    try {
      final input = await OrtValue.fromList(prepared.tensor, [1, 3, size, size]);
      values.add(input);
      final outputs = await session.run({spec.inputName: input});
      values.addAll(outputs.values);
      final logits = outputs[spec.logitsName];
      final boxes = outputs[spec.boxesName];
      final masks = outputs[spec.masksName];
      if (logits == null || boxes == null || masks == null) {
        throw const FoodScannerUnavailable('Keluaran model tidak lengkap.');
      }
      final detections = postprocessScan(
        logits: _toDoubles(await logits.asFlattenedList()),
        boxes: _toDoubles(await boxes.asFlattenedList()),
        masks: _toDoubles(await masks.asFlattenedList()),
        spec: spec,
      );
      return buildScanResult(detections, spec, _foodsById, imageWidth: prepared.width, imageHeight: prepared.height);
    } finally {
      for (final value in values) {
        unawaited(value.dispose());
      }
    }
  }

  static List<double> _toDoubles(List<dynamic> values) => [for (final v in values) (v as num).toDouble()];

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

/// `createSessionFromAsset` menyalin model ke [dir]/[fileName] sekali dan
/// tidak pernah memperbaruinya, jadi setelah update aplikasi model lama tetap
/// dipakai. Salinan dihapus (lalu diekstrak ulang oleh plugin) jika sidik
/// model di `[fileName].id` berbeda dari [modelId].
Future<void> dropStaleModelCopy(Directory dir, String fileName, String modelId) async {
  final model = File('${dir.path}${Platform.pathSeparator}$fileName');
  final id = File('${model.path}.id');
  if (await id.exists() && await id.readAsString() == modelId) return;
  if (await model.exists()) await model.delete();
  await dir.create(recursive: true);
  await id.writeAsString(modelId, flush: true);
}

/// Pemindai di perangkat. Di-override di test.
final foodScannerProvider = Provider<FoodScanner>((ref) {
  final scanner = OnnxFoodScanner();
  ref.onDispose(scanner.dispose);
  return scanner;
});
