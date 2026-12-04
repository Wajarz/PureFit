-- ─────────────────────────────────────────────────────────────────
-- Tahap 5 panduan hemat biaya: kontrol biaya AI Coach.
--
--   ai_usage         token setiap request LLM (ditulis server, bukan aplikasi)
--   ai_model_prices  harga resmi per model untuk menghitung biaya
--   user_plans       paket gratis/premium (hanya bisa diubah server/admin)
--   coach_memory     ringkasan percakapan lama (memori Coach)
--   ai_answer_cache  jawaban pertanyaan umum yang dipakai ulang semua pengguna
--   meal_plans.explanation  penjelasan AI untuk meal plan (disimpan, tidak
--                           dibuat ulang)
--
-- Laporan biaya (jalankan di SQL Editor Supabase, hanya service_role):
--   select * from public.ai_cost_report();                 -- bulan ini
--   select * from public.ai_cost_report('2026-12-01', 16500);
--   select * from public.ai_cost_per_user('2026-12-01') limit 20;
--   select * from public.ai_cost_daily limit 14;
-- ─────────────────────────────────────────────────────────────────

-- ai_usage: satu baris per request ke LLM (atau cache hit, tanpa token).
-- Pengguna hanya bisa membaca miliknya; tidak ada policy insert/update/
-- delete, jadi hanya server (service_role) yang menulis.
create table if not exists public.ai_usage (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  created_at timestamptz not null default now(),
  -- chat: jawaban Coach; cache_fill: jawaban umum baru untuk cache;
  -- cache_hit: jawaban dari cache (0 token); summary: ringkasan riwayat.
  kind text not null check (kind in ('chat', 'cache_fill', 'cache_hit', 'summary')),
  provider text not null check (char_length(provider) <= 40),
  model text not null check (char_length(model) <= 80),
  input_tokens integer not null default 0 check (input_tokens >= 0),
  output_tokens integer not null default 0 check (output_tokens >= 0),
  cache_read_tokens integer not null default 0 check (cache_read_tokens >= 0),
  cache_write_tokens integer not null default 0 check (cache_write_tokens >= 0),
  -- Jumlah putaran LLM (1 + putaran tool).
  llm_calls smallint not null default 0 check (llm_calls between 0 and 10),
  tools text[] not null default '{}',
  risky boolean not null default false,
  stop_reason text check (char_length(stop_reason) <= 40)
);

create index if not exists ai_usage_created_idx on public.ai_usage (created_at desc);
create index if not exists ai_usage_user_created_idx on public.ai_usage (user_id, created_at desc);

alter table public.ai_usage enable row level security;

drop policy if exists "ai_usage_select_own" on public.ai_usage;
create policy "ai_usage_select_own" on public.ai_usage
  for select to authenticated using ((select auth.uid()) = user_id);

revoke all on table public.ai_usage from anon;
grant select on table public.ai_usage to authenticated;
grant all on table public.ai_usage to service_role;

-- user_plans: paket pengguna. Tidak ada baris = gratis. Hanya bisa diubah
-- server/admin (mis. setelah pembayaran terverifikasi), bukan dari aplikasi:
--   insert into public.user_plans (user_id, plan, premium_until)
--   values ('<uuid>', 'premium', now() + interval '30 days')
--   on conflict (user_id) do update set plan = excluded.plan,
--     premium_until = excluded.premium_until, updated_at = now();
create table if not exists public.user_plans (
  user_id uuid primary key references auth.users (id) on delete cascade,
  plan text not null default 'free' check (plan in ('free', 'premium')),
  premium_until timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.user_plans enable row level security;

drop policy if exists "user_plans_select_own" on public.user_plans;
create policy "user_plans_select_own" on public.user_plans
  for select to authenticated using ((select auth.uid()) = user_id);

revoke all on table public.user_plans from anon;
grant select on table public.user_plans to authenticated;
grant all on table public.user_plans to service_role;

-- ai_model_prices: USD per 1 juta token. Harga bisa berubah: tambahkan baris
-- baru dengan valid_from baru (baris lama tetap dipakai untuk data lama).
-- cache_* null = dihitung dengan harga input biasa (perkiraan aman/lebih mahal).
create table if not exists public.ai_model_prices (
  provider text not null,
  model text not null,
  valid_from date not null,
  input_usd_per_mtok numeric(10, 4) not null check (input_usd_per_mtok >= 0),
  output_usd_per_mtok numeric(10, 4) not null check (output_usd_per_mtok >= 0),
  cache_read_usd_per_mtok numeric(10, 4) check (cache_read_usd_per_mtok >= 0),
  cache_write_usd_per_mtok numeric(10, 4) check (cache_write_usd_per_mtok >= 0),
  note text not null default '',
  primary key (provider, model, valid_from)
);

alter table public.ai_model_prices enable row level security;
revoke all on table public.ai_model_prices from anon, authenticated;
grant all on table public.ai_model_prices to service_role;

-- Patokan Desember 2026. Cek ulang di halaman harga resmi sebelum dipakai
-- untuk menentukan harga premium.
insert into public.ai_model_prices
  (provider, model, valid_from, input_usd_per_mtok, output_usd_per_mtok,
   cache_read_usd_per_mtok, cache_write_usd_per_mtok, note)
values
  ('anthropic', 'claude-haiku-5-5', '2026-12-01', 0.10, 0.50, 0.01, 0.125,
   'Prompt <= 100K token. Cache read 0,1x input, cache write 5 menit 1,25x input. Cek anthropic.com/pricing.'),
  ('gemini', 'gemini-3.5-flash-lite', '2026-12-01', 0.30, 2.50, null, null,
   'Patokan panduan Desember 2026; token cache dihitung harga input. Cek ai.google.dev/pricing.')
on conflict do nothing;

-- Biaya per baris pemakaian, memakai harga yang berlaku pada tanggal itu.
create or replace view public.ai_usage_costed
with (security_invoker = true) as
select
  u.*,
  coalesce((
    u.input_tokens * p.input_usd_per_mtok
    + u.output_tokens * p.output_usd_per_mtok
    + u.cache_read_tokens * coalesce(p.cache_read_usd_per_mtok, p.input_usd_per_mtok)
    + u.cache_write_tokens * coalesce(p.cache_write_usd_per_mtok, p.input_usd_per_mtok)
  ) / 1000000.0, 0) as cost_usd,
  (p.model is not null or u.kind = 'cache_hit') as priced
from public.ai_usage u
left join lateral (
  select *
  from public.ai_model_prices mp
  where mp.provider = u.provider
    and mp.model = u.model
    and mp.valid_from <= (u.created_at at time zone 'utc')::date
  order by mp.valid_from desc
  limit 1
) p on true;

revoke all on table public.ai_usage_costed from anon, authenticated;
grant select on table public.ai_usage_costed to service_role;

-- Biaya harian (UTC) untuk memantau lonjakan.
create or replace view public.ai_cost_daily
with (security_invoker = true) as
select
  (created_at at time zone 'utc')::date as tanggal,
  count(*) filter (where kind in ('chat', 'cache_fill')) as pesan_llm,
  count(*) filter (where kind = 'cache_hit') as cache_hit,
  count(distinct user_id) as pengguna,
  round(sum(cost_usd), 4) as biaya_usd
from public.ai_usage_costed
group by 1
order by 1 desc;

revoke all on table public.ai_cost_daily from anon, authenticated;
grant select on table public.ai_cost_daily to service_role;

-- Total biaya hari ini (UTC); dipakai Edge Function untuk batas harian.
create or replace function public.ai_cost_today_usd()
returns numeric
language sql
stable
security invoker
set search_path = ''
as $$
  select coalesce(sum(cost_usd), 0)
  from public.ai_usage_costed
  where created_at >= date_trunc('day', now() at time zone 'utc') at time zone 'utc';
$$;

revoke execute on function public.ai_cost_today_usd() from public, anon, authenticated;
grant execute on function public.ai_cost_today_usd() to service_role;

-- Ringkasan biaya satu bulan (UTC): menjawab "berapa biaya AI per pengguna
-- aktif per bulan?". Pengguna aktif = pernah mencatat makan/berat atau chat
-- di bulan itu; pengguna AI = memakai LLM (bukan hanya cache) di bulan itu.
create or replace function public.ai_cost_report(
  p_month date default (date_trunc('month', now() at time zone 'utc'))::date,
  p_usd_idr numeric default 16500
)
returns table (
  bulan date,
  pengguna_aktif bigint,
  pengguna_ai bigint,
  pengguna_premium bigint,
  pesan_llm bigint,
  cache_hit bigint,
  ringkasan bigint,
  biaya_usd numeric,
  biaya_idr numeric,
  biaya_per_pengguna_ai_idr numeric,
  biaya_per_pengguna_aktif_idr numeric,
  biaya_per_pesan_idr numeric,
  model_tanpa_harga text[]
)
language sql
stable
security invoker
set search_path = ''
as $$
  with bounds as (
    select
      (date_trunc('month', p_month::timestamp) at time zone 'utc') as start_at,
      ((date_trunc('month', p_month::timestamp) + interval '1 month') at time zone 'utc') as end_at
  ),
  month_usage as (
    select c.*
    from public.ai_usage_costed c, bounds b
    where c.created_at >= b.start_at and c.created_at < b.end_at
  ),
  active as (
    select f.user_id from public.food_logs f, bounds b where f.logged_at >= b.start_at and f.logged_at < b.end_at
    union
    select w.user_id from public.weight_logs w, bounds b where w.logged_at >= b.start_at and w.logged_at < b.end_at
    union
    select m.user_id from public.chat_messages m, bounds b where m.created_at >= b.start_at and m.created_at < b.end_at
    union
    select u.user_id from month_usage u
  ),
  ai_users as (
    select distinct user_id from month_usage where kind in ('chat', 'cache_fill')
  ),
  totals as (
    select
      count(*) filter (where kind in ('chat', 'cache_fill')) as pesan_llm,
      count(*) filter (where kind = 'cache_hit') as cache_hit,
      count(*) filter (where kind = 'summary') as ringkasan,
      coalesce(sum(cost_usd), 0) as biaya_usd,
      array_remove(array_agg(distinct case when not priced then provider || '/' || model end), null) as tanpa_harga
    from month_usage
  )
  select
    p_month,
    (select count(*) from active),
    (select count(*) from ai_users),
    (select count(*) from ai_users a
       join public.user_plans up on up.user_id = a.user_id
       where up.plan = 'premium' and (up.premium_until is null or up.premium_until > now())),
    t.pesan_llm,
    t.cache_hit,
    t.ringkasan,
    round(t.biaya_usd, 4),
    round(t.biaya_usd * p_usd_idr, 0),
    round(t.biaya_usd * p_usd_idr / nullif((select count(*) from ai_users), 0), 0),
    round(t.biaya_usd * p_usd_idr / nullif((select count(*) from active), 0), 0),
    round(t.biaya_usd * p_usd_idr / nullif(t.pesan_llm, 0), 1),
    t.tanpa_harga
  from totals t;
$$;

revoke execute on function public.ai_cost_report(date, numeric) from public, anon, authenticated;
grant execute on function public.ai_cost_report(date, numeric) to service_role;

-- Biaya per pengguna satu bulan (untuk melihat sebaran dan pengguna berat).
create or replace function public.ai_cost_per_user(
  p_month date default (date_trunc('month', now() at time zone 'utc'))::date,
  p_usd_idr numeric default 16500
)
returns table (user_id uuid, paket text, pesan_llm bigint, biaya_usd numeric, biaya_idr numeric)
language sql
stable
security invoker
set search_path = ''
as $$
  select
    c.user_id,
    coalesce(
      (select up.plan from public.user_plans up
        where up.user_id = c.user_id and (up.premium_until is null or up.premium_until > now())),
      'free'
    ),
    count(*) filter (where c.kind in ('chat', 'cache_fill')),
    round(sum(c.cost_usd), 4),
    round(sum(c.cost_usd) * p_usd_idr, 0)
  from public.ai_usage_costed c
  where c.created_at >= (date_trunc('month', p_month::timestamp) at time zone 'utc')
    and c.created_at < ((date_trunc('month', p_month::timestamp) + interval '1 month') at time zone 'utc')
  group by c.user_id
  order by sum(c.cost_usd) desc;
$$;

revoke execute on function public.ai_cost_per_user(date, numeric) from public, anon, authenticated;
grant execute on function public.ai_cost_per_user(date, numeric) to service_role;

-- coach_memory: ringkasan percakapan lama (preferensi, keluhan, kebiasaan).
-- Ditulis server; pengguna bisa membaca dan menghapusnya (ikut terhapus saat
-- "Hapus riwayat chat").
create table if not exists public.coach_memory (
  user_id uuid primary key references auth.users (id) on delete cascade,
  summary text not null default '' check (char_length(summary) <= 2000),
  -- created_at pesan terbaru yang sudah masuk ringkasan.
  summarized_until timestamptz,
  updated_at timestamptz not null default now()
);

alter table public.coach_memory enable row level security;

drop policy if exists "coach_memory_select_own" on public.coach_memory;
create policy "coach_memory_select_own" on public.coach_memory
  for select to authenticated using ((select auth.uid()) = user_id);

drop policy if exists "coach_memory_delete_own" on public.coach_memory;
create policy "coach_memory_delete_own" on public.coach_memory
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on table public.coach_memory from anon;
grant select, delete on table public.coach_memory to authenticated;
grant all on table public.coach_memory to service_role;

-- ai_answer_cache: jawaban pertanyaan umum (tanpa data pribadi) yang dibuat
-- tanpa konteks pengguna, lalu dipakai ulang untuk semua pengguna. Tidak ada
-- akses dari aplikasi sama sekali (mencegah cache diracuni).
create table if not exists public.ai_answer_cache (
  question_key text not null check (char_length(question_key) <= 200),
  prompt_version text not null,
  provider text not null,
  model text not null,
  question text not null check (char_length(question) <= 300),
  answer text not null check (char_length(answer) between 1 and 6000),
  hits integer not null default 0,
  created_at timestamptz not null default now(),
  last_hit_at timestamptz,
  primary key (question_key, prompt_version, provider, model)
);

alter table public.ai_answer_cache enable row level security;
revoke all on table public.ai_answer_cache from anon, authenticated;
grant all on table public.ai_answer_cache to service_role;

-- Penjelasan AI untuk meal plan, disimpan supaya tidak dibuat ulang.
alter table public.meal_plans
  add column if not exists explanation text not null default ''
  check (char_length(explanation) <= 6000);
