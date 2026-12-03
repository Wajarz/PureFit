-- =====================================================================
-- PureFit: trigger otomatis
--   1. Buat baris profiles saat user sign up
--   2. Hitung target kalori & makro di server (rumus = CalorieCalculator)
--   3. Isi snapshot gizi food_logs dari katalog foods
--   4. Sinkronkan profiles.weight_kg dengan catatan berat terbaru
-- =====================================================================

-- ---------------------------------------------------------------------
-- 1. Profil otomatis saat sign up
--    full_name diambil dari metadata sign up, contoh di Flutter:
--    supabase.auth.signUp(email: ..., password: ...,
--                         data: {'full_name': 'Budi'})
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, full_name, avatar_url)
  values (
    new.id,
    left(new.raw_user_meta_data ->> 'full_name', 100),
    new.raw_user_meta_data ->> 'avatar_url'
  )
  on conflict (id) do nothing;
  return new;
end;
$$;

create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- ---------------------------------------------------------------------
-- 2. Target kalori & makro
--    Rumus sama persis dengan lib/core/utils/calorie_calculator.dart:
--      BMR (Mifflin-St Jeor) -> TDEE (x faktor aktivitas)
--      -> target (-500 / 0 / +500) -> makro 30/40/30
--    Hasil dibulatkan ke bawah seperti .toInt() di Dart.
--    Target hanya terisi bila semua data profil sudah lengkap.
-- ---------------------------------------------------------------------
create or replace function public.compute_profile_targets()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_age    integer;
  v_bmr    double precision;
  v_tdee   double precision;
  v_target integer;
begin
  if new.gender is null or new.birth_date is null or new.height_cm is null
     or new.weight_kg is null or new.activity_level is null or new.goal_type is null then
    new.daily_calorie_target := null;
    new.protein_target_g     := null;
    new.carbs_target_g       := null;
    new.fat_target_g         := null;
    return new;
  end if;

  v_age := extract(year from age(current_date, new.birth_date))::integer;

  v_bmr := (10 * new.weight_kg::double precision)
         + (6.25 * new.height_cm::double precision)
         - (5 * v_age)
         + case when new.gender = 'male' then 5 else -161 end;

  v_tdee := v_bmr * case new.activity_level
                      when 'sedentary'         then 1.2
                      when 'lightly_active'    then 1.375
                      when 'moderately_active' then 1.55
                      when 'very_active'       then 1.725
                      when 'extra_active'      then 1.9
                      else 1.2
                    end;

  v_target := trunc(case new.goal_type
                      when 'weight_loss' then v_tdee - 500
                      when 'weight_gain' then v_tdee + 500
                      else v_tdee
                    end)::integer;

  new.daily_calorie_target := v_target;
  new.protein_target_g     := trunc(v_target * 0.3 / 4)::integer;
  new.carbs_target_g       := trunc(v_target * 0.4 / 4)::integer;
  new.fat_target_g         := trunc(v_target * 0.3 / 9)::integer;
  return new;
end;
$$;

create trigger profiles_compute_targets
  before insert or update on public.profiles
  for each row execute function public.compute_profile_targets();

-- ---------------------------------------------------------------------
-- 3. Snapshot gizi food_logs
--    Bila food_id diisi, client cukup kirim food_id + meal_type + servings;
--    food_name & gizi diisi otomatis (gizi per porsi x servings).
--    Bila food_id kosong (input manual), client wajib kirim food_name & calories.
-- ---------------------------------------------------------------------
create or replace function public.fill_food_log_nutrition()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_food public.foods%rowtype;
begin
  if new.food_id is null then
    return new;
  end if;

  -- Ikut RLS: user hanya bisa memakai makanan global atau buatannya sendiri.
  select * into v_food from public.foods f where f.id = new.food_id;
  if not found then
    raise exception 'Makanan dengan id % tidak ditemukan', new.food_id
      using errcode = 'foreign_key_violation';
  end if;

  new.food_name := v_food.name;
  new.calories  := round(v_food.calories  * new.servings, 1);
  new.protein_g := round(v_food.protein_g * new.servings, 1);
  new.carbs_g   := round(v_food.carbs_g   * new.servings, 1);
  new.fat_g     := round(v_food.fat_g     * new.servings, 1);
  return new;
end;
$$;

create trigger food_logs_fill_nutrition
  before insert or update of food_id, servings on public.food_logs
  for each row execute function public.fill_food_log_nutrition();

-- ---------------------------------------------------------------------
-- 4. profiles.weight_kg selalu = catatan berat terbaru
--    (otomatis memicu hitung ulang target kalori)
-- ---------------------------------------------------------------------
create or replace function public.sync_profile_weight()
returns trigger
language plpgsql
set search_path = ''
as $$
declare
  v_user   uuid := coalesce(new.user_id, old.user_id);
  v_weight numeric;
begin
  select w.weight_kg into v_weight
  from public.weight_logs w
  where w.user_id = v_user
  order by w.logged_on desc, w.created_at desc
  limit 1;

  if v_weight is not null then
    update public.profiles p
       set weight_kg = v_weight
     where p.id = v_user
       and p.weight_kg is distinct from v_weight;
  end if;
  return null;
end;
$$;

create trigger weight_logs_sync_profile
  after insert or update or delete on public.weight_logs
  for each row execute function public.sync_profile_weight();
