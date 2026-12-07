-- PureFit 1.1: 9 menu lokal baru (sarapan & camilan) supaya saran menu
-- AI Coach lebih bervariasi. Sama dengan tambahan di
-- lib/features/food_database/data/indonesian_food_data.dart dan food_meta.dart.
-- Nilai gizi per 100 g adalah perkiraan berbasis TKPI & referensi umum.

insert into public.food_items (
  slug, name, category, aliases, serving_label, serving_size, serving_unit,
  calories_per_100, protein_per_100, carbs_per_100, fat_per_100, source,
  food_role, meal_times, tags, allergens, price_rp
) values
  ('bubur_kacang_hijau', 'Bubur kacang hijau', 'Hidangan', array['burjo', 'bubur kacang ijo']::text[], '1 mangkuk', 200, 'g', 110, 4.5, 19, 2, 'purefit',
   'camilan', array['camilan', 'sarapan']::text[], array['halal', 'manis', 'vegan', 'vegetarian']::text[], '{}'::text[], 6000),
  ('nasi_tim_ayam', 'Nasi tim ayam', 'Hidangan', array['nasi tim']::text[], '1 mangkuk', 250, 'g', 110, 6, 15, 3, 'purefit',
   'lengkap', array['makan_siang', 'sarapan']::text[], array['halal']::text[], '{}'::text[], 12000),
  ('oatmeal_pisang', 'Oatmeal pisang', 'Hidangan', array['oatmeal', 'overnight oat']::text[], '1 mangkuk', 250, 'g', 95, 3, 17, 1.8, 'purefit',
   'lengkap', array['sarapan']::text[], array['halal', 'vegan', 'vegetarian']::text[], array['gluten']::text[], 7000),
  ('roti_gandum_telur', 'Roti gandum isi telur', 'Hidangan', array['sandwich telur', 'roti isi telur']::text[], '1 tangkup', 120, 'g', 220, 11, 24, 8, 'purefit',
   'lengkap', array['sarapan']::text[], array['halal', 'vegetarian']::text[], array['gluten', 'telur']::text[], 9000),
  ('pepes_tahu', 'Pepes tahu', 'Lauk Nabati', array['pepes']::text[], '1 bungkus', 100, 'g', 95, 8, 3, 5.5, 'purefit',
   'lauk', array['makan_malam', 'makan_siang', 'sarapan']::text[], array['halal', 'vegetarian']::text[], array['kedelai', 'telur']::text[], 4000),
  ('jagung_bakar', 'Jagung bakar', 'Jajanan & Gorengan', '{}'::text[], '1 buah', 150, 'g', 120, 3.5, 25, 1.5, 'purefit',
   'camilan', array['camilan']::text[], array['halal', 'vegan', 'vegetarian']::text[], '{}'::text[], 8000),
  ('getuk', 'Getuk singkong', 'Jajanan & Gorengan', array['gethuk']::text[], '2 potong', 70, 'g', 210, 1, 45, 3, 'purefit',
   'camilan', array['camilan']::text[], array['halal', 'manis', 'vegan', 'vegetarian']::text[], '{}'::text[], 3000),
  ('puding_susu', 'Puding susu', 'Jajanan & Gorengan', array['puding']::text[], '1 cup', 100, 'g', 110, 3, 18, 3, 'purefit',
   'camilan', array['camilan']::text[], array['halal', 'manis', 'vegetarian']::text[], array['susu']::text[], 5000),
  ('rujak_buah', 'Rujak buah', 'Buah', array['rujak']::text[], '1 porsi', 200, 'g', 90, 1, 20, 1.5, 'purefit',
   'camilan', array['camilan']::text[], array['halal', 'manis', 'pedas', 'vegan', 'vegetarian']::text[], array['kacang']::text[], 8000)
on conflict (slug) do update set
  name = excluded.name,
  category = excluded.category,
  aliases = excluded.aliases,
  serving_label = excluded.serving_label,
  serving_size = excluded.serving_size,
  serving_unit = excluded.serving_unit,
  calories_per_100 = excluded.calories_per_100,
  protein_per_100 = excluded.protein_per_100,
  carbs_per_100 = excluded.carbs_per_100,
  fat_per_100 = excluded.fat_per_100,
  food_role = excluded.food_role,
  meal_times = excluded.meal_times,
  tags = excluded.tags,
  allergens = excluded.allergens,
  price_rp = excluded.price_rp;
