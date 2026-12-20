-- 家庭画廊：Supabase 一次性设置
-- 用法：Supabase 后台 → SQL Editor → New query → 粘贴全部 → 先改下面第 1 步里的邮箱 → Run

-- 1. 能上传和整理照片的人（改成你自己的邮箱；可以加多行）
create table if not exists public.editors (email text primary key);
insert into public.editors (email) values
  ('你的邮箱@example.com')
on conflict do nothing;

alter table public.editors enable row level security;  -- 不开放任何读取，只供下面的函数使用

create or replace function public.is_editor() returns boolean
language sql stable security definer set search_path = public as $$
  select exists (
    select 1 from public.editors
    where lower(email) = lower(coalesce(auth.jwt() ->> 'email', ''))
  );
$$;
grant execute on function public.is_editor() to anon, authenticated;

-- 2. 展厅（相册）和照片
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

-- 3. 权限：所有人可以看，只有 editors 里的人能改
alter table public.albums enable row level security;
alter table public.photos enable row level security;

drop policy if exists "anyone reads albums" on public.albums;
drop policy if exists "editors write albums" on public.albums;
drop policy if exists "anyone reads photos" on public.photos;
drop policy if exists "editors write photos" on public.photos;

create policy "anyone reads albums" on public.albums for select using (true);
create policy "editors write albums" on public.albums for all to authenticated
  using (public.is_editor()) with check (public.is_editor());
create policy "anyone reads photos" on public.photos for select using (true);
create policy "editors write photos" on public.photos for all to authenticated
  using (public.is_editor()) with check (public.is_editor());

-- 3b. 允许网页访问这两张表（新版 Supabase 默认不开放，具体谁能改仍由上面的规则决定）
grant usage on schema public to anon, authenticated;
grant select on public.albums, public.photos to anon, authenticated;
grant insert, update, delete on public.albums, public.photos to authenticated;

-- 4. 存照片的地方（公开读取，只有 editors 能上传和删除）
insert into storage.buckets (id, name, public)
values ('photos', 'photos', true)
on conflict (id) do update set public = true;

drop policy if exists "editors upload photos" on storage.objects;
drop policy if exists "editors delete photos" on storage.objects;
create policy "editors upload photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'photos' and public.is_editor());
create policy "editors delete photos" on storage.objects for delete to authenticated
  using (bucket_id = 'photos' and public.is_editor());

-- 5. 实时同步：有人上传后，其他人打开着的页面会自动刷新
do $$ begin
  alter publication supabase_realtime add table public.photos;
exception when duplicate_object then null; end $$;
do $$ begin
  alter publication supabase_realtime add table public.albums;
exception when duplicate_object then null; end $$;
