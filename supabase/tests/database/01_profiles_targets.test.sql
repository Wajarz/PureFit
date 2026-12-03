-- Tes: profil otomatis saat sign up & perhitungan target kalori
-- Jalankan: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

insert into auth.users (id, email, raw_user_meta_data) values
  ('11111111-1111-1111-1111-111111111111', 'a@test.local', '{"full_name": "Budi"}'),
  ('22222222-2222-2222-2222-222222222222', 'b@test.local', '{}');

select is(
  (select full_name from public.profiles where id = '11111111-1111-1111-1111-111111111111'),
  'Budi',
  'Profil dibuat otomatis saat sign up, full_name dari metadata');

select is(
  (select daily_calorie_target from public.profiles where id = '11111111-1111-1111-1111-111111111111'),
  null,
  'Target masih kosong selama data profil belum lengkap');

-- ---- User A (pria) ---------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);
set local role authenticated;

update public.profiles
   set gender = 'male', birth_date = (current_date - interval '23 years')::date,
       height_cm = 170, weight_kg = 70, activity_level = 'moderately_active',
       goal_type = 'weight_loss', daily_calorie_target = 9999
 where id = auth.uid();

-- Dart: BMR 1652.5 -> TDEE 2561.375 -> target 2061 -> makro 154/206/68
select results_eq(
  'select daily_calorie_target, protein_target_g, carbs_target_g, fat_target_g from public.profiles',
  $$values (2061, 154, 206, 68)$$,
  'Target pria sama dengan CalorieCalculator, nilai palsu dari client diabaikan');

insert into public.weight_logs (weight_kg) values (68);

select results_eq(
  'select weight_kg, daily_calorie_target, protein_target_g, carbs_target_g, fat_target_g from public.profiles',
  $$values (68.0::numeric(5,1), 2030, 152, 203, 67)$$,
  'Catat berat 68 kg -> berat profil & target ikut diperbarui');

-- ---- User B (wanita) -------------------------------------------------
reset role;
select set_config('request.jwt.claims',
  '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}', true);
set local role authenticated;

update public.profiles
   set gender = 'female', birth_date = (current_date - interval '25 years')::date,
       height_cm = 160, weight_kg = 55, activity_level = 'sedentary', goal_type = 'maintain'
 where id = auth.uid();

-- Dart: BMR 1264 -> TDEE 1516.8 -> target 1516 -> makro 113/151/50
select results_eq(
  'select daily_calorie_target, protein_target_g, carbs_target_g, fat_target_g from public.profiles',
  $$values (1516, 113, 151, 50)$$,
  'Target wanita sama dengan CalorieCalculator');

select throws_ok(
  $$update public.profiles set height_cm = 10 where id = auth.uid()$$,
  '23514', null,
  'Tinggi badan tidak masuk akal ditolak');

select * from finish();
rollback;
