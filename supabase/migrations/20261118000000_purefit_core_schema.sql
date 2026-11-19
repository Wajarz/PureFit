-- PureFit core schema
-- Profil, database makanan, catatan makan, berat badan, chat AI, dan log
-- pemakaian AI (untuk rate limit). Semua tabel memakai Row Level Security:
-- pengguna hanya bisa membaca/menulis datanya sendiri.

create extension if not exists pg_trgm with schema extensions;

-- ─────────────────────────────────────────────────────────────────
-- Helper: updated_at otomatis
-- ─────────────────────────────────────────────────────────────────
create or replace function public.set_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at = now();
  return new;
end;
$$;

-- ─────────────────────────────────────────────────────────────────
-- profiles
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  full_name text check (char_length(full_name) <= 80),
  gender text check (gender in ('male', 'female')),
  age int check (age between 13 and 100),
  height_cm numeric(5, 1) check (height_cm between 100 and 250),
  weight_kg numeric(5, 1) check (weight_kg between 30 and 300),
  target_weight_kg numeric(5, 1) check (target_weight_kg between 30 and 300),
  target_weeks int check (target_weeks between 2 and 104),
  activity_level text check (
    activity_level in (
      'sedentary', 'lightly_active', 'moderately_active', 'very_active', 'extra_active'
    )
  ),
  goal_type text check (goal_type in ('weight_loss', 'maintain', 'weight_gain')),
  diet_preferences text[] not null default '{}',
  allergies text[] not null default '{}',
  health_conditions text[] not null default '{}',
  health_data_consent_at timestamptz,
  onboarding_completed boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

drop trigger if exists profiles_set_updated_at on public.profiles;
create trigger profiles_set_updated_at
  before update on public.profiles
  for each row execute function public.set_updated_at();

alter table public.profiles enable row level security;

drop policy if exists "profiles_select_own" on public.profiles;
create policy "profiles_select_own" on public.profiles
  for select to authenticated using ((select auth.uid()) = id);

drop policy if exists "profiles_insert_own" on public.profiles;
create policy "profiles_insert_own" on public.profiles
  for insert to authenticated with check ((select auth.uid()) = id);

drop policy if exists "profiles_update_own" on public.profiles;
create policy "profiles_update_own" on public.profiles
  for update to authenticated
  using ((select auth.uid()) = id)
  with check ((select auth.uid()) = id);

-- Buat baris profil otomatis saat user mendaftar (email maupun Google).
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name)
  values (
    new.id,
    left(coalesce(new.raw_user_meta_data ->> 'full_name', new.raw_user_meta_data ->> 'name'), 80)
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ─────────────────────────────────────────────────────────────────
-- food_items: database makanan (bawaan + custom milik user)
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.food_items (
  id uuid primary key default gen_random_uuid(),
  slug text unique,
  name text not null check (char_length(name) between 1 and 120),
  category text not null default 'Lainnya',
  aliases text[] not null default '{}',
  serving_label text not null default '1 porsi',
  serving_size numeric(7, 1) not null default 100 check (serving_size > 0 and serving_size <= 5000),
  serving_unit text not null default 'g' check (serving_unit in ('g', 'ml')),
  calories_per_100 numeric(6, 1) not null check (calories_per_100 between 0 and 1000),
  protein_per_100 numeric(5, 1) not null default 0 check (protein_per_100 between 0 and 100),
  carbs_per_100 numeric(5, 1) not null default 0 check (carbs_per_100 between 0 and 100),
  fat_per_100 numeric(5, 1) not null default 0 check (fat_per_100 between 0 and 100),
  source text not null default 'purefit' check (source in ('purefit', 'custom', 'openfoodfacts')),
  barcode text,
  brand text,
  -- null = data bawaan (terlihat semua user); terisi = makanan custom milik user.
  created_by uuid references auth.users (id) on delete cascade,
  created_at timestamptz not null default now()
);

create index if not exists food_items_name_trgm_idx
  on public.food_items using gin (name extensions.gin_trgm_ops);
create index if not exists food_items_created_by_idx on public.food_items (created_by);
create index if not exists food_items_barcode_idx on public.food_items (barcode) where barcode is not null;

alter table public.food_items enable row level security;

drop policy if exists "food_items_select_public_or_own" on public.food_items;
create policy "food_items_select_public_or_own" on public.food_items
  for select to authenticated
  using (created_by is null or created_by = (select auth.uid()));

drop policy if exists "food_items_insert_own" on public.food_items;
create policy "food_items_insert_own" on public.food_items
  for insert to authenticated
  with check (created_by = (select auth.uid()) and source = 'custom');

drop policy if exists "food_items_update_own" on public.food_items;
create policy "food_items_update_own" on public.food_items
  for update to authenticated
  using (created_by = (select auth.uid()))
  with check (created_by = (select auth.uid()) and source = 'custom');

drop policy if exists "food_items_delete_own" on public.food_items;
create policy "food_items_delete_own" on public.food_items
  for delete to authenticated using (created_by = (select auth.uid()));

-- ─────────────────────────────────────────────────────────────────
-- food_logs: catatan makan harian
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.food_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  food_item_id uuid references public.food_items (id) on delete set null,
  name text not null check (char_length(name) between 1 and 120),
  meal_type text not null check (meal_type in ('sarapan', 'makan_siang', 'makan_malam', 'camilan')),
  amount numeric(7, 1) check (amount > 0 and amount <= 5000),
  unit text check (unit in ('g', 'ml')),
  calories int not null check (calories between 0 and 10000),
  protein_g numeric(6, 1) not null default 0 check (protein_g >= 0),
  carbs_g numeric(6, 1) not null default 0 check (carbs_g >= 0),
  fat_g numeric(6, 1) not null default 0 check (fat_g >= 0),
  source text not null default 'manual'
    check (source in ('manual', 'database', 'ai_photo', 'meal_plan', 'quick_add')),
  logged_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists food_logs_user_logged_idx on public.food_logs (user_id, logged_at desc);

alter table public.food_logs enable row level security;

drop policy if exists "food_logs_all_own" on public.food_logs;
create policy "food_logs_all_own" on public.food_logs
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- ─────────────────────────────────────────────────────────────────
-- weight_logs
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.weight_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  weight_kg numeric(5, 1) not null check (weight_kg between 30 and 300),
  logged_at timestamptz not null default now(),
  created_at timestamptz not null default now()
);

create index if not exists weight_logs_user_logged_idx on public.weight_logs (user_id, logged_at desc);

alter table public.weight_logs enable row level security;

drop policy if exists "weight_logs_all_own" on public.weight_logs;
create policy "weight_logs_all_own" on public.weight_logs
  for all to authenticated
  using ((select auth.uid()) = user_id)
  with check ((select auth.uid()) = user_id);

-- ─────────────────────────────────────────────────────────────────
-- chat_messages: riwayat AI Coach
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.chat_messages (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  role text not null check (role in ('user', 'assistant')),
  content text not null check (char_length(content) between 1 and 12000),
  created_at timestamptz not null default now()
);

create index if not exists chat_messages_user_created_idx
  on public.chat_messages (user_id, created_at desc);

alter table public.chat_messages enable row level security;

drop policy if exists "chat_messages_select_own" on public.chat_messages;
create policy "chat_messages_select_own" on public.chat_messages
  for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "chat_messages_insert_own" on public.chat_messages;
create policy "chat_messages_insert_own" on public.chat_messages
  for insert to authenticated with check ((select auth.uid()) = user_id);

drop policy if exists "chat_messages_delete_own" on public.chat_messages;
create policy "chat_messages_delete_own" on public.chat_messages
  for delete to authenticated using ((select auth.uid()) = user_id);

-- ─────────────────────────────────────────────────────────────────
-- ai_usage_logs: dipakai Edge Function untuk rate limit per user.
-- Tidak ada policy delete/update, jadi user tidak bisa menghapus jejak
-- pemakaian untuk melewati batas.
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.ai_usage_logs (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  kind text not null check (kind in ('chat', 'vision')),
  created_at timestamptz not null default now()
);

create index if not exists ai_usage_logs_user_kind_created_idx
  on public.ai_usage_logs (user_id, kind, created_at desc);

alter table public.ai_usage_logs enable row level security;

drop policy if exists "ai_usage_logs_select_own" on public.ai_usage_logs;
create policy "ai_usage_logs_select_own" on public.ai_usage_logs
  for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "ai_usage_logs_insert_own" on public.ai_usage_logs;
create policy "ai_usage_logs_insert_own" on public.ai_usage_logs
  for insert to authenticated with check ((select auth.uid()) = user_id);
