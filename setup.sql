-- 家庭画廊：Supabase 设置（第 2 版：输入家庭口令的人都能看、能上传）
-- 用法：Supabase 后台 → SQL Editor → New query → 粘贴全部 → 先改第 1 步里的口令 → Run
-- 这份脚本可以重复运行：以后想换口令，改完口令再运行一次就行。

-- 1. 家庭口令（改成你们自己的，建议 6 位以上，越长越难被猜中）
create table if not exists public.family_secret (
  id int primary key default 1 check (id = 1),
  code text not null
);
insert into public.family_secret (id, code) values (1, '改成你们的家庭口令')
on conflict (id) do update set code = excluded.code;
alter table public.family_secret enable row level security;   -- 网页读不到口令
revoke all on public.family_secret from anon, authenticated;

-- 2. 输对口令的设备会记在这里
create table if not exists public.members (
  uid uuid primary key references auth.users(id) on delete cascade,
  joined_at timestamptz not null default now()
);
alter table public.members enable row level security;
revoke all on public.members from anon, authenticated;

create or replace function public.is_member() returns boolean
language sql stable security definer set search_path = public as $$
  select auth.uid() is not null and exists (select 1 from public.members where uid = auth.uid());
$$;

create or replace function public.join_family(code text) returns boolean
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return false; end if;
  if exists (select 1 from public.family_secret s where s.code = join_family.code) then
    insert into public.members (uid) values (auth.uid()) on conflict do nothing;
    return true;
  end if;
  perform pg_sleep(1);   -- 输错时故意慢一点，防止被反复猜
  return false;
end $$;

revoke all on function public.is_member() from public;
revoke all on function public.join_family(text) from public;
grant execute on function public.is_member() to authenticated;
grant execute on function public.join_family(text) to authenticated;

-- 3. 相册和照片
create table if not exists public.albums (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  sort bigint not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.photos (
  id uuid primary key default gen_random_uuid(),
  full_path text not null,
  thumb_path text not null,
  w int, h int,
  album uuid references public.albums(id) on delete set null,
  caption text not null default '',
  taken date,
  file_name text,
  added_at timestamptz not null default now()
);

-- 4. 权限：只有输对口令的成员能看、能改
alter table public.albums enable row level security;
alter table public.photos enable row level security;

drop policy if exists "anyone reads albums" on public.albums;
drop policy if exists "editors write albums" on public.albums;
drop policy if exists "anyone reads photos" on public.photos;
drop policy if exists "editors write photos" on public.photos;
drop policy if exists "members use albums" on public.albums;
drop policy if exists "members use photos" on public.photos;

create policy "members use albums" on public.albums for all to authenticated
  using (public.is_member()) with check (public.is_member());
create policy "members use photos" on public.photos for all to authenticated
  using (public.is_member()) with check (public.is_member());

revoke all on public.albums, public.photos from anon;
grant usage on schema public to anon, authenticated;
grant select, insert, update, delete on public.albums, public.photos to authenticated;

-- 5. 存照片的地方（成员能上传、删除；照片地址是随机的长串，外人猜不到）
insert into storage.buckets (id, name, public)
values ('photos', 'photos', true)
on conflict (id) do update set public = true;

drop policy if exists "editors upload photos" on storage.objects;
drop policy if exists "editors delete photos" on storage.objects;
drop policy if exists "members upload photos" on storage.objects;
drop policy if exists "members delete photos" on storage.objects;
create policy "members upload photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and public.is_member());
create policy "members delete photos" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and public.is_member());

-- 6. 实时同步：有人上传后，其他人打开着的页面会自动刷新
do $$ begin
  alter publication supabase_realtime add table public.photos;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.albums;
exception when duplicate_object then null; end $$;

-- 第 1 版留下的管理员邮箱表已不再使用，可以留着，也可以删掉：
-- drop function if exists public.is_editor(); drop table if exists public.editors;
