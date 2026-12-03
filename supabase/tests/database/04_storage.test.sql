-- Tes: bucket Storage & aturan folder per user
-- Jalankan: supabase test db
begin;
create extension if not exists pgtap with schema extensions;
select * from no_plan();

insert into auth.users (id, email) values
  ('11111111-1111-1111-1111-111111111111', 'a@test.local'),
  ('22222222-2222-2222-2222-222222222222', 'b@test.local');

select results_eq(
  $$select id, public, file_size_limit from storage.buckets
      where id in ('avatars', 'food-photos') order by id$$,
  $$values ('avatars'::text, true, 2097152::bigint), ('food-photos'::text, false, 5242880::bigint)$$,
  'Bucket avatars (public, 2 MB) & food-photos (private, 5 MB) tersedia');

-- ---- A mengunggah ke foldernya sendiri ----------------------------------
select set_config('request.jwt.claims',
  '{"sub": "11111111-1111-1111-1111-111111111111", "role": "authenticated"}', true);
set local role authenticated;

select lives_ok(
  $$insert into storage.objects (bucket_id, name, owner_id)
      values ('food-photos', '11111111-1111-1111-1111-111111111111/makan-siang.jpg',
              '11111111-1111-1111-1111-111111111111')$$,
  'A bisa mengunggah foto makanan ke foldernya sendiri');

select lives_ok(
  $$insert into storage.objects (bucket_id, name, owner_id)
      values ('avatars', '11111111-1111-1111-1111-111111111111/avatar.jpg',
              '11111111-1111-1111-1111-111111111111')$$,
  'A bisa mengunggah foto profil ke foldernya sendiri');

select throws_ok(
  $$insert into storage.objects (bucket_id, name, owner_id)
      values ('food-photos', '22222222-2222-2222-2222-222222222222/palsu.jpg',
              '11111111-1111-1111-1111-111111111111')$$,
  '42501', null,
  'A tidak bisa mengunggah ke folder milik B');

select throws_ok(
  $$insert into storage.objects (bucket_id, name, owner_id)
      values ('food-photos', 'tanpa-folder.jpg', '11111111-1111-1111-1111-111111111111')$$,
  '42501', null,
  'File wajib berada di folder id user');

-- ---- B tidak bisa melihat file A -----------------------------------------
reset role;
select set_config('request.jwt.claims',
  '{"sub": "22222222-2222-2222-2222-222222222222", "role": "authenticated"}', true);
set local role authenticated;

select is(
  (select count(*)::int from storage.objects where bucket_id in ('avatars', 'food-photos')),
  0,
  'B tidak bisa melihat file milik A');

select * from finish();
rollback;
