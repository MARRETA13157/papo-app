-- Papo Social: tribos, salas de voz/vídeo e presentes simbólicos.
-- Execute no SQL Editor do Supabase do projeto Papo uma única vez.
-- Presentes usam mensagens de texto existentes: não há moedas, compras ou saldo.

create table if not exists public.tribes (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) between 3 and 40),
  description text not null default '' check (length(description) <= 180),
  created_by uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now()
);

create table if not exists public.tribe_members (
  tribe_id uuid not null references public.tribes(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','member')),
  joined_at timestamptz not null default now(),
  primary key (tribe_id,user_id)
);

create table if not exists public.voice_rooms (
  id uuid primary key default gen_random_uuid(),
  tribe_id uuid references public.tribes(id) on delete set null,
  title text not null check (length(trim(title)) between 3 and 60),
  topic text not null default '' check (length(topic) <= 160),
  room_code text not null unique check (room_code ~ '^papo-[a-f0-9-]{36}$'),
  created_by uuid not null references auth.users(id) on delete cascade,
  status text not null default 'open' check (status in ('open','closed')),
  created_at timestamptz not null default now()
);
create index if not exists tribe_members_user_id_idx on public.tribe_members(user_id);
create index if not exists voice_rooms_status_created_idx on public.voice_rooms(status,created_at desc);
create index if not exists voice_rooms_tribe_idx on public.voice_rooms(tribe_id);

create or replace function public.is_tribe_member(p_tribe_id uuid)
returns boolean language sql security definer stable set search_path=public,auth
as $$ select exists (select 1 from public.tribe_members where tribe_id=p_tribe_id and user_id=auth.uid()) $$;
revoke all on function public.is_tribe_member(uuid) from public;
grant execute on function public.is_tribe_member(uuid) to authenticated;

create or replace function public.create_tribe(p_name text,p_description text default '')
returns uuid language plpgsql security definer set search_path=public,auth as $$
declare tid uuid;
begin
  if auth.uid() is null then raise exception 'Authentication required'; end if;
  if length(trim(coalesce(p_name,''))) < 3 or length(trim(p_name)) > 40 then raise exception 'Tribe name must be 3-40 characters'; end if;
  if length(coalesce(p_description,'')) > 180 then raise exception 'Description too long'; end if;
  insert into public.tribes(name,description,created_by) values(trim(p_name),trim(coalesce(p_description,'')),auth.uid()) returning id into tid;
  insert into public.tribe_members(tribe_id,user_id,role) values(tid,auth.uid(),'owner');
  return tid;
end $$;
revoke all on function public.create_tribe(text,text) from public;
grant execute on function public.create_tribe(text,text) to authenticated;

alter table public.tribes enable row level security;
alter table public.tribe_members enable row level security;
alter table public.voice_rooms enable row level security;

drop policy if exists tribes_read_signed_in on public.tribes;
create policy tribes_read_signed_in on public.tribes for select to authenticated using (true);
drop policy if exists tribe_members_read_signed_in on public.tribe_members;
create policy tribe_members_read_signed_in on public.tribe_members for select to authenticated using (true);
drop policy if exists tribe_members_join_self on public.tribe_members;
create policy tribe_members_join_self on public.tribe_members for insert to authenticated
  with check (user_id=auth.uid() and role='member' and exists(select 1 from public.tribes t where t.id=tribe_id));
drop policy if exists tribe_members_leave_self on public.tribe_members;
create policy tribe_members_leave_self on public.tribe_members for delete to authenticated
  using (user_id=auth.uid() and role='member');
revoke insert,update,delete on public.tribes from anon,authenticated;
revoke update on public.tribe_members from anon,authenticated;

drop policy if exists voice_rooms_read_visible on public.voice_rooms;
create policy voice_rooms_read_visible on public.voice_rooms for select to authenticated
  using (status='open' and (tribe_id is null or public.is_tribe_member(tribe_id)) or created_by=auth.uid());
drop policy if exists voice_rooms_create_member on public.voice_rooms;
create policy voice_rooms_create_member on public.voice_rooms for insert to authenticated
  with check (created_by=auth.uid() and status='open' and (tribe_id is null or public.is_tribe_member(tribe_id)));
drop policy if exists voice_rooms_update_owner on public.voice_rooms;
create policy voice_rooms_update_owner on public.voice_rooms for update to authenticated
  using (created_by=auth.uid()) with check (created_by=auth.uid());
revoke update,delete on public.voice_rooms from anon,authenticated;

grant select on public.tribes,public.tribe_members,public.voice_rooms to authenticated;
grant insert,delete on public.tribe_members to authenticated;
grant insert on public.voice_rooms to authenticated;
grant update(status) on public.voice_rooms to authenticated;
