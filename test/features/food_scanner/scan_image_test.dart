import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:purefit/features/food_scanner/data/scan_image.dart';

const _dir = 'test/fixtures/food_scanner/preprocess';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized(); // decode dart:ui di test() biasa

  final cases = jsonDecode(File('$_dir/cases.json').readAsStringSync()) as List;
  for (final c in cases) {
    test('pra-proses persis sama dengan Python: ${c['name']}', () async {
      final photo = await decodePhoto(File('$_dir/${c['input']}').readAsBytesSync());
      final input = photoToTensor(
        photo,
        size: 32,
        mean: const [0.485, 0.456, 0.406],
        std: const [0.229, 0.224, 0.225],
      );
      final bytes = File('$_dir/${c['name']}.bin').readAsBytesSync();
      final expected = Float32List.sublistView(bytes);
      expect((input.width, input.height), (c['w'], c['h']));
      expect(input.tensor.length, expected.length);
      var maxDiff = 0.0;
      var wrong = 0;
      for (var i = 0; i < expected.length; i++) {
        if (input.tensor[i] != expected[i]) {
          wrong++;
          final d = (input.tensor[i] - expected[i]).abs();
          if (d > maxDiff) maxDiff = d;
        }
      }
      expect(wrong, 0, reason: '$wrong elemen beda, selisih maks. $maxDiff');
    });
  }

  test('decodePhoto: byte sampah -> FormatException', () async {
    await expectLater(decodePhoto(Uint8List.fromList([1, 2, 3, 4])), throwsFormatException);
  });
}
