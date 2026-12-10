import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  // Sumber palsu tidak melihat manifest; tanpa izin ini aliran GPS gagal diam-diam (DECISIONS #48).
  test('enableWakeLock: true butuh izin WAKE_LOCK di manifest', () {
    final source = File(
      'lib/features/workout_tracker/data/location_source.dart',
    ).readAsStringSync();
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    if (source.contains('enableWakeLock: true')) {
      expect(manifest, contains('android.permission.WAKE_LOCK'));
    }
  });
}
