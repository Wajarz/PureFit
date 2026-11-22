import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_vision/data/image_tensor.dart';
import 'package:purefit/features/food_vision/data/on_device_food_detector.dart';
import 'package:purefit/features/food_vision/domain/food_detector_postprocess.dart';
import 'package:purefit/features/food_vision/domain/food_detector_spec.dart';
import 'package:purefit/features/food_vision/domain/on_device_detection.dart';
import 'package:purefit/features/food_vision/presentation/food_photo_screen.dart';

/// Fixture dibuat oleh ml/food_detector/scripts/make_dart_fixture.py.
Map<String, dynamic> _fixture(String name) =>
    jsonDecode(File('test/fixtures/food_detector/$name').readAsStringSync()) as Map<String, dynamic>;

List<double> _doubles(Object? list) => [for (final v in list! as List) (v as num).toDouble()];

final _foodsById = {for (final food in indonesianFoods) food.id: food};

FoodDetectorSpec _spec({double threshold = 0.5}) => FoodDetectorSpec.fromJson({
      'version': 'test',
      'threshold': threshold,
      'classes': [
        {'index': 0, 'name': 'Nasi Goreng', 'label': 'Nasi goreng', 'food_id': 'nasi_goreng'},
        {'index': 1, 'name': 'Nasi Padang', 'label': 'Nasi padang', 'food_id': null, 'mixed_dish': true},
        {'index': 2, 'name': 'Sate', 'label': 'Sate', 'food_id': 'sate_ayam'},
        {'index': 3, 'name': 'Misteri', 'label': 'Misteri', 'food_id': 'tidak_ada_di_database'},
      ],
    });

RawDetection _det(int label, double score) =>
    RawDetection(label: label, score: score, x0: 0.1, y0: 0.1, x1: 0.9, y1: 0.9);

void main() {
  group('postprocessDetections (harus sama dengan Python)', () {
    final fixture = _fixture('postprocess.json');
    final logits = _doubles(fixture['logits']);
    final boxes = _doubles(fixture['boxes']);

    for (final rawCase in fixture['cases'] as List) {
      final c = rawCase as Map<String, dynamic>;
      test('threshold ${c['threshold']}, top_k ${c['top_k']}', () {
        final result = postprocessDetections(
          logits: logits,
          boxes: boxes,
          numQueries: fixture['num_queries'] as int,
          numClasses: fixture['num_classes'] as int,
          threshold: (c['threshold'] as num).toDouble(),
          topK: c['top_k'] as int,
        );
        final expected = c['expected'] as List;
        expect(result, hasLength(expected.length));
        for (var i = 0; i < expected.length; i++) {
          final e = expected[i] as Map<String, dynamic>;
          final r = result[i];
          expect(r.label, e['label'], reason: 'urutan ke-$i');
          expect(r.score, closeTo((e['score'] as num).toDouble(), 1e-9));
          expect(r.x0, closeTo((e['x0'] as num).toDouble(), 1e-6));
          expect(r.y0, closeTo((e['y0'] as num).toDouble(), 1e-6));
          expect(r.x1, closeTo((e['x1'] as num).toDouble(), 1e-6));
          expect(r.y1, closeTo((e['y1'] as num).toDouble(), 1e-6));
          for (final v in [r.x0, r.y0, r.x1, r.y1]) {
            expect(v, inInclusiveRange(0, 1));
          }
        }
      });
    }

    test('ukuran keluaran salah ditolak', () {
      expect(
        () => postprocessDetections(logits: [0, 1], boxes: [0, 0, 1, 1], numQueries: 1, numClasses: 3),
        throwsArgumentError,
      );
    });

    test('bestPerLabel menyisakan skor tertinggi per kelas', () {
      final result = bestPerLabel([_det(2, 0.9), _det(1, 0.8), _det(2, 0.7)]);
      expect(result.map((d) => d.label), [2, 1]);
      expect(result.first.score, 0.9);
    });
  });

  group('Label model di assets', () {
    test('valid dan setiap food_id ada di database makanan PureFit', () {
      final spec = FoodDetectorSpec.fromJson(
        jsonDecode(File('assets/models/food_detector_labels.json').readAsStringSync())
            as Map<String, dynamic>,
      );
      expect(spec.numClasses, greaterThan(0));
      expect(spec.inputSize, 640);
      expect(spec.threshold, inInclusiveRange(0.05, 0.95));
      for (final cls in spec.classes) {
        if (cls.mixedDish) {
          expect(cls.foodId, isNull, reason: cls.name);
        } else {
          expect(_foodsById, contains(cls.foodId), reason: '${cls.name} → ${cls.foodId}');
        }
      }
    });

    test('indeks kelas yang tidak berurutan ditolak', () {
      expect(
        () => FoodDetectorSpec.fromJson({
          'classes': [
            {'index': 1, 'name': 'A'},
          ],
        }),
        throwsFormatException,
      );
    });
  });

  group('interpretDetections', () {
    test('hanya yang yakin, satu per jenis, dicocokkan ke database', () {
      final result = interpretDetections(
        [_det(0, 0.92), _det(2, 0.61), _det(0, 0.7), _det(2, 0.3), _det(3, 0.99)],
        _spec(),
        _foodsById,
      );
      expect(result.items.map((i) => i.food.id), ['nasi_goreng', 'sate_ayam']);
      expect(result.mixedDishes, isEmpty);
      expect(result.needsFullAnalysis, isFalse);
    });

    test('hidangan campuran → perlu analisis AI lengkap', () {
      final result = interpretDetections([_det(1, 0.9), _det(0, 0.8)], _spec(), _foodsById);
      expect(result.mixedDishes, ['Nasi padang']);
      expect(result.items, hasLength(1));
      expect(result.needsFullAnalysis, isTrue);
    });

    test('tidak ada yang yakin → perlu analisis AI lengkap', () {
      final result = interpretDetections([_det(0, 0.4)], _spec(), _foodsById);
      expect(result.items, isEmpty);
      expect(result.needsFullAnalysis, isTrue);
    });

    test('toFoodDetection memakai porsi & gizi standar database', () {
      final detection = interpretDetections([_det(0, 0.85), _det(2, 0.65)], _spec(), _foodsById)
          .toFoodDetection();
      final nasiGoreng = _foodsById['nasi_goreng']!;
      expect(detection.isFood, isTrue);
      final first = detection.items.first;
      expect(first.foodId, 'nasi_goreng');
      expect(first.name, nasiGoreng.name);
      expect(first.estimatedGrams, nasiGoreng.servingSize);
      expect(first.nutrition.calories, closeTo(nasiGoreng.perServing.calories, 1e-9));
      expect(first.confidence, 'tinggi');
      expect(detection.items[1].confidence, 'sedang');
      // Porsi bisa diubah dan gizinya ikut berubah.
      expect(first.nutritionFor(nasiGoreng.servingSize * 2).calories,
          closeTo(nasiGoreng.perServing.calories * 2, 1e-9));
    });

    test('label keyakinan dari skor', () {
      expect(OnDeviceDetection.confidenceLabel(0.95), 'tinggi');
      expect(OnDeviceDetection.confidenceLabel(0.7), 'sedang');
      expect(OnDeviceDetection.confidenceLabel(0.55), 'rendah');
    });
  });

  group('imageToTensor (harus sama dengan pra-proses training)', () {
    test('layout NCHW RGB dengan nilai 0-1', () {
      final image = img.Image(width: 2, height: 1)
        ..setPixelRgb(0, 0, 255, 0, 51)
        ..setPixelRgb(1, 0, 0, 255, 102);
      final tensor = rgbImageToTensor(image);
      expect(tensor, hasLength(6));
      // [R(0), R(1), G(0), G(1), B(0), B(1)]
      expect(tensor[0], closeTo(1.0, 1e-6));
      expect(tensor[1], closeTo(0.0, 1e-6));
      expect(tensor[2], closeTo(0.0, 1e-6));
      expect(tensor[3], closeTo(1.0, 1e-6));
      expect(tensor[4], closeTo(0.2, 1e-6));
      expect(tensor[5], closeTo(0.4, 1e-6));
    });

    test('hasil resize cocok dengan cv2 di Python', () {
      final fixture = _fixture('preprocess.json');
      final size = fixture['size'] as int;
      final bytes = File('test/fixtures/food_detector/preprocess.png').readAsBytesSync();
      final tensor = imageToTensor(bytes, size: size);
      final plane = size * size;
      expect(tensor, hasLength(3 * plane));

      final means = _doubles(fixture['channel_means']);
      for (var c = 0; c < 3; c++) {
        var sum = 0.0;
        for (var i = 0; i < plane; i++) {
          sum += tensor[c * plane + i];
        }
        expect(sum / plane, closeTo(means[c], 0.01), reason: 'rata-rata channel $c');
      }
      var maxDiff = 0.0;
      for (final raw in fixture['samples'] as List) {
        final s = raw as Map<String, dynamic>;
        final i = (s['y'] as int) * size + (s['x'] as int);
        final rgb = _doubles(s['rgb']);
        for (var c = 0; c < 3; c++) {
          final diff = (tensor[c * plane + i] - rgb[c]).abs();
          if (diff > maxDiff) maxDiff = diff;
        }
      }
      // Implementasi bilinear berbeda tipis di tepi blok warna.
      expect(maxDiff, lessThan(0.05));
    });

    test('foto rusak ditolak', () {
      expect(() => imageToTensor(Uint8List.fromList([1, 2, 3])), throwsFormatException);
    });
  });

  testWidgets('Layar foto tampil tanpa memuat model', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [onDeviceFoodDetectorProvider.overrideWithValue(null)],
        child: const MaterialApp(home: FoodPhotoScreen(mealType: 'makan_siang')),
      ),
    );
    expect(find.text('Ambil foto'), findsOneWidget);
    final privacy = find.textContaining('dikenali langsung di perangkatmu');
    await tester.scrollUntilVisible(privacy, 200, scrollable: find.byType(Scrollable).first);
    expect(privacy, findsOneWidget);
  });
}
