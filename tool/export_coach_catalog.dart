// Menyalin database makanan + metadata AI Coach ke JSON untuk mesin hitung
// versi TypeScript di Edge Function, supaya data di HP dan server sama.
//
// Jalankan dari root project:
//   dart run tool/export_coach_catalog.dart
import 'dart:io';

import 'package:purefit/features/ai_coach/engine/catalog_export.dart';

void main() {
  final file = File(coachCatalogPath);
  file.parent.createSync(recursive: true);
  file.writeAsStringSync(coachCatalogJson());
  stdout.writeln('Menulis $coachCatalogPath');
}
