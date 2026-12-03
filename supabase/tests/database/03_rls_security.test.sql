-- Tes: keamanan RLS antar-user, akses anon, dan hapus akun
-- Jalankan: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'a@test.local'),
  ('22222222-2222-2222-2222-222222222222', 'b@test.local');

-- Makanan custom milik A dengan id tetap, supaya bisa dicoba dipakai B
insert into public.foods (id, name, serving_size, calories, created_by)
  overriding system value
  values (900001, 'Smoothie buatan A', 300, 220, '11111111-1111-1111-1111-111111111111');

-- ---- Data milik A ----------------------------------------------------
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);
set local role authenticated;

insert into public.food_logs (food_id, meal_type) values (900001, 'breakfast');
insert into public.workouts (activity_type, started_at, calories_burned) values ('walking', now(), 100);
insert into public.weight_logs (weight_kg) values (70);

select is((select count(*)::int from public.food_logs), 1, 'A bisa melihat catatan makannya sendiri');
select is((select count(*)::int from public.foods where id = 900001), 1, 'A bisa melihat makanan custom miliknya');

-- ---- B mencoba mengakses data A ---------------------------------------
reset role;
select set_config('request.jwt.claims',
  '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}', true);
set local role authenticated;

select is((select count(*)::int from public.food_logs),   0, 'B tidak bisa melihat food_logs A');
select is((select count(*)::int from public.workouts),    0, 'B tidak bisa melihat workouts A');
select is((select count(*)::int from public.weight_logs), 0, 'B tidak bisa melihat weight_logs A');
select is((select count(*)::int from public.profiles),    1, 'B hanya melihat profilnya sendiri');
select is((select count(*)::int from public.foods where id = 900001), 0, 'B tidak bisa melihat makanan custom A');
select ok((select count(*) from public.foods where created_by is null) > 40, 'B bisa melihat katalog makanan global');

update public.profiles set full_name = 'diretas' where id = '11111111-1111-1111-1111-111111111111';
update public.foods set calories = 0 where name = 'Nasi putih';
delete from public.food_logs;

select throws_ok(
  $$insert into public.food_logs (user_id, food_name, meal_type, calories)
      values ('11111111-1111-1111-1111-111111111111', 'x', 'snack', 1)$$,
  '42501', null,
  'B tidak bisa menulis catatan atas nama A');

select throws_ok(
  $$insert into public.foods (name, serving_size, calories, created_by, is_verified)
      values ('x', 1, 1, auth.uid(), true)$$,
  '42501', null,
  'User tidak bisa menandai makanannya sebagai terverifikasi');

select throws_ok(
  $$insert into public.food_logs (food_id, meal_type) values (900001, 'snack')$$,
  '23503', null,
  'B tidak bisa memakai makanan custom milik A');

select throws_ok(
  $$select public.compute_profile_targets()$$,
  '42501', null,
  'Fungsi trigger tidak bisa dipanggil langsung lewat API');

-- ---- Cek sebagai admin: data A tidak berubah ---------------------------
reset role;
select is(
  (select full_name from public.profiles where id = '11111111-1111-1111-1111-111111111111'),
  null,
  'Upaya B mengubah profil A tidak berpengaruh');
select is(
  (select calories from public.foods where name = 'Nasi putih'),
  130.0::numeric(7,1),
  'Upaya B mengubah katalog global tidak berpengaruh');
select is(
  (select count(*)::int from public.food_logs where user_id = '11111111-1111-1111-1111-111111111111'),
  1,
  'Upaya B menghapus catatan A tidak berpengaruh');

-- ---- Anon (belum login) ----------------------------------------------
set local role anon;
select throws_ok($$select * from public.profiles$$, '42501', null, 'Anon tidak bisa membaca profiles');
select throws_ok($$select * from public.foods$$,    '42501', null, 'Anon tidak bisa membaca foods');
select throws_ok($$select public.get_daily_summary()$$, '42501', null, 'Anon tidak bisa memanggil RPC');

-- ---- Hapus akun A -> semua datanya ikut terhapus -----------------------
reset role;
delete from auth.users where id = '11111111-1111-1111-1111-111111111111';

select results_eq(
  $$select
      (select count(*)::int from public.profiles    where id      = '11111111-1111-1111-1111-111111111111'),
      (select count(*)::int from public.food_logs   where user_id = '11111111-1111-1111-1111-111111111111'),
      (select count(*)::int from public.workouts    where user_id = '11111111-1111-1111-1111-111111111111'),
      (select count(*)::int from public.weight_logs where user_id = '11111111-1111-1111-1111-111111111111'),
      (select count(*)::int from public.foods       where created_by = '11111111-1111-1111-1111-111111111111')$$,
  $$values (0, 0, 0, 0, 0)$$,
  'Hapus akun menghapus semua data milik user tersebut');

select ok((select count(*) from public.foods where created_by is null) > 40, 'Katalog global tetap utuh');

select * from finish();
rollback;
