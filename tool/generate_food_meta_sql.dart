// Membuat migration SQL yang menambah kolom pelengkap mesin hitung AI Coach
// ke tabel food_items (waktu makan, tag, alergen, perkiraan harga) dan
// mengisinya dari lib/features/food_database/data/food_meta.dart.
//
// Jalankan dari root project:
//   dart run tool/generate_food_meta_sql.dart
//
// Data di aplikasi (offline) dan di Supabase jadi selalu sama.
import 'dart:io';

import 'package:purefit/features/food_database/data/food_meta.dart';

const _outputPath =
    'supabase/migrations/20261204000000_food_items_coach_meta.sql';

String _quote(String value) => "'${value.replaceAll("'", "''")}'";

String _array(Iterable<String> values) {
  final list = values.toList()..sort();
  return list.isEmpty ? "'{}'::text[]" : 'array[${list.map(_quote).join(', ')}]::text[]';
}

void main() {
  final buffer = StringBuffer()
    ..writeln('-- File ini DIBUAT OTOMATIS oleh tool/generate_food_meta_sql.dart.')
    ..writeln('-- Jangan edit manual; ubah lib/features/food_database/data/food_meta.dart')
    ..writeln('-- lalu jalankan ulang: dart run tool/generate_food_meta_sql.dart')
    ..writeln('--')
    ..writeln('-- Kolom pelengkap untuk mesin hitung AI Coach (meal plan & rekomendasi menu).')
    ..writeln('-- Harga adalah perkiraan per porsi standar; alergen dicatat konservatif.')
    ..writeln()
    ..writeln('alter table public.food_items')
    ..writeln("  add column if not exists food_role text check (food_role in ('pokok', 'lauk', 'sayur', 'lengkap', 'camilan')),")
    ..writeln("  add column if not exists meal_times text[] not null default '{}',")
    ..writeln("  add column if not exists tags text[] not null default '{}',")
    ..writeln("  add column if not exists allergens text[] not null default '{}',")
    ..writeln('  add column if not exists price_rp integer check (price_rp is null or price_rp between 0 and 1000000);')
    ..writeln()
    ..writeln('create index if not exists food_items_meal_times_idx on public.food_items using gin (meal_times);')
    ..writeln('create index if not exists food_items_allergens_idx on public.food_items using gin (allergens);')
    ..writeln()
    ..writeln('update public.food_items as f set')
    ..writeln('  food_role = v.food_role,')
    ..writeln('  meal_times = v.meal_times,')
    ..writeln('  tags = v.tags,')
    ..writeln('  allergens = v.allergens,')
    ..writeln('  price_rp = v.price_rp')
    ..writeln('from (values');

  final slugs = foodMeta.keys.toList()..sort();
  final rows = <String>[];
  for (final slug in slugs) {
    final meta = foodMeta[slug]!;
    rows.add(
      '  (${_quote(slug)}, ${_quote(meta.role.name)}, '
      '${_array(meta.mealTimes.map((t) => t.key))}, ${_array(meta.tags)}, '
      '${_array(meta.allergens)}, ${meta.priceRp})',
    );
  }
  buffer
    ..writeln(rows.join(',\n'))
    ..writeln(') as v(slug, food_role, meal_times, tags, allergens, price_rp)')
    ..writeln('where f.slug = v.slug and f.created_by is null;');

  File(_outputPath).writeAsStringSync(buffer.toString());
  stdout.writeln('Menulis ${slugs.length} baris metadata ke $_outputPath');
}
