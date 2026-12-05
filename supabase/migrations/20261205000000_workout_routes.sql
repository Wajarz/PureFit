-- Kolom rute GPS untuk workouts. File terpisah karena
-- 20261204000000_workouts.sql mungkin sudah dijalankan.
alter table public.workouts
  add column if not exists route jsonb
    check (route is null or (jsonb_typeof(route) = 'array' and jsonb_array_length(route) <= 2000)),
  add column if not exists elevation_gain_m numeric(6, 1)
    check (elevation_gain_m is null or elevation_gain_m between 0 and 10000),
  add column if not exists splits_sec jsonb
    check (splits_sec is null or (jsonb_typeof(splits_sec) = 'array' and jsonb_array_length(splits_sec) <= 300));
