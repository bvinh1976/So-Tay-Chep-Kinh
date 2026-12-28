create table public.quan_tri (user_id uuid primary key references auth.users(id) on delete cascade);
alter table public.quan_tri enable row level security;
revoke all on public.quan_tri from anon, authenticated;
grant select on public.quan_tri to authenticated;
create policy "xem quyen cua minh" on public.quan_tri for select to authenticated using (user_id = (select auth.uid()));

create table public.bai_dong_gop (
  id bigint generated always as identity primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  ten_tac_gia text not null check (char_length(btrim(ten_tac_gia)) between 2 and 40),
  ten text not null check (char_length(btrim(ten)) between 3 and 120),
  mo_ta text not null default '' check (char_length(mo_ta) <= 300),
  noi_dung text not null check (char_length(btrim(noi_dung)) between 10 and 60000),
  nguon text not null check (char_length(btrim(nguon)) between 5 and 300),
  cam_ket boolean not null check (cam_ket),
  trang_thai text not null default 'cho_duyet' check (trang_thai in ('cho_duyet','da_duyet','tu_choi')),
  ly_do text not null default '' check (char_length(ly_do) <= 500),
  tao_luc timestamptz not null default now()
);
create index on public.bai_dong_gop (user_id);
alter table public.bai_dong_gop enable row level security;
revoke all on public.bai_dong_gop from anon, authenticated;
grant select, delete on public.bai_dong_gop to authenticated;
grant insert (ten_tac_gia, ten, mo_ta, noi_dung, nguon, cam_ket) on public.bai_dong_gop to authenticated;
grant update (trang_thai, ly_do) on public.bai_dong_gop to authenticated;

create policy "xem bai" on public.bai_dong_gop for select to authenticated using (
  trang_thai = 'da_duyet' or user_id = (select auth.uid())
  or exists (select 1 from public.quan_tri q where q.user_id = (select auth.uid())));
-- mỗi người tối đa 5 bài đang chờ duyệt
create function public.so_bai_cho() returns bigint language sql stable security invoker set search_path = '' as
$$ select count(*) from public.bai_dong_gop where user_id = auth.uid() and trang_thai = 'cho_duyet' $$;
create policy "gui bai" on public.bai_dong_gop for insert to authenticated with check (
  user_id = (select auth.uid()) and trang_thai = 'cho_duyet' and public.so_bai_cho() < 5);
create policy "duyet bai" on public.bai_dong_gop for update to authenticated
  using (exists (select 1 from public.quan_tri q where q.user_id = (select auth.uid())))
  with check (exists (select 1 from public.quan_tri q where q.user_id = (select auth.uid())));
create policy "xoa bai" on public.bai_dong_gop for delete to authenticated using (
  (user_id = (select auth.uid()) and trang_thai <> 'da_duyet')
  or exists (select 1 from public.quan_tri q where q.user_id = (select auth.uid())));

create table public.binh_luan (
  id bigint generated always as identity primary key,
  bai_id bigint not null references public.bai_dong_gop(id) on delete cascade,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  ten_tac_gia text not null check (char_length(btrim(ten_tac_gia)) between 2 and 40),
  noi_dung text not null check (char_length(btrim(noi_dung)) between 1 and 2000),
  tao_luc timestamptz not null default now()
);
create index on public.binh_luan (bai_id);
create index on public.binh_luan (user_id);
alter table public.binh_luan enable row level security;
revoke all on public.binh_luan from anon, authenticated;
grant select, delete on public.binh_luan to authenticated;
grant insert (bai_id, ten_tac_gia, noi_dung) on public.binh_luan to authenticated;
create policy "xem binh luan" on public.binh_luan for select to authenticated using (
  exists (select 1 from public.bai_dong_gop b where b.id = bai_id));
create policy "viet binh luan" on public.binh_luan for insert to authenticated with check (
  user_id = (select auth.uid()) and exists (select 1 from public.bai_dong_gop b where b.id = bai_id));
create policy "xoa binh luan" on public.binh_luan for delete to authenticated using (
  user_id = (select auth.uid()) or exists (select 1 from public.quan_tri q where q.user_id = (select auth.uid())));

-- Duyệt bài thì đưa vào thư viện; bỏ duyệt hoặc xóa thì ẩn đi
create schema if not exists noi_bo;
create function noi_bo.dong_bo_kinh() returns trigger language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    delete from public.kinh where id = 'dg-' || old.id;
    return old;
  end if;
  if new.trang_thai = 'da_duyet' then
    insert into public.kinh (id, ten, mo_ta, noi_dung, nguon, hien, thu_tu)
    values ('dg-' || new.id, new.ten, coalesce(nullif(new.mo_ta,''), 'Do ' || new.ten_tac_gia || ' đóng góp'), new.noi_dung, new.nguon, true, 200)
    on conflict (id) do update set hien = true;
  else
    update public.kinh set hien = false where id = 'dg-' || new.id;
  end if;
  return new;
end $$;
create trigger dong_bo_kinh after update or delete on public.bai_dong_gop for each row execute function noi_bo.dong_bo_kinh();
