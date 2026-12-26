-- Chạy một lần trong Supabase > SQL Editor
create table public.so_tay (
  user_id uuid primary key references auth.users(id) on delete cascade,
  data jsonb not null default '{}'::jsonb check (pg_column_size(data) < 1000000),
  updated_at timestamptz not null default now()
);
alter table public.so_tay enable row level security;
revoke all on public.so_tay from anon;
grant select, insert, update on public.so_tay to authenticated;
-- Mỗi người chỉ đọc và sửa được sổ của chính mình
create policy "doc so cua minh" on public.so_tay for select to authenticated using ((select auth.uid()) = user_id);
create policy "tao so cua minh" on public.so_tay for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "sua so cua minh" on public.so_tay for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);

