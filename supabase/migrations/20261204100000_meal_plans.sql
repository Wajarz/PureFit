-- ─────────────────────────────────────────────────────────────────
-- meal_plans: rencana makan yang disusun mesin hitung (tool buat_meal_plan
-- AI Coach). Rencana terbaru yang masih berlaku dibaca sebagai "meal plan
-- aktif" di konteks Coach. Data kesehatan: hanya pemiliknya yang bisa akses.
-- ─────────────────────────────────────────────────────────────────
create table if not exists public.meal_plans (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  source text not null default 'coach' check (source in ('coach', 'app')),
  days smallint not null check (days between 1 and 7),
  target_calories integer not null check (target_calories between 800 and 6000),
  -- Keluaran tool: { "hari": [{ "hari": 1, "total_kkal": ..., "menu": [...] }] }
  plan jsonb not null check (jsonb_typeof(plan) = 'object' and pg_column_size(plan) <= 65536),
  summary text not null default '' check (char_length(summary) <= 2000),
  created_at timestamptz not null default now()
);

create index if not exists meal_plans_user_created_idx
  on public.meal_plans (user_id, created_at desc);

alter table public.meal_plans enable row level security;

drop policy if exists "meal_plans_select_own" on public.meal_plans;
create policy "meal_plans_select_own" on public.meal_plans
  for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "meal_plans_insert_own" on public.meal_plans;
create policy "meal_plans_insert_own" on public.meal_plans
  for insert to authenticated with check ((select auth.uid()) = user_id);

drop policy if exists "meal_plans_delete_own" on public.meal_plans;
create policy "meal_plans_delete_own" on public.meal_plans
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on table public.meal_plans from anon;
grant select, insert, delete on table public.meal_plans to authenticated;
grant all on table public.meal_plans to service_role;
