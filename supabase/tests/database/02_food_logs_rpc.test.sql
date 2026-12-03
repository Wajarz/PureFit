-- Tes: catat makan, olahraga, dan fungsi RPC
-- Jalankan: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'a@test.local');

select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);
set local role authenticated;

update public.profiles
   set gender = 'male', birth_date = (current_date - interval '23 years')::date,
       height_cm = 170, weight_kg = 70, activity_level = 'moderately_active',
       goal_type = 'weight_loss'
 where id = auth.uid();

-- ---- search_foods ----------------------------------------------------
select is(
  (select name from public.search_foods('nasi gorng', 5) limit 1),
  'Nasi goreng',
  'search_foods tetap menemukan makanan walau salah ketik');

select is_empty(
  $$select * from public.search_foods('%', 5)$$,
  'Karakter % diperlakukan sebagai teks biasa, bukan wildcard');

-- ---- food_logs -------------------------------------------------------
insert into public.food_logs (food_id, meal_type, servings, food_name, calories)
  select id, 'lunch', 1.5, 'nama palsu', 1 from public.foods where name = 'Nasi goreng';

select results_eq(
  $$select food_name, calories, protein_g, log_date = public.user_today()
      from public.food_logs where meal_type = 'lunch'$$,
  $$values ('Nasi goreng'::text, 495.0::numeric(7,1), 13.5::numeric(6,1), true)$$,
  'Gizi diisi otomatis dari katalog (330 kkal x 1,5 porsi), tanggal = hari ini');

update public.food_logs set servings = 2 where meal_type = 'lunch';

select is(
  (select calories from public.food_logs where meal_type = 'lunch'),
  660.0::numeric(7,1),
  'Ubah jumlah porsi -> kalori dihitung ulang');

insert into public.food_logs (food_name, meal_type, calories, protein_g)
  values ('Es kopi susu', 'snack', 180, 4);

select is(
  (select calories from public.food_logs where meal_type = 'snack'),
  180.0::numeric(7,1),
  'Input makanan manual (tanpa food_id) tersimpan apa adanya');

select throws_ok(
  $$insert into public.food_logs (food_name, meal_type, calories, photo_path)
      values ('x', 'snack', 1, '22222222-2222-2222-2222-222222222222/foto.jpg')$$,
  '23514', null,
  'photo_path harus berada di folder milik user sendiri');

-- ---- workouts & RPC --------------------------------------------------
insert into public.workouts (activity_type, started_at, ended_at, duration_seconds, distance_m, calories_burned)
  values ('running', now() - interval '30 minutes', now(), 1800, 5000, 300);

select is(
  (select (s ->> 'remaining_calories')::numeric from public.get_daily_summary() s),
  1521::numeric,
  'get_daily_summary: sisa = target 2061 - makan 840 + olahraga 300');

select is(
  (select s -> 'meals' ->> 'lunch' from public.get_daily_summary() s),
  '660.0',
  'get_daily_summary: kalori per waktu makan');

select results_eq(
  $$select count(*)::int, sum(calories_in), sum(calories_out)
      from public.get_calorie_history(public.user_today() - 6, public.user_today())$$,
  $$values (7, 840.0::numeric, 300.0::numeric)$$,
  'get_calorie_history: 7 hari, hari tanpa data tetap muncul');

select throws_ok(
  $$select * from public.get_calorie_history('2020-01-01', '2026-01-01')$$,
  '22023', null,
  'get_calorie_history menolak rentang lebih dari 366 hari');

select * from finish();
rollback;
