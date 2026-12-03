-- =====================================================================
-- PureFit: fungsi RPC untuk aplikasi
-- Dipanggil dari Flutter dengan supabase.rpc('nama_fungsi', params: {...}).
-- Semua fungsi berjalan sebagai user yang login (security invoker),
-- jadi RLS tetap berlaku.
-- =====================================================================

-- ---------------------------------------------------------------------
-- get_daily_summary: ringkasan satu hari untuk halaman dashboard
--   remaining_calories = target - dimakan + terbakar
--   Contoh: supabase.rpc('get_daily_summary', params: {'p_date': '2026-12-03'})
--   p_date kosong = hari ini menurut zona waktu user.
-- ---------------------------------------------------------------------
create or replace function public.get_daily_summary(p_date date default null)
returns jsonb
language sql
stable
set search_path = ''
as $$
  with d as (
    select coalesce(p_date, public.user_today()) as day
  ),
  prof as (
    select p.daily_calorie_target, p.protein_target_g, p.carbs_target_g, p.fat_target_g
    from public.profiles p
    where p.id = (select auth.uid())
  ),
  food as (
    select
      coalesce(sum(fl.calories), 0)  as calories,
      coalesce(sum(fl.protein_g), 0) as protein_g,
      coalesce(sum(fl.carbs_g), 0)   as carbs_g,
      coalesce(sum(fl.fat_g), 0)     as fat_g,
      coalesce(sum(fl.calories) filter (where fl.meal_type = 'breakfast'), 0) as breakfast,
      coalesce(sum(fl.calories) filter (where fl.meal_type = 'lunch'), 0)     as lunch,
      coalesce(sum(fl.calories) filter (where fl.meal_type = 'dinner'), 0)    as dinner,
      coalesce(sum(fl.calories) filter (where fl.meal_type = 'snack'), 0)     as snack
    from public.food_logs fl, d
    where fl.user_id = (select auth.uid()) and fl.log_date = d.day
  ),
  burn as (
    select coalesce(sum(w.calories_burned), 0) as calories
    from public.workouts w, d
    where w.user_id = (select auth.uid()) and w.log_date = d.day
  )
  select jsonb_build_object(
    'date', d.day,
    'target', jsonb_build_object(
      'calories',  prof.daily_calorie_target,
      'protein_g', prof.protein_target_g,
      'carbs_g',   prof.carbs_target_g,
      'fat_g',     prof.fat_target_g
    ),
    'consumed', jsonb_build_object(
      'calories',  food.calories,
      'protein_g', food.protein_g,
      'carbs_g',   food.carbs_g,
      'fat_g',     food.fat_g
    ),
    'meals', jsonb_build_object(
      'breakfast', food.breakfast,
      'lunch',     food.lunch,
      'dinner',    food.dinner,
      'snack',     food.snack
    ),
    'burned_calories',    burn.calories,
    'net_calories',       food.calories - burn.calories,
    'remaining_calories', prof.daily_calorie_target - food.calories + burn.calories
  )
  from d
  cross join food
  cross join burn
  left join prof on true;
$$;

-- ---------------------------------------------------------------------
-- get_calorie_history: data harian untuk grafik (fl_chart)
--   Satu baris per tanggal (hari tanpa data tetap muncul dengan nilai 0).
--   Maksimal 366 hari per panggilan.
--   Contoh: supabase.rpc('get_calorie_history',
--             params: {'p_start': '2026-11-27', 'p_end': '2026-12-03'})
-- ---------------------------------------------------------------------
create or replace function public.get_calorie_history(p_start date, p_end date)
returns table (
  log_date        date,
  calories_in     numeric,
  calories_out    numeric,
  calorie_target  integer
)
language plpgsql
stable
set search_path = ''
as $$
begin
  if p_start is null or p_end is null or p_end < p_start then
    raise exception 'Rentang tanggal tidak valid' using errcode = 'invalid_parameter_value';
  end if;
  if p_end - p_start > 365 then
    raise exception 'Rentang tanggal maksimal 366 hari' using errcode = 'invalid_parameter_value';
  end if;

  return query
  select
    g.day::date,
    coalesce((select sum(fl.calories) from public.food_logs fl
              where fl.user_id = (select auth.uid()) and fl.log_date = g.day::date), 0),
    coalesce((select sum(w.calories_burned) from public.workouts w
              where w.user_id = (select auth.uid()) and w.log_date = g.day::date), 0),
    (select p.daily_calorie_target from public.profiles p where p.id = (select auth.uid()))
  from generate_series(p_start, p_end, interval '1 day') as g(day)
  order by 1;
end;
$$;

-- ---------------------------------------------------------------------
-- search_foods: cari makanan (toleran salah ketik, mis. "nasi gorng")
--   Contoh: supabase.rpc('search_foods', params: {'p_query': 'nasi'})
-- ---------------------------------------------------------------------
create or replace function public.search_foods(p_query text, p_limit integer default 20)
returns setof public.foods
language sql
stable
set search_path = ''
as $$
  with q as (
    select
      trim(p_query) as term,
      '%' || replace(replace(replace(trim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%' as pattern
  )
  select f.*
  from public.foods f, q
  where char_length(q.term) > 0
    and (f.name ilike q.pattern or extensions.similarity(f.name, q.term) > 0.25)
  order by
    (f.name ilike q.pattern) desc,
    extensions.similarity(f.name, q.term) desc,
    f.is_verified desc,
    f.name
  limit least(greatest(coalesce(p_limit, 20), 1), 50);
$$;

-- ---------------------------------------------------------------------
-- Hak akses: hanya user yang login yang boleh memanggil RPC
-- ---------------------------------------------------------------------
revoke execute on function public.get_daily_summary(date)          from public, anon;
revoke execute on function public.get_calorie_history(date, date)  from public, anon;
revoke execute on function public.search_foods(text, integer)      from public, anon;
grant  execute on function public.get_daily_summary(date)          to authenticated;
grant  execute on function public.get_calorie_history(date, date)  to authenticated;
grant  execute on function public.search_foods(text, integer)      to authenticated;

-- Fungsi trigger/helper tidak untuk dipanggil langsung lewat API
revoke execute on function public.handle_new_user()         from public, anon, authenticated;
revoke execute on function public.compute_profile_targets() from public, anon, authenticated;
revoke execute on function public.fill_food_log_nutrition() from public, anon, authenticated;
revoke execute on function public.sync_profile_weight()     from public, anon, authenticated;
revoke execute on function public.set_updated_at()          from public, anon, authenticated;
