-- Hak akses tabel untuk Data API, ditulis eksplisit.
--
-- Project Supabase baru (2026) tidak lagi otomatis memberi role API
-- (anon, authenticated, service_role) hak SELECT/INSERT/UPDATE/DELETE pada
-- tabel di schema public. Tanpa grant ini aplikasi mendapat
-- "permission denied for table ..." walaupun user sudah login.
--
-- Prinsip: hanya user yang login (authenticated), dan hanya operasi yang
-- memang diizinkan policy RLS-nya; RLS tetap membatasi ke baris milik user
-- sendiri. Tidak ada akses untuk anon (pengunjung tanpa login).
-- service_role (hanya dipakai di server, tidak pernah di aplikasi) mendapat
-- akses penuh, sama seperti default Supabase sebelumnya.

grant select, insert, update on table public.profiles to authenticated;
grant select, insert, update, delete on table public.food_items to authenticated;
grant select, insert, update, delete on table public.food_logs to authenticated;
grant select, insert, update, delete on table public.weight_logs to authenticated;
grant select, insert, delete on table public.chat_messages to authenticated;
grant select, insert on table public.ai_usage_logs to authenticated;

grant all on table
  public.profiles,
  public.food_items,
  public.food_logs,
  public.weight_logs,
  public.chat_messages,
  public.ai_usage_logs
to service_role;
