-- =====================================================================
-- PureFit: skema inti
-- Tabel: profiles, foods, food_logs, workouts, weight_logs
--
-- Nilai enum disamakan dengan lib/core/utils/calorie_calculator.dart:
--   gender         : male | female
--   activity_level : sedentary | lightly_active | moderately_active
--                    | very_active | extra_active
--   goal_type      : weight_loss | maintain | weight_gain
-- =====================================================================

create extension if not exists pg_trgm with schema extensions;

-- ---------------------------------------------------------------------
-- Helper: isi kolom updated_at otomatis
-- ---------------------------------------------------------------------
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end;
$$;

-- ---------------------------------------------------------------------
-- profiles: satu baris per user (id = auth.users.id)
-- ---------------------------------------------------------------------
create table public.profiles (
  id                    uuid primary key references auth.users (id) on delete cascade,
  full_name             text check (char_length(full_name) <= 100),
  avatar_url            text,
  gender                text check (gender in ('male', 'female')),
  birth_date            date check (birth_date > '1900-01-01' and birth_date < current_date),
  height_cm             numeric(5, 1) check (height_cm between 50 and 272),
  weight_kg             numeric(5, 1) check (weight_kg between 20 and 400),
  target_weight_kg      numeric(5, 1) check (target_weight_kg between 20 and 400),
  activity_level        text check (activity_level in (
                          'sedentary', 'lightly_active', 'moderately_active',
                          'very_active', 'extra_active')),
  goal_type             text check (goal_type in ('weight_loss', 'maintain', 'weight_gain')),
  -- Zona waktu dipakai untuk menentukan "hari ini" milik user.
  timezone              text not null default 'Asia/Jakarta'
                          check (timezone in ('Asia/Jakarta', 'Asia/Makassar', 'Asia/Jayapura')),
  -- Kolom target di bawah DIHITUNG OTOMATIS oleh trigger
  -- (lihat migration auth_and_targets). Nilai yang dikirim client diabaikan.
  daily_calorie_target  integer,
  protein_target_g      integer,
  carbs_target_g        integer,
  fat_target_g          integer,
  onboarding_completed  boolean not null default false,
  created_at            timestamptz not null default now(),
  updated_at            timestamptz not null default now()
);

comment on table public.profiles is 'Data profil & target nutrisi user. Dibuat otomatis saat sign up.';

create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- Helper: tanggal "hari ini" menurut zona waktu user yang login
-- ---------------------------------------------------------------------
create or replace function public.user_today()
returns date
language sql
stable
set search_path = ''
as $$
  select (now() at time zone coalesce(
    (select p.timezone from public.profiles p where p.id = (select auth.uid())),
    'Asia/Jakarta'
  ))::date;
$$;

-- ---------------------------------------------------------------------
-- foods: katalog makanan
--   created_by IS NULL  -> katalog global (dikelola admin / migration)
--   created_by = user   -> makanan custom milik user tsb
-- ---------------------------------------------------------------------
create table public.foods (
  id             bigint generated always as identity primary key,
  name           text not null check (char_length(name) between 1 and 120),
  category       text,
  serving_size   numeric(7, 1) not null check (serving_size > 0),
  serving_unit   text not null default 'g',
  serving_label  text,               -- contoh: '1 piring', '1 butir'
  calories       numeric(7, 1) not null check (calories >= 0),
  protein_g      numeric(6, 1) not null default 0 check (protein_g >= 0),
  carbs_g        numeric(6, 1) not null default 0 check (carbs_g >= 0),
  fat_g          numeric(6, 1) not null default 0 check (fat_g >= 0),
  is_verified    boolean not null default false,
  created_by     uuid references public.profiles (id) on delete cascade,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now()
);

comment on table public.foods is 'Katalog makanan. Nilai gizi per satu porsi (serving_size serving_unit).';

create index foods_name_trgm_idx on public.foods using gin (name extensions.gin_trgm_ops);
create index foods_created_by_idx on public.foods (created_by);

create trigger foods_set_updated_at
  before update on public.foods
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- food_logs: catatan makan harian
--   Nilai gizi disimpan sebagai snapshot (total = gizi per porsi x servings),
--   jadi riwayat tidak berubah walau data foods diedit.
-- ---------------------------------------------------------------------
create table public.food_logs (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  food_id     bigint references public.foods (id) on delete set null,
  food_name   text not null check (char_length(food_name) between 1 and 120),
  meal_type   text not null check (meal_type in ('breakfast', 'lunch', 'dinner', 'snack')),
  servings    numeric(5, 2) not null default 1 check (servings > 0 and servings <= 50),
  calories    numeric(7, 1) not null check (calories >= 0),
  protein_g   numeric(6, 1) not null default 0 check (protein_g >= 0),
  carbs_g     numeric(6, 1) not null default 0 check (carbs_g >= 0),
  fat_g       numeric(6, 1) not null default 0 check (fat_g >= 0),
  log_date    date not null default public.user_today(),
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now()
);

create index food_logs_user_date_idx on public.food_logs (user_id, log_date);
create index food_logs_food_id_idx on public.food_logs (food_id);

create trigger food_logs_set_updated_at
  before update on public.food_logs
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- workouts: aktivitas olahraga (+ rute GPS opsional untuk flutter_map)
--   route: array JSON titik GPS, contoh:
--   [{"lat": -6.2, "lng": 106.8, "t": "2026-12-03T06:00:00Z"}, ...]
-- ---------------------------------------------------------------------
create table public.workouts (
  id                bigint generated always as identity primary key,
  user_id           uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  activity_type     text not null check (activity_type in (
                      'running', 'walking', 'cycling', 'hiking',
                      'swimming', 'gym', 'other')),
  title             text check (char_length(title) <= 120),
  started_at        timestamptz not null,
  ended_at          timestamptz,
  duration_seconds  integer check (duration_seconds >= 0),
  distance_m        numeric(9, 1) check (distance_m >= 0),
  calories_burned   numeric(7, 1) not null default 0 check (calories_burned >= 0),
  route             jsonb check (route is null or jsonb_typeof(route) = 'array'),
  notes             text,
  log_date          date not null default public.user_today(),
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  check (ended_at is null or ended_at >= started_at)
);

create index workouts_user_date_idx on public.workouts (user_id, log_date);

create trigger workouts_set_updated_at
  before update on public.workouts
  for each row execute function public.set_updated_at();

-- ---------------------------------------------------------------------
-- weight_logs: riwayat berat badan (satu catatan per hari)
-- ---------------------------------------------------------------------
create table public.weight_logs (
  id          bigint generated always as identity primary key,
  user_id     uuid not null default auth.uid() references public.profiles (id) on delete cascade,
  weight_kg   numeric(5, 1) not null check (weight_kg between 20 and 400),
  logged_on   date not null default public.user_today(),
  note        text,
  created_at  timestamptz not null default now(),
  unique (user_id, logged_on)
);
