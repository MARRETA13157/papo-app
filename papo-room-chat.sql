-- Papo: mensagens e presentes simbólicos nas salas, executado depois de papo-social-setup.sql.
create table if not exists public.room_posts (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.voice_rooms(id) on delete cascade,
  author_id uuid not null references auth.users(id) on delete cascade,
  kind text not null check(kind in ('message','gift')),
  body text not null check(length(trim(body)) between 1 and 300),
  created_at timestamptz not null default now()
);
create index if not exists room_posts_room_created_idx on public.room_posts(room_id,created_at);
alter table public.room_posts enable row level security;
drop policy if exists room_posts_read_visible on public.room_posts;
create policy room_posts_read_visible on public.room_posts for select to authenticated using (
  exists (select 1 from public.voice_rooms r where r.id=room_id and r.status='open' and (r.tribe_id is null or public.is_tribe_member(r.tribe_id)))
);
drop policy if exists room_posts_insert_visible on public.room_posts;
create policy room_posts_insert_visible on public.room_posts for insert to authenticated with check (
  author_id=auth.uid() and exists (select 1 from public.voice_rooms r where r.id=room_id and r.status='open' and (r.tribe_id is null or public.is_tribe_member(r.tribe_id)))
);
revoke all on public.room_posts from anon,authenticated;
grant select,insert on public.room_posts to authenticated;
grant update(topic) on public.voice_rooms to authenticated;
