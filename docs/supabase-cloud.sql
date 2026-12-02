-- 전시 시뮬레이터 클라우드 저장용 (Supabase SQL Editor에 통째로 붙여 넣고 Run)
-- 로그인한 사람은 자기 전시와 사진만 읽고 쓸 수 있어요 (RLS).

-- 1) 전시 내용
create table if not exists public.exhibitions (
  user_id    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  id         text not null check (id ~ '^[A-Za-z0-9_-]{1,64}$'),
  title      text not null default '' check (char_length(title) <= 200),
  data       jsonb not null default '{}'::jsonb check (pg_column_size(data) < 2000000),
  updated_at timestamptz not null default now(),
  deleted    boolean not null default false,
  primary key (user_id, id)
);

create or replace function public.exhibitions_touch() returns trigger
language plpgsql set search_path = '' as $$
begin new.updated_at := now(); return new; end $$;

drop trigger if exists exhibitions_touch on public.exhibitions;
create trigger exhibitions_touch before update on public.exhibitions
for each row execute function public.exhibitions_touch();

alter table public.exhibitions enable row level security;
-- 새 프로젝트는 표를 만들어도 로그인 사용자에게 권한을 자동으로 주지 않아요. 로그인 사용자만 허용 (anon은 막힘)
revoke all on public.exhibitions from anon;
grant select, insert, update, delete on public.exhibitions to authenticated;

drop policy if exists "own exhibitions select" on public.exhibitions;
drop policy if exists "own exhibitions insert" on public.exhibitions;
drop policy if exists "own exhibitions update" on public.exhibitions;
drop policy if exists "own exhibitions delete" on public.exhibitions;
create policy "own exhibitions select" on public.exhibitions for select to authenticated using ((select auth.uid()) = user_id);
create policy "own exhibitions insert" on public.exhibitions for insert to authenticated with check ((select auth.uid()) = user_id);
create policy "own exhibitions update" on public.exhibitions for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id);
create policy "own exhibitions delete" on public.exhibitions for delete to authenticated using ((select auth.uid()) = user_id);

-- 2) 작품 사진 (비공개 버킷, 한 장 최대 3MB, jpg/png/webp만)
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('exhibition-images', 'exhibition-images', false, 3145728, array['image/jpeg','image/png','image/webp'])
on conflict (id) do update set public = false, file_size_limit = excluded.file_size_limit, allowed_mime_types = excluded.allowed_mime_types;

-- 경로 첫 폴더가 내 사용자 id인 파일만
drop policy if exists "own images select" on storage.objects;
drop policy if exists "own images insert" on storage.objects;
drop policy if exists "own images update" on storage.objects;
drop policy if exists "own images delete" on storage.objects;
create policy "own images select" on storage.objects for select to authenticated
  using (bucket_id = 'exhibition-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "own images insert" on storage.objects for insert to authenticated
  with check (bucket_id = 'exhibition-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "own images update" on storage.objects for update to authenticated
  using (bucket_id = 'exhibition-images' and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id = 'exhibition-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy "own images delete" on storage.objects for delete to authenticated
  using (bucket_id = 'exhibition-images' and (storage.foldername(name))[1] = (select auth.uid())::text);
