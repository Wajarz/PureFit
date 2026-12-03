-- =====================================================================
-- PureFit: Storage (penyimpanan file foto)
--
--   avatars      : foto profil. PUBLIC -> bisa ditampilkan langsung lewat
--                  URL publik (getPublicUrl), maks 2 MB.
--   food-photos  : foto makanan. PRIVATE -> hanya pemilik yang bisa
--                  membuka (pakai createSignedUrl), maks 5 MB.
--
-- Aturan nama file: file WAJIB disimpan di folder bernama id user,
-- contoh: '<user_id>/avatar.jpg' atau '<user_id>/2026-12-03-siang.jpg'.
-- User hanya bisa mengunggah/mengubah/menghapus file di foldernya sendiri.
-- =====================================================================

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values
  ('avatars',     'avatars',     true,  2097152, array['image/jpeg', 'image/png', 'image/webp']),
  ('food-photos', 'food-photos', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
  set public             = excluded.public,
      file_size_limit    = excluded.file_size_limit,
      allowed_mime_types = excluded.allowed_mime_types;

-- ---------------------------------------------------------------------
-- avatars
-- (Membaca file lewat URL publik tidak butuh policy karena bucket public.
--  Policy select di bawah untuk list/download lewat API & untuk upsert.)
-- ---------------------------------------------------------------------
create policy "purefit avatars: baca folder sendiri"
  on storage.objects for select to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "purefit avatars: unggah ke folder sendiri"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "purefit avatars: ubah file sendiri"
  on storage.objects for update to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "purefit avatars: hapus file sendiri"
  on storage.objects for delete to authenticated
  using (bucket_id = 'avatars' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------------
-- food-photos
-- ---------------------------------------------------------------------
create policy "purefit food-photos: baca folder sendiri"
  on storage.objects for select to authenticated
  using (bucket_id = 'food-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "purefit food-photos: unggah ke folder sendiri"
  on storage.objects for insert to authenticated
  with check (bucket_id = 'food-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "purefit food-photos: ubah file sendiri"
  on storage.objects for update to authenticated
  using (bucket_id = 'food-photos' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'food-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

create policy "purefit food-photos: hapus file sendiri"
  on storage.objects for delete to authenticated
  using (bucket_id = 'food-photos' and (storage.foldername(name))[1] = (select auth.uid())::text);

-- ---------------------------------------------------------------------
-- Foto pada catatan makan (path file di bucket food-photos)
-- ---------------------------------------------------------------------
alter table public.food_logs
  add column photo_path text
    constraint food_logs_photo_path_owner_check check (photo_path is null or photo_path like (user_id::text || '/%'));

comment on column public.food_logs.photo_path is
  'Path file di bucket food-photos, contoh: <user_id>/2026-12-03-siang.jpg';
