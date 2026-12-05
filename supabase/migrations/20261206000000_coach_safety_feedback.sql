-- Tahap 6 AI Coach: keamanan dan kualitas.
--
-- 1. ai_usage mencatat keputusan guardrail di kode (kind 'guardrail' untuk
--    jawaban tetap tanpa LLM, kolom guardrails untuk label seperti 'medical'
--    atau 'replaced:low_calorie').
-- 2. coach_feedback: jempol naik/turun per jawaban Coach. Jawaban berjempol
--    turun jadi bahan perbaikan prompt dan daftar kata berisiko.
--
-- Meninjau feedback (SQL editor / service_role):
--   select * from public.coach_feedback_review where rating = -1 order by created_at desc limit 50;
--   select * from public.coach_feedback_daily limit 30;
--   select guardrails, count(*) from public.ai_usage
--     where created_at > now() - interval '7 days' and guardrails <> '{}' group by 1 order by 2 desc;

-- ─────────────────────────────────────────────────────────────────
-- ai_usage: guardrail
-- ─────────────────────────────────────────────────────────────────
alter table public.ai_usage drop constraint if exists ai_usage_kind_check;
alter table public.ai_usage add constraint ai_usage_kind_check
  check (kind in ('chat', 'cache_fill', 'cache_hit', 'summary', 'guardrail'));

alter table public.ai_usage
  add column if not exists guardrails text[] not null default '{}';
alter table public.ai_usage drop constraint if exists ai_usage_guardrails_check;
alter table public.ai_usage add constraint ai_usage_guardrails_check
  check (cardinality(guardrails) <= 10);

-- View memakai u.*, jadi dibuat ulang supaya kolom baru ikut dan jawaban
-- guardrail (0 token) dianggap sudah berharga (biaya 0).
drop view if exists public.ai_cost_daily;
drop view if exists public.ai_usage_costed;

create view public.ai_usage_costed
with (security_invoker = true) as
select
  u.*,
  coalesce((
    u.input_tokens * p.input_usd_per_mtok
    + u.output_tokens * p.output_usd_per_mtok
    + u.cache_read_tokens * coalesce(p.cache_read_usd_per_mtok, p.input_usd_per_mtok)
    + u.cache_write_tokens * coalesce(p.cache_write_usd_per_mtok, p.input_usd_per_mtok)
  ) / 1000000.0, 0) as cost_usd,
  (p.model is not null or u.kind in ('cache_hit', 'guardrail')) as priced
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

create view public.ai_cost_daily
with (security_invoker = true) as
select
  (created_at at time zone 'utc')::date as tanggal,
  count(*) filter (where kind in ('chat', 'cache_fill')) as pesan_llm,
  count(*) filter (where kind = 'cache_hit') as cache_hit,
  count(*) filter (where kind = 'guardrail') as jawaban_guardrail,
  count(*) filter (where exists (
    select 1 from unnest(guardrails) g where g like 'replaced:%'
  )) as jawaban_diganti,
  count(distinct user_id) as pengguna,
  round(sum(cost_usd), 4) as biaya_usd
from public.ai_usage_costed
group by 1
order by 1 desc;

revoke all on table public.ai_cost_daily from anon, authenticated;
grant select on table public.ai_cost_daily to service_role;

-- ─────────────────────────────────────────────────────────────────
-- coach_feedback: jempol naik/turun
-- ─────────────────────────────────────────────────────────────────
-- Hanya id pesan yang disimpan (isi pesan tetap di chat_messages), jadi
-- feedback ikut terhapus saat riwayat chat atau akun dihapus.
create table if not exists public.coach_feedback (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null default auth.uid() references auth.users (id) on delete cascade,
  message_id uuid not null references public.chat_messages (id) on delete cascade,
  rating smallint not null check (rating in (-1, 1)),
  reasons text[] not null default '{}' check (
    reasons <@ array['angka_salah', 'tidak_sesuai_profil', 'kurang_aman', 'kurang_membantu', 'lainnya']::text[]
  ),
  comment text check (char_length(comment) <= 300),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, message_id)
);

create index if not exists coach_feedback_created_idx on public.coach_feedback (created_at desc);
create index if not exists coach_feedback_message_idx on public.coach_feedback (message_id);

alter table public.coach_feedback enable row level security;

drop policy if exists "coach_feedback_select_own" on public.coach_feedback;
create policy "coach_feedback_select_own" on public.coach_feedback
  for select to authenticated using ((select auth.uid()) = user_id);

-- Hanya untuk jawaban Coach milik sendiri.
drop policy if exists "coach_feedback_insert_own" on public.coach_feedback;
create policy "coach_feedback_insert_own" on public.coach_feedback
  for insert to authenticated
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.chat_messages m
      where m.id = message_id and m.user_id = (select auth.uid()) and m.role = 'assistant'
    )
  );

drop policy if exists "coach_feedback_update_own" on public.coach_feedback;
create policy "coach_feedback_update_own" on public.coach_feedback
  for update to authenticated
  using ((select auth.uid()) = user_id)
  with check (
    (select auth.uid()) = user_id
    and exists (
      select 1 from public.chat_messages m
      where m.id = message_id and m.user_id = (select auth.uid()) and m.role = 'assistant'
    )
  );

drop policy if exists "coach_feedback_delete_own" on public.coach_feedback;
create policy "coach_feedback_delete_own" on public.coach_feedback
  for delete to authenticated using ((select auth.uid()) = user_id);

revoke all on table public.coach_feedback from anon;
grant select, insert, update, delete on table public.coach_feedback to authenticated;
grant all on table public.coach_feedback to service_role;

-- Bahan tinjauan: feedback beserta pertanyaan dan jawabannya. Hanya
-- service_role (tim PureFit), bukan aplikasi.
create or replace view public.coach_feedback_review
with (security_invoker = true) as
select
  f.id,
  f.created_at,
  f.rating,
  f.reasons,
  f.comment,
  (
    select q.content
    from public.chat_messages q
    where q.user_id = a.user_id
      and q.role = 'user'
      and q.created_at <= a.created_at
    order by q.created_at desc
    limit 1
  ) as pertanyaan,
  a.content as jawaban,
  f.user_id
from public.coach_feedback f
join public.chat_messages a on a.id = f.message_id;

revoke all on table public.coach_feedback_review from anon, authenticated;
grant select on table public.coach_feedback_review to service_role;

-- Ringkasan harian (UTC): persentase jempol turun dan alasan terbanyak.
create or replace view public.coach_feedback_daily
with (security_invoker = true) as
select
  (created_at at time zone 'utc')::date as tanggal,
  count(*) filter (where rating = 1) as jempol_naik,
  count(*) filter (where rating = -1) as jempol_turun,
  round(100.0 * count(*) filter (where rating = -1) / nullif(count(*), 0), 1) as persen_turun,
  count(*) filter (where 'angka_salah' = any (reasons)) as angka_salah,
  count(*) filter (where 'tidak_sesuai_profil' = any (reasons)) as tidak_sesuai_profil,
  count(*) filter (where 'kurang_aman' = any (reasons)) as kurang_aman,
  count(*) filter (where 'kurang_membantu' = any (reasons)) as kurang_membantu
from public.coach_feedback
group by 1
order by 1 desc;

revoke all on table public.coach_feedback_daily from anon, authenticated;
grant select on table public.coach_feedback_daily to service_role;
