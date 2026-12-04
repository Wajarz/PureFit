import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:purefit/core/widgets/app_widgets.dart';
import 'package:purefit/features/food_database/data/indonesian_food_data.dart';
import 'package:purefit/features/food_scanner/data/food_scanner.dart';
import 'package:purefit/features/food_scanner/data/scan_image.dart';
import 'package:purefit/features/food_scanner/domain/scan_postprocess.dart';
import 'package:purefit/features/food_scanner/domain/scan_result.dart';
import 'package:purefit/features/food_scanner/domain/scanner_spec.dart';
import 'package:purefit/features/food_scanner/presentation/food_scan_screen.dart';

const _ms = 4; // ukuran mask uji

ScannerSpec _spec({double threshold = 0.5, double minScore = 0.3, Set<int> alwaysAsk = const {}}) =>
    ScannerSpec.fromJson({
      'input': {'name': 'input', 'size': 384},
      'outputs': {
        'boxes': 'dets',
        'logits': 'labels',
        'masks': 'masks',
        'num_queries': 3,
        'num_logits': 6,
        'mask_size': _ms,
      },
      'threshold': threshold,
      'min_score': minScore,
      'container_score': 0.4,
      'classes': [
        {'index': 0, 'label': 'Nasi putih', 'food_id': 'nasi_putih', 'kind': 'food', 'merge_pieces': true},
        {'index': 1, 'label': 'Nasi goreng', 'food_id': 'nasi_goreng', 'kind': 'food', 'merge_pieces': true},
        {'index': 2, 'label': 'Piring', 'food_id': '', 'kind': 'plate'},
        {
          'index': 3,
          'label': 'Tempe goreng',
          'food_id': 'tempe_goreng',
          'kind': 'food',
          if (alwaysAsk.contains(3)) 'always_ask': true,
        },
        {'index': 4, 'label': 'Nasi padang', 'food_id': 'nasi_padang', 'kind': 'food', 'merge_pieces': true},
        {'index': 5, 'label': 'Siomay', 'food_id': 'siomay', 'kind': 'food', 'merge_pieces': true},
      ],
    });

double _logit(double p) => p <= 0 ? -20 : (p >= 1 ? 20 : math.log(p / (1 - p)));

/// Bangun keluaran mentah: tiap query = (probabilitas per kelas, box cxcywh, mask 4x4).
(List<double>, List<double>, List<double>) _outputs(List<(List<double>, List<double>, List<int>)> queries) {
  final logits = <double>[], boxes = <double>[], masks = <double>[];
  for (final (probs, box, mask) in queries) {
    for (var c = 0; c < 6; c++) {
      logits.add(_logit(c < probs.length ? probs[c] : 0.0));
    }
    boxes.addAll(box);
    for (final m in mask) {
      masks.add(m == 1 ? 3.0 : -3.0);
    }
  }
  return (logits, boxes, masks);
}

const _plateMask = [1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1, 1];
const _riceMask = [0, 0, 0, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 0, 0, 0];

ScanDetection _det(int classIndex, List<int> mask) => ScanDetection(
  query: 0,
  classIndex: classIndex,
  score: 0.9,
  alternatives: const [],
  x0: 0,
  y0: 0,
  x1: 1,
  y1: 1,
  mask: Uint8List.fromList(mask),
  maskSize: _ms,
  maskPixels: mask.where((v) => v == 1).length,
);

// Dua kotak 1 piksel yang terpisah, di dalam piring.
const _leftMask = [0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
const _rightMask = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1];
// Dua piring berdampingan (kiri/kanan) dengan satu potong di tiap piring.
const _plateLeft = [1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0];
const _plateRight = [0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1, 0, 0, 1, 1];
const _bitLeft = [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
const _bitRight = [0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // decode dart:ui di test() biasa
  final foods = {for (final f in indonesianFoods) f.id: f};

  group('ScannerSpec', () {
    test('membaca spesifikasi dan menolak indeks kelas tidak berurutan', () {
      final spec = _spec();
      expect(spec.classes.length, 6);
      expect(spec.classes[2].isContainer, isTrue);
      expect(spec.mean, [0.485, 0.456, 0.406]);
      expect(
        () => ScannerSpec.fromJson({
          'input': {'name': 'i', 'size': 8},
          'outputs': {'boxes': 'b', 'logits': 'l', 'masks': 'm', 'num_queries': 1, 'mask_size': 2},
          'threshold': 0.5,
          'classes': [
            {'index': 1, 'label': 'x', 'food_id': 'x'},
          ],
        }),
        throwsFormatException,
      );
    });

    test('model_id di file label = sidik model yang dikirim', () {
      final labels = jsonDecode(File('assets/models/food_scanner_labels.json').readAsStringSync());
      final bytes = File('assets/models/food_scanner.onnx').readAsBytesSync();
      final spec = ScannerSpec.fromJson(labels as Map<String, dynamic>);
      expect(spec.modelId, sha256.convert(bytes).toString().substring(0, 16));
    });
  });

  group('cache model', () {
    late Directory dir;
    setUp(() => dir = Directory.systemTemp.createTempSync('model_cache'));
    tearDown(() => dir.deleteSync(recursive: true));

    test('salinan model lama dihapus, model yang sama dibiarkan', () async {
      final model = File('${dir.path}${Platform.pathSeparator}m.onnx')..writeAsStringSync('lama');
      await dropStaleModelCopy(dir, 'm.onnx', 'a'); // belum ada .id = salinan versi lama
      expect(model.existsSync(), isFalse);

      model.writeAsStringSync('a');
      await dropStaleModelCopy(dir, 'm.onnx', 'a');
      expect(model.existsSync(), isTrue);

      await dropStaleModelCopy(dir, 'm.onnx', 'b');
      expect(model.existsSync(), isFalse);
      expect(File('${model.path}.id').readAsStringSync(), 'b');
    });
  });

  group('postprocessScan', () {
    test('kelas terbaik per query, skor minimum, alternatif, box relatif', () {
      final (l, b, m) = _outputs([
        ([0.8, 0.3, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask), // nasi putih (alternatif: nasi goreng)
        ([0.0, 0.0, 0.9], [0.5, 0.5, 1.0, 1.0], _plateMask), // piring
        ([0.2, 0.1, 0.0], [0.2, 0.2, 0.1, 0.1], _riceMask), // terlalu rendah
      ]);
      final dets = postprocessScan(logits: l, boxes: b, masks: m, spec: _spec());
      expect(dets.length, 2);
      expect(dets.first.classIndex, 2); // skor tertinggi dulu
      final rice = dets.firstWhere((d) => d.classIndex == 0);
      expect(rice.score, closeTo(0.8, 1e-6));
      expect(rice.alternatives.map((a) => a.$1), [0, 1]);
      expect(rice.x0, closeTo(0.25, 1e-9));
      expect(rice.x1, closeTo(0.75, 1e-9));
      expect(rice.maskPixels, 4);
      expect(rice.area, closeTo(0.25, 1e-9));
      expect(rice.insideFraction(dets.first), 1.0);
    });

    test('duplikat (kelas sama, mask hampir sama) dibuang', () {
      final (l, b, m) = _outputs([
        ([0.9, 0.0, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask),
        ([0.7, 0.0, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask),
        ([0.0, 0.6, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask), // kelas lain: tetap
      ]);
      final dets = postprocessScan(logits: l, boxes: b, masks: m, spec: _spec());
      expect(dets.map((d) => d.classIndex), [0, 1]);
    });

    test('tebakan lain: 0,1 tidak tampil, 0,2 tampil', () {
      final (l, b, m) = _outputs([
        ([0.8, 0.1, 0.0], [0.5, 0.5, 0.5, 0.5], _plateLeft),
        ([0.0, 0.8, 0.2], [0.5, 0.5, 0.5, 0.5], _plateRight),
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
      ]);
      final dets = postprocessScan(logits: l, boxes: b, masks: m, spec: _spec());
      expect(dets.firstWhere((d) => d.query == 0).alternatives.map((a) => a.$1), [0]);
      expect(dets.firstWhere((d) => d.query == 1).alternatives.map((a) => a.$1), [1]);
      final (l2, b2, m2) = _outputs([
        ([0.8, 0.2, 0.0], [0.5, 0.5, 0.5, 0.5], _plateLeft),
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
      ]);
      final d2 = postprocessScan(logits: l2, boxes: b2, masks: m2, spec: _spec());
      expect(d2.single.alternatives.map((a) => a.$1), [0, 1]);
    });

    test('hidangan lengkap: isi menutup >= 50% -> hidangan dibuang, isi tetap', () {
      final (l, b, m) = _outputs([
        ([0.0, 0.0, 0.0, 0.0, 0.9], [0.5, 0.5, 1, 1], _plateMask), // nasi padang (16 sel)
        ([0.8, 0.0, 0.0], [0.5, 0.5, 0.5, 0.5], _plateLeft), // nasi putih (8 sel = 50%)
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
      ]);
      final dets = postprocessScan(logits: l, boxes: b, masks: m, spec: _spec());
      expect(dets.map((d) => d.classIndex), [0]);
    });

    test('hidangan lengkap: isi menutup < 50% -> isi dibuang, hidangan tetap', () {
      final (l, b, m) = _outputs([
        ([0.0, 0.0, 0.0, 0.0, 0.9], [0.5, 0.5, 1, 1], _plateMask),
        ([0.8, 0.0, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask), // 4 sel = 25%
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
      ]);
      final dets = postprocessScan(logits: l, boxes: b, masks: m, spec: _spec());
      expect(dets.map((d) => d.classIndex), [4]);
    });

    test('siomay: isi menutup >= 50% -> siomay tetap, isi dibuang (aturan 50% tidak berlaku)', () {
      final (l, b, m) = _outputs([
        ([0.0, 0.0, 0.0, 0.0, 0.0, 0.9], [0.5, 0.5, 1, 1], _plateMask),
        ([0.8, 0.0, 0.0], [0.5, 0.5, 0.5, 0.5], _plateLeft), // nasi putih (8 sel = 50%)
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
      ]);
      final dets = postprocessScan(logits: l, boxes: b, masks: m, spec: _spec());
      expect(dets.map((d) => d.classIndex), [5]);
    });

    test('nasi goreng (bukan hidangan lengkap) dengan tempe di atasnya: keduanya tetap', () {
      final (l, b, m) = _outputs([
        ([0.0, 0.9, 0.0], [0.5, 0.5, 1, 1], _plateMask),
        ([0.0, 0.0, 0.0, 0.8], [0.5, 0.5, 0.5, 0.5], _riceMask),
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
      ]);
      final dets = postprocessScan(logits: l, boxes: b, masks: m, spec: _spec());
      expect(dets.map((d) => d.classIndex), [1, 3]);
    });

    test('bentuk keluaran salah -> FormatException', () {
      expect(() => postprocessScan(logits: [0], boxes: [0], masks: [0], spec: _spec()), throwsFormatException);
    });
  });

  group('porsi & hasil', () {
    test('hidangan (nasi putih) di piring: selalu 1 porsi standar, berapa pun luasnya', () {
      final (l, b, m) = _outputs([
        ([0.9, 0.0, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask),
        ([0.0, 0.0, 0.9], [0.5, 0.5, 1.0, 1.0], _plateMask),
        ([0.0, 0.0, 0.0], [0.5, 0.5, 1.0, 1.0], _plateMask),
      ]);
      final spec = _spec();
      final result = buildScanResult(postprocessScan(logits: l, boxes: b, masks: m, spec: spec), spec, foods);
      final item = result.items.single;
      expect(item.grams, 150);
      expect(item.pieces, 1);
      expect(item.confident, isTrue);
      expect(result.total.calories, closeTo(foods['nasi_putih']!.nutritionFor(150).calories, 1e-6));

      // Nasi sangat kecil di piring besar: tetap 1 porsi.
      final tiny = buildScanResult([_det(2, _plateMask), _det(0, _leftMask)], spec, foods).items.single;
      expect(tiny.grams, 150);
    });

    test('3 potong tempe di satu piring -> satu item, 3 × porsi', () {
      final spec = _spec();
      final tempe = [
        _det(3, [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        _det(3, _leftMask),
        _det(3, _rightMask),
      ];
      final result = buildScanResult([_det(2, _plateMask), ...tempe], spec, foods);
      final item = result.items.single;
      expect(item.pieces, 3);
      expect(item.mergePieces, isFalse);
      expect(item.grams, 120); // 3 × 40 g
    });

    test('tempe di dua piring berbeda -> dua item', () {
      final spec = _spec();
      final result = buildScanResult(
        [_det(2, _plateLeft), _det(2, _plateRight), _det(3, _bitLeft), _det(3, _bitRight)],
        spec,
        foods,
      );
      expect(result.items.length, 2);
      expect(result.items.map((i) => i.pieces), [1, 1]);
    });

    test('ganti makanan: potong -> hidangan = 1 porsi; hidangan -> potong = porsi × jumlah', () {
      final spec = _spec();
      final tempe = buildScanResult(
        [
          _det(2, _plateMask),
          _det(3, _leftMask),
          _det(3, _rightMask),
          _det(3, [1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        ],
        spec,
        foods,
      ).items.single;
      expect(tempe.pieces, 3);
      final rice = swapFood(tempe, foods['nasi_putih']!, spec);
      expect(rice.grams, 150);
      expect(rice.mergePieces, isTrue);

      final nasi = buildScanResult(
        [_det(2, _plateMask), _det(0, _leftMask), _det(0, _rightMask)],
        spec,
        foods,
      ).items.single;
      expect(nasi.pieces, 2);
      expect(nasi.grams, 150);
      final back = swapFood(nasi, foods['tempe_goreng']!, spec);
      expect(back.grams, 80); // 2 × 40 g
      expect(back.mergePieces, isFalse);
    });

    test('tanpa piring -> porsi standar; skor di bawah threshold -> bukan "yakin"', () {
      final (l, b, m) = _outputs([
        ([0.4, 0.0, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask),
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
        ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
      ]);
      final spec = _spec();
      final item = buildScanResult(
        postprocessScan(logits: l, boxes: b, masks: m, spec: spec),
        spec,
        foods,
      ).items.single;
      expect(item.grams, foods['nasi_putih']!.servingSize);
      expect(item.confident, isFalse);
    });
  });

  test('always_ask: skor di atas threshold tetap "perkiraan" dan tidak dihitung', () {
    final tempe = _det(3, _riceMask);
    final item = buildScanResult([tempe], _spec(alwaysAsk: {3}), foods).items.single;
    expect(item.confident, isFalse);
    expect(item.included, isFalse);
    expect(buildScanResult([tempe], _spec(), foods).items.single.confident, isTrue);
  });

  test('aturan sama persis dengan Python (fixture make_fixture.py)', () {
    final fx = jsonDecode(File('test/fixtures/food_scanner/rules.json').readAsStringSync()) as Map<String, dynamic>;
    final spec = ScannerSpec.fromJson(fx['spec'] as Map<String, dynamic>);
    List<double> list(String k) => [for (final v in fx[k] as List) (v as num).toDouble()];
    final dets = postprocessScan(logits: list('logits'), boxes: list('boxes'), masks: list('masks'), spec: spec);
    final expected = fx['detections'] as List;
    expect(dets.length, expected.length);
    for (var i = 0; i < dets.length; i++) {
      final e = expected[i] as Map<String, dynamic>;
      expect(dets[i].query, e['query']);
      expect(dets[i].classIndex, e['class']);
      expect(dets[i].score, closeTo((e['score'] as num).toDouble(), 1e-6));
      expect(dets[i].maskPixels, e['pixels']);
      expect(dets[i].alternatives.map((a) => a.$1).toList(), e['alternatives']);
    }
    final items = buildScanResult(dets, spec, foods).items;
    final expectedItems = fx['items'] as List;
    expect(items.length, expectedItems.length);
    for (var i = 0; i < items.length; i++) {
      final e = expectedItems[i] as Map<String, dynamic>;
      expect(items[i].food.id, e['food_id']);
      expect(items[i].grams, (e['grams'] as num).toDouble());
      expect(items[i].pieces, e['pieces']);
      expect(items[i].confident, e['confident']);
      expect(items[i].detection!.maskPixels, e['pixels']);
    }
    // Fixture: potongan sejenis di piring yang sama jadi satu item (2 tempe = 2 potong, 80 g);
    // bakso (hidangan) tetap 1 porsi walau 2 butir.
    expect(items.where((i) => i.food.id == 'bakso').length, 2);
    expect(items.where((i) => i.food.id == 'tempe_goreng' && i.pieces == 2).length, 1);
  });

  test('pra-proses: normalisasi mean/std per kanal', () {
    final image = img.Image(width: 2, height: 1);
    image.setPixelRgb(0, 0, 255, 0, 128);
    image.setPixelRgb(1, 0, 0, 255, 0);
    final t = normalizedTensor(image, mean: const [0.5, 0.5, 0.5], std: const [0.5, 0.5, 0.5]);
    expect(t.length, 6);
    expect(t[0], closeTo(1.0, 1e-6)); // R piksel 0
    expect(t[1], closeTo(-1.0, 1e-6)); // R piksel 1
    expect(t[3], closeTo(1.0, 1e-6)); // G piksel 1
  });

  test('pra-proses: PNG abu-abu (1 kanal) terbaca di ketiga kanal', () async {
    final gray = img.Image(width: 2, height: 2, numChannels: 1)..clear(img.ColorUint8.rgb(128, 128, 128));
    for (final png in [img.encodePng(gray), img.encodePng(gray.convert(numChannels: 2, alpha: 255))]) {
      final photo = await decodePhoto(Uint8List.fromList(png));
      final t = photoToTensor(photo, size: 2, mean: const [0, 0, 0], std: const [1, 1, 1]);
      for (final v in t.tensor) {
        expect(v, closeTo(128 / 255, 1e-3));
      }
    }
  });

  testWidgets('layar pindai: hasil tampil, item bisa dihapus', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400); // HP: 360 × 800 dp
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
    final spec = _spec();
    final (l, b, m) = _outputs([
      ([0.9, 0.2, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask),
      ([0.0, 0.0, 0.9], [0.5, 0.5, 1.0, 1.0], _plateMask),
      ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
    ]);
    final result = buildScanResult(
      postprocessScan(logits: l, boxes: b, masks: m, spec: spec),
      spec,
      foods,
      imageWidth: 8,
      imageHeight: 8,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foodScannerProvider.overrideWithValue(_FakeScanner(spec, result))],
        child: MaterialApp(
          home: FoodScanScreen(mealType: 'makan_siang', initialImage: png),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1 makanan dihitung'), findsOneWidget);
    expect(find.text('Nasi putih'), findsWidgets);
    expect(find.textContaining('Simpan ·'), findsOneWidget);

    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    expect(find.text('Bukan ini? Pilih tebakan lain'), findsOneWidget);
    await tester.tap(find.text('Hapus dari hasil'));
    await tester.pumpAndSettle();
    expect(find.text('Semua makanan dihapus dari hasil'), findsOneWidget);
    expect(find.text('Tidak ada makanan yang terdeteksi'), findsNothing);
  });

  testWidgets('layar pindai: ganti tebakan memakai porsi standar makanan baru', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
    final spec = _spec();
    final (l, b, m) = _outputs([
      ([0.9, 0.2, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask),
      ([0.0, 0.0, 0.9], [0.5, 0.5, 1.0, 1.0], _plateMask),
      ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
    ]);
    final result = buildScanResult(
      postprocessScan(logits: l, boxes: b, masks: m, spec: spec),
      spec,
      foods,
      imageWidth: 8,
      imageHeight: 8,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foodScannerProvider.overrideWithValue(_FakeScanner(spec, result))],
        child: MaterialApp(
          home: FoodScanScreen(mealType: 'makan_siang', initialImage: png),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(ListTile).first);
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, foods['nasi_goreng']!.name));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();
    expect(find.textContaining('± 250 '), findsOneWidget); // 1 porsi nasi goreng
  });

  testWidgets('layar pindai: tombol 2× menggandakan porsi hidangan', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
    final spec = _spec();
    final result = buildScanResult(
      [_det(2, _plateMask), _det(0, _riceMask)],
      spec,
      foods,
      imageWidth: 8,
      imageHeight: 8,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foodScannerProvider.overrideWithValue(_FakeScanner(spec, result))],
        child: MaterialApp(
          home: FoodScanScreen(mealType: 'makan_siang', initialImage: png),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.byType(ListTile).first);
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '2×'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();
    final kcal = foods['nasi_putih']!.nutritionFor(300).calories;
    expect(find.text('Simpan · ${formatThousands(kcal)} kkal'), findsOneWidget);
  });

  testWidgets('layar pindai: jumlah potong tampil dan ikut tombol potong', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
    final spec = _spec();
    final result = buildScanResult(
      [
        _det(2, _plateMask),
        _det(3, [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
        _det(3, _leftMask),
        _det(3, _rightMask),
      ],
      spec,
      foods,
      imageWidth: 8,
      imageHeight: 8,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foodScannerProvider.overrideWithValue(_FakeScanner(spec, result))],
        child: MaterialApp(
          home: FoodScanScreen(mealType: 'makan_siang', initialImage: png),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('3 potong'), findsOneWidget);
    // Baris item bisa tertutup bilah Simpan di bawah: geser daftar dulu.
    await tester.drag(find.byKey(const ValueKey('result')), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(ListTile).first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '2 potong'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();
    expect(find.text('2 potong'), findsOneWidget);
    expect(find.textContaining('± 80 '), findsOneWidget);
  });

  testWidgets('layar pindai: item perkiraan tidak dihitung sampai dicentang', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
    final spec = _spec(); // threshold 0,5; minScore 0,3
    final (l, b, m) = _outputs([
      ([0.4, 0.2, 0.0], [0.5, 0.5, 0.5, 0.5], _riceMask),
      ([0.0, 0.0, 0.9], [0.5, 0.5, 1.0, 1.0], _plateMask),
      ([0.0, 0.0, 0.0], [0, 0, 0, 0], _riceMask),
    ]);
    final result = buildScanResult(
      postprocessScan(logits: l, boxes: b, masks: m, spec: spec),
      spec,
      foods,
      imageWidth: 8,
      imageHeight: 8,
    );
    expect(result.items.single.confident, isFalse);
    expect(result.total.calories, 0);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foodScannerProvider.overrideWithValue(_FakeScanner(spec, result))],
        child: MaterialApp(
          home: FoodScanScreen(mealType: 'makan_siang', initialImage: png),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('0 dari 1 makanan dihitung'), findsOneWidget);
    FilledButton save() => tester.widget<FilledButton>(
      find.ancestor(of: find.textContaining('Simpan ·'), matching: find.byWidgetPredicate((w) => w is FilledButton)),
    );
    expect(save().onPressed, isNull);

    await tester.ensureVisible(find.byType(Checkbox));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox));
    await tester.pumpAndSettle();
    expect(find.text('1 makanan dihitung'), findsOneWidget);
    expect(save().onPressed, isNotNull);
    expect(find.text('Simpan · 0 kkal'), findsNothing);
  });

  test('makanan manual: 1 porsi standar, tanpa outline, jenis porsi mengikuti label', () {
    final spec = _spec();
    final nasi = manualScanItem(foods['nasi_putih']!, spec);
    expect(nasi.detection, isNull);
    expect(nasi.isManual, isTrue);
    expect(nasi.included, isTrue);
    expect(nasi.grams, foods['nasi_putih']!.servingSize);
    expect(nasi.mergePieces, isTrue); // kelas pemindai menang
    expect(manualScanItem(foods['tempe_goreng']!, spec).mergePieces, isFalse);
    final bakso = foods.values.firstWhere((f) => f.servingLabel.startsWith('1 mangkuk'));
    expect(manualScanItem(bakso, null).mergePieces, isTrue);
    final porsi = foods.values.firstWhere((f) => f.servingLabel == '1 porsi' && f.id != 'nasi_putih');
    expect(manualScanItem(porsi, null).mergePieces, isTrue);
    final potong = foods.values.firstWhere((f) => f.servingLabel == '1 potong');
    expect(manualScanItem(potong, null).mergePieces, isFalse);
  });

  testWidgets('layar pindai: tambah makanan yang terlewat dari daftar bawaan', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
    final spec = _spec();
    final result = buildScanResult(
      [_det(2, _plateMask), _det(0, _riceMask)],
      spec,
      foods,
      imageWidth: 8,
      imageHeight: 8,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foodScannerProvider.overrideWithValue(_FakeScanner(spec, result))],
        child: MaterialApp(
          home: FoodScanScreen(mealType: 'makan_siang', initialImage: png),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final kerupuk = foods['kerupuk']!;
    final before = result.total.calories;
    await tester.drag(find.byKey(const ValueKey('result')), const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tambah makanan yang terlewat'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'kerupuk');
    await tester.pumpAndSettle();
    await tester.tap(find.text(kerupuk.name).last);
    await tester.pumpAndSettle();
    expect(find.text('ditambahkan'), findsOneWidget);
    final total = formatThousands(before + kerupuk.perServing.calories);
    expect(find.text('Simpan · $total kkal'), findsOneWidget);
  });

  testWidgets('layar pindai: kosong -> tambah makanan manual membuka daftar hasil', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    final png = Uint8List.fromList(img.encodePng(img.Image(width: 8, height: 8)));
    final spec = _spec();
    final result = ScanResult(items: const [], containers: const [], imageWidth: 8, imageHeight: 8);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [foodScannerProvider.overrideWithValue(_FakeScanner(spec, result))],
        child: MaterialApp(
          home: FoodScanScreen(mealType: 'makan_siang', initialImage: png),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tidak ada makanan yang terdeteksi'), findsOneWidget);
    await tester.tap(find.text('Tambah makanan manual'));
    await tester.pumpAndSettle();
    expect(find.text('Pilihan populer'), findsOneWidget);
    await tester.tap(find.text(foods['nasi_putih']!.name).last);
    await tester.pumpAndSettle();
    expect(find.text('1 makanan dihitung'), findsOneWidget);
    expect(find.text('ditambahkan'), findsOneWidget);
  });
}

class _FakeScanner implements FoodScanner {
  @override
  final ScannerSpec spec;
  final ScanResult result;
  _FakeScanner(this.spec, this.result);

  @override
  Future<ScanResult> scan(Uint8List imageBytes) async => result;
}
