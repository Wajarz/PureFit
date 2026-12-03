-- =====================================================================
-- PureFit: Row Level Security
-- Aplikasi memakai publishable key yang bisa dilihat siapa pun,
-- jadi semua akses data dikunci di sini: tiap user hanya bisa
-- membaca/mengubah datanya sendiri. Pengunjung tanpa login (anon)
-- tidak punya akses ke tabel mana pun.
-- =====================================================================

alter table public.profiles    enable row level security;
alter table public.foods       enable row level security;
alter table public.food_logs   enable row level security;
alter table public.workouts    enable row level security;
alter table public.weight_logs enable row level security;

revoke all on public.profiles, public.foods, public.food_logs,
              public.workouts, public.weight_logs
  from anon;

-- ---------------------------------------------------------------------
-- profiles
-- (tidak ada policy delete: profil terhapus otomatis saat akun dihapus)
-- ---------------------------------------------------------------------
create policy "profiles: baca milik sendiri"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));

create policy "profiles: buat milik sendiri"
  on public.profiles for insert to authenticated
  with check (id = (select auth.uid()));

create policy "profiles: ubah milik sendiri"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

-- ---------------------------------------------------------------------
-- foods
--   - semua user login bisa melihat katalog global + makanan buatannya
--   - user hanya bisa menambah/mengubah/menghapus makanan custom miliknya
--   - user tidak bisa menandai makanannya sebagai terverifikasi
-- ---------------------------------------------------------------------
create policy "foods: baca katalog global & milik sendiri"
  on public.foods for select to authenticated
  using (created_by is null or created_by = (select auth.uid()));

create policy "foods: tambah makanan custom"
  on public.foods for insert to authenticated
  with check (created_by = (select auth.uid()) and is_verified = false);

create policy "foods: ubah makanan custom sendiri"
  on public.foods for update to authenticated
  using (created_by = (select auth.uid()))
  with check (created_by = (select auth.uid()) and is_verified = false);

create policy "foods: hapus makanan custom sendiri"
  on public.foods for delete to authenticated
  using (created_by = (select auth.uid()));

-- ---------------------------------------------------------------------
-- food_logs, workouts, weight_logs: CRUD penuh atas data milik sendiri
-- ---------------------------------------------------------------------
create policy "food_logs: baca milik sendiri"
  on public.food_logs for select to authenticated
  using (user_id = (select auth.uid()));
create policy "food_logs: tambah milik sendiri"
  on public.food_logs for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "food_logs: ubah milik sendiri"
  on public.food_logs for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "food_logs: hapus milik sendiri"
  on public.food_logs for delete to authenticated
  using (user_id = (select auth.uid()));

create policy "workouts: baca milik sendiri"
  on public.workouts for select to authenticated
  using (user_id = (select auth.uid()));
create policy "workouts: tambah milik sendiri"
  on public.workouts for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "workouts: ubah milik sendiri"
  on public.workouts for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "workouts: hapus milik sendiri"
  on public.workouts for delete to authenticated
  using (user_id = (select auth.uid()));

create policy "weight_logs: baca milik sendiri"
  on public.weight_logs for select to authenticated
  using (user_id = (select auth.uid()));
create policy "weight_logs: tambah milik sendiri"
  on public.weight_logs for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy "weight_logs: ubah milik sendiri"
  on public.weight_logs for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));
create policy "weight_logs: hapus milik sendiri"
  on public.weight_logs for delete to authenticated
  using (user_id = (select auth.uid()));
