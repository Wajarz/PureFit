// Membuat migration SQL berisi seed database makanan dari data Dart bawaan.
//
// Jalankan dari root project:
//   dart run tool/generate_food_seed.dart
//
// Hasilnya ditulis ke supabase/migrations/20261118000100_seed_food_items.sql.
// Data di aplikasi (offline) dan di Supabase jadi selalu sama.
import 'dart:io';

import 'package:purefit/features/food_database/data/indonesian_food_data.dart';

const _outputPath =
    'supabase/migrations/20261118000100_seed_food_items.sql';

String _quote(String value) => "'${value.replaceAll("'", "''")}'";

String _number(double value) =>
    value == value.roundToDouble() ? value.toStringAsFixed(0) : '$value';

void main() {
  final buffer = StringBuffer()
    ..writeln('-- File ini DIBUAT OTOMATIS oleh tool/generate_food_seed.dart.')
    ..writeln('-- Jangan edit manual; ubah lib/features/food_database/data/indonesian_food_data.dart')
    ..writeln('-- lalu jalankan ulang: dart run tool/generate_food_seed.dart')
    ..writeln('--')
    ..writeln('-- Nilai gizi per 100 g/ml adalah perkiraan berbasis TKPI & referensi umum.')
    ..writeln()
    ..writeln('insert into public.food_items (')
    ..writeln('  slug, name, category, aliases, serving_label, serving_size, serving_unit,')
    ..writeln('  calories_per_100, protein_per_100, carbs_per_100, fat_per_100, source')
    ..writeln(') values');

  final rows = <String>[];
  for (final food in indonesianFoods) {
    final aliases = food.aliases.isEmpty
        ? "'{}'::text[]"
        : 'array[${food.aliases.map(_quote).join(', ')}]::text[]';
    rows.add(
      '  (${_quote(food.id)}, ${_quote(food.name)}, ${_quote(food.category)}, '
      '$aliases, ${_quote(food.servingLabel)}, ${_number(food.servingSize)}, '
      '${_quote(food.unit)}, ${_number(food.caloriesPer100)}, '
      '${_number(food.proteinPer100)}, ${_number(food.carbsPer100)}, '
      "${_number(food.fatPer100)}, 'purefit')",
    );
  }
  buffer
    ..writeln(rows.join(',\n'))
    ..writeln('on conflict (slug) do update set')
    ..writeln('  name = excluded.name,')
    ..writeln('  category = excluded.category,')
    ..writeln('  aliases = excluded.aliases,')
    ..writeln('  serving_label = excluded.serving_label,')
    ..writeln('  serving_size = excluded.serving_size,')
    ..writeln('  serving_unit = excluded.serving_unit,')
    ..writeln('  calories_per_100 = excluded.calories_per_100,')
    ..writeln('  protein_per_100 = excluded.protein_per_100,')
    ..writeln('  carbs_per_100 = excluded.carbs_per_100,')
    ..writeln('  fat_per_100 = excluded.fat_per_100;');

  File(_outputPath).writeAsStringSync(buffer.toString());
  stdout.writeln('Menulis ${indonesianFoods.length} makanan ke $_outputPath');
}
