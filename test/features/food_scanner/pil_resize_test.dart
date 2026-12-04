import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:purefit/features/food_scanner/data/pil_resize.dart';

void main() {
  const dir = 'test/fixtures/food_scanner/resize';
  final cases = jsonDecode(File('$dir/cases.json').readAsStringSync()) as List;

  for (final c in cases) {
    final name = c['name'] as String;
    test('resizeBilinearLikePil sama dengan PIL BILINEAR: $name', () {
      final src = img.decodePng(File('$dir/${name}_in.png').readAsBytesSync())!;
      final expected = img.decodePng(File('$dir/${name}_out.png').readAsBytesSync())!;
      final out = resizeBilinearLikePil(src, expected.width, expected.height);
      final a = out.getBytes(order: img.ChannelOrder.rgb);
      final b = expected.convert(numChannels: 3).getBytes(order: img.ChannelOrder.rgb);
      expect(a.length, b.length);
      var maxDiff = 0;
      for (var i = 0; i < a.length; i++) {
        final d = (a[i] - b[i]).abs();
        if (d > maxDiff) maxDiff = d;
      }
      expect(maxDiff, lessThanOrEqualTo(1));
    });
  }
}
