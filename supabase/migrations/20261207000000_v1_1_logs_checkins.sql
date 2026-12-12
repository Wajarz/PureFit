-- PureFit 1.1: data yang sebelumnya hanya di memori HP disimpan ke server.
--
-- 1. workout_logs: catatan olahraga (layar Olahraga sekarang buku catatan).
-- 2. water_logs: air minum per hari (untuk XP dan badge Pejuang Air).
-- 3. check_ins, xp_events, user_badges: check-in harian, XP, dan badge.
--    Streak dihitung dari check_ins, tidak disimpan sebagai angka.
-- 4. food_logs.servings: catatan yang sama digabung jadi satu baris xN.
--    Kolom calories/protein_g/carbs_g/fat_g tetap TOTAL (per porsi x servings),
--    jadi laporan dan konteks AI Coach yang sudah ada tetap benar.
-- 5. Batas laju insert di server (aplikasi yang dimodifikasi tidak bisa
--    membanjiri database). Batas berat 30-300 kg sudah ada sejak skema awal.
--
-- Semua tabel: RLS user_id = auth.uid(), grant eksplisit, tanpa akses anon.

-- ─────────────────────────────────────────────────────────────────
-- Batas laju insert (dipakai beberapa tabel)
-- ─────────────────────────────────────────────────────────────────
-- TG_ARGV[0] = maksimal baris baru per user dalam 1 menit.
-- TG_ARGV[1] = maksimal baris baru per user dalam 24 jam.
create or replace function public.enforce_insert_rate()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  per_minute int := TG_ARGV[0]::int;
  per_day int := TG_ARGV[1]::int;
  recent int;
begin
  execute format(
    'select count(*) from %I.%I where user_id = $1 and created_at > now() - interval ''1 minute''',
    TG_TABLE_SCHEMA, TG_TABLE_NAME
  ) into recent using new.user_id;
  if recent >= per_minute then
    raise exception 'Terlalu banyak percobaan, tunggu sebentar.' using errcode = 'P0429';
  end if;
  execute format(
    'select count(*) from %I.%I where user_id = $1 and created_at > now() - interval ''1 day''',
    TG_TABLE_SCHEMA, TG_TABLE_NAME
  ) into recent using new.user_id;
  if recent >= per_day then
    raise exception 'Batas catatan harian tercapai.' using errcode = 'P0429';
  end if;
  return new;
end;
$$;

revoke all on function public.enforce_insert_rate() from public, anon, authenticated;

create index if not exists weight_logs_user_created_idx on public.weight_logs (user_id, created_at desc);
drop trigger if exists weight_logs_rate on public.weight_logs;
create trigger weight_logs_rate before insert on public.weight_logs
  for each row execute function public.enforce_insert_rate('10', '30');

create index if not exists food_logs_user_created_idx on public.food_logs (user_id, created_at desc);
drop trigger if exists food_logs_rate on public.food_logs;
create trigger food_logs_rate before insert on public.food_logs
  for each row execute function public.enforce_insert_rate('60', '300');

-- ─────────────────────────────────────────────────────────────────
-- food_logs.servings
-- ─────────────────────────────────────────────────────────────────
alter table public.food_logs
  add column if not exists servings smallint not null default 1;
alter table public.food_logs drop constraint if exists food_logs_servings_check;
alter table public.food_logs add constraint food_logs_servings_check
  check (servings between 1 and 20);

-- ─────────────────────────────────────────────────────────────────
-- workout_logs
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.workout_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  activity_id text not null check (activity_id ~ '^[a-z0-9_]{2,40}$'),
  activity_name text not null check (char_length(activity_name) between 1 and 80),
  minutes smallint not null check (minutes between 1 and 300),
  distance_km numeric(6, 2) check (distance_km > 0 and distance_km <= 300),
  calories int not null check (calories between 0 and 5000),
  logged_at timestamptz not null default now(),
  note text check (char_length(note) <= 200),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create index if not exists workout_logs_user_logged_idx on public.workout_logs (user_id, logged_at desc);
create index if not exists workout_logs_user_created_idx on public.workout_logs (user_id, created_at desc);

alter table public.workout_logs enable row level security;

drop policy if exists "workout_logs_all_own" on public.workout_logs;
create policy "workout_logs_all_own" on public.workout_logs
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

drop trigger if exists workout_logs_rate on public.workout_logs;
create trigger workout_logs_rate before insert on public.workout_logs
  for each row execute function public.enforce_insert_rate('10', '40');

-- ─────────────────────────────────────────────────────────────────
-- water_logs: satu baris per user per hari (tanggal lokal HP)
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.water_logs (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  ml int not null check (ml between 0 and 10000),
  updated_at timestamptz not null default now(),
  primary key (user_id, day)
);

alter table public.water_logs enable row level security;

drop policy if exists "water_logs_all_own" on public.water_logs;
create policy "water_logs_all_own" on public.water_logs
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- ─────────────────────────────────────────────────────────────────
-- check_ins: satu per user per hari (tanggal lokal HP, jadi check-in
-- jam 23.30 WIB tetap masuk hari itu)
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.check_ins (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  mood smallint not null check (mood between 1 and 5),
  sleep text check (sleep in ('kurang', 'cukup', 'nyenyak')),
  created_at timestamptz not null default now(),
  unique (user_id, day)
);

create index if not exists check_ins_user_day_idx on public.check_ins (user_id, day desc);

alter table public.check_ins enable row level security;

drop policy if exists "check_ins_select_own" on public.check_ins;
create policy "check_ins_select_own" on public.check_ins
  for select to authenticated using ((select auth.uid()) = user_id);

-- Tidak bisa check-in untuk hari yang jauh (zona waktu terjauh: ±1 hari).
drop policy if exists "check_ins_insert_own" on public.check_ins;
create policy "check_ins_insert_own" on public.check_ins
  for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and day between (now() at time zone 'utc')::date - 1 and (now() at time zone 'utc')::date + 1
  );

drop policy if exists "check_ins_delete_own" on public.check_ins;
create policy "check_ins_delete_own" on public.check_ins
  for delete to authenticated using ((select auth.uid()) = user_id);

-- ─────────────────────────────────────────────────────────────────
-- xp_events: XP hanya sekali per aksi per hari (unique), jadi tidak bisa
-- didapat dengan spam.
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.xp_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  day date not null,
  action text not null check (action in ('check_in', 'all_meals', 'water_goal', 'workout', 'weigh_in', 'mission')),
  xp smallint not null check (xp between 1 and 50),
  created_at timestamptz not null default now(),
  unique (user_id, day, action)
);

create index if not exists xp_events_user_day_idx on public.xp_events (user_id, day desc);

alter table public.xp_events enable row level security;

drop policy if exists "xp_events_select_own" on public.xp_events;
create policy "xp_events_select_own" on public.xp_events
  for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "xp_events_insert_own" on public.xp_events;
create policy "xp_events_insert_own" on public.xp_events
  for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and day between (now() at time zone 'utc')::date - 1 and (now() at time zone 'utc')::date + 1
  );

-- ─────────────────────────────────────────────────────────────────
-- user_badges
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.user_badges (
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  badge_id text not null check (badge_id ~ '^[a-z0-9_]{2,40}$'),
  earned_at timestamptz not null default now(),
  primary key (user_id, badge_id)
);

alter table public.user_badges enable row level security;

drop policy if exists "user_badges_select_own" on public.user_badges;
create policy "user_badges_select_own" on public.user_badges
  for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "user_badges_insert_own" on public.user_badges;
create policy "user_badges_insert_own" on public.user_badges
  for insert to authenticated with check ((select auth.uid()) = user_id);

-- ─────────────────────────────────────────────────────────────────
-- Grant eksplisit (lihat 20261124000000_explicit_api_grants.sql)
-- ─────────────────────────────────────────────────────────────────
revoke all on table public.workout_logs, public.water_logs, public.check_ins,
  public.xp_events, public.user_badges from anon;

grant select, insert, update, delete on table public.workout_logs to authenticated;
grant select, insert, update, delete on table public.water_logs to authenticated;
grant select, insert, delete on table public.check_ins to authenticated;
grant select, insert on table public.xp_events to authenticated;
grant select, insert on table public.user_badges to authenticated;

grant all on table public.workout_logs, public.water_logs, public.check_ins,
  public.xp_events, public.user_badges to service_role;
