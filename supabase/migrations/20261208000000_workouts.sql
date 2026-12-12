-- Riwayat olahraga per user, supaya tidak hilang saat aplikasi ditutup.
-- Batas angka di sini sama dengan validasi di aplikasi (validateWorkout).
-- Kalori maksimum 30000 di atas nilai otomatis terbesar:
-- MET 8 x 300 kg x 0.0175 x 600 menit = 25.200.

-- ─────────────────────────────────────────────────────────────────
-- workouts
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.workouts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  activity_type text not null check (activity_type ~ '^[a-z_]{1,30}$'),
  duration_min numeric(5, 1) not null check (duration_min > 0 and duration_min <= 600),
  distance_km numeric(6, 2) not null default 0 check (distance_km between 0 and 300),
  calories numeric(7, 1) not null check (calories between 0 and 30000),
  source text not null default 'manual' check (source in ('manual', 'demo', 'gps')),
  logged_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists workouts_user_logged_idx on public.workouts (user_id, logged_at desc);

alter table public.workouts enable row level security;

drop policy if exists "workouts_all_own" on public.workouts;
create policy "workouts_all_own" on public.workouts
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- UPDATE ikut diberikan agar fitur ubah aktivitas nanti tidak butuh migrasi baru;
-- RLS tetap membatasi ke baris milik sendiri.
grant select, insert, update, delete on table public.workouts to authenticated;
grant all on table public.workouts to service_role;
