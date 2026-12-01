-- XO Arena database foundation. Run in Supabase SQL Editor.
create extension if not exists pgcrypto;
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  display_name text not null default 'Arena Player',
  avatar_url text,
  created_at timestamptz not null default now()
);
create table if not exists public.rooms (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[A-Z0-9]{6}$'),
  host_id uuid not null references auth.users(id) on delete cascade,
  guest_id uuid references auth.users(id) on delete set null,
  board jsonb not null default '[null,null,null,null,null,null,null,null,null]'::jsonb,
  turn text not null default 'X' check (turn in ('X','O')),
  status text not null default 'waiting' check (status in ('waiting','playing','finished')),
  winner text check (winner in ('X','O','draw')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create table if not exists public.matches (
  id uuid primary key default gen_random_uuid(),
  room_id uuid references public.rooms(id) on delete set null,
  player_x uuid references auth.users(id) on delete set null,
  player_o uuid references auth.users(id) on delete set null,
  result text not null check (result in ('X','O','draw')),
  moves jsonb not null default '[]'::jsonb,
  completed_at timestamptz not null default now()
);
create index if not exists rooms_code_idx on public.rooms(code);
create index if not exists matches_players_idx on public.matches(player_x,player_o);

alter table public.profiles enable row level security;
alter table public.rooms enable row level security;
alter table public.matches enable row level security;

create policy "Profiles are readable by authenticated users" on public.profiles for select to authenticated using (true);
create policy "Users create own profile" on public.profiles for insert to authenticated with check (auth.uid()=id);
create policy "Users update own profile" on public.profiles for update to authenticated using (auth.uid()=id) with check (auth.uid()=id);
create policy "Authenticated users can find waiting rooms" on public.rooms for select to authenticated using (true);
create policy "Host creates room" on public.rooms for insert to authenticated with check (auth.uid()=host_id);
create policy "Participants update room" on public.rooms for update to authenticated using (auth.uid()=host_id or auth.uid()=guest_id or (guest_id is null and status='waiting')) with check (auth.uid()=host_id or auth.uid()=guest_id);
create policy "Host deletes own room" on public.rooms for delete to authenticated using (auth.uid()=host_id);
create policy "Participants read match history" on public.matches for select to authenticated using (auth.uid()=player_x or auth.uid()=player_o);

-- Realtime updates power the live room board.
alter publication supabase_realtime add table public.rooms;

-- Create a profile automatically when a user signs up.
create or replace function public.handle_new_user() returns trigger language plpgsql security definer set search_path = public as $$
begin
  insert into public.profiles(id, display_name) values(new.id, coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email,'@',1)));
  return new;
end; $$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users for each row execute procedure public.handle_new_user();

-- Atomic, server-side room joining and move validation. The client never chooses the mark or next turn.
create or replace function public.join_room_by_code(p_code text) returns public.rooms
language plpgsql security definer set search_path=public as $$
declare r public.rooms;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  select * into r from public.rooms where code=upper(p_code) and status='waiting' for update;
  if not found then raise exception 'Room not found or no longer waiting'; end if;
  if r.host_id=auth.uid() then raise exception 'You cannot join your own room'; end if;
  if r.guest_id is not null then raise exception 'Room is full'; end if;
  update public.rooms set guest_id=auth.uid(),status='playing',updated_at=now() where id=r.id returning * into r;
  return r;
end; $$;

create or replace function public.play_room_move(p_room_id uuid,p_index integer) returns public.rooms
language plpgsql security definer set search_path=public as $$
declare r public.rooms; b jsonb; mark text; next_mark text; w text; winning integer[][] := array[[0,1,2],[3,4,5],[6,7,8],[0,3,6],[1,4,7],[2,5,8],[0,4,8],[2,4,6]]; a integer[]; all_full boolean;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  if p_index < 0 or p_index > 8 then raise exception 'Invalid square'; end if;
  select * into r from public.rooms where id=p_room_id for update;
  if not found then raise exception 'Room not found'; end if;
  if r.status <> 'playing' then raise exception 'Match is not active'; end if;
  if auth.uid()=r.host_id then mark:='X'; elsif auth.uid()=r.guest_id then mark:='O'; else raise exception 'You are not a player in this room'; end if;
  if r.turn<>mark then raise exception 'It is not your turn'; end if;
  b:=r.board;
  if b->p_index is distinct from 'null'::jsonb then raise exception 'Square is already occupied'; end if;
  b:=jsonb_set(b,array[p_index::text],to_jsonb(mark),false);
  w:=null;
  foreach a slice 1 in array winning loop
    if b->>(a[1]-1)=b->>(a[2]-1) and b->>(a[2]-1)=b->>(a[3]-1) and b->>(a[1]-1) is not null then w:=mark; exit; end if;
  end loop;
  select bool_and(value <> 'null'::jsonb) into all_full from jsonb_array_elements(b);
  next_mark:=case when mark='X' then 'O' else 'X' end;
  update public.rooms set board=b,turn=next_mark,winner=coalesce(w,case when all_full then 'draw' else null end),status=case when w is not null or all_full then 'finished' else 'playing' end,updated_at=now() where id=p_room_id returning * into r;
  return r;
end; $$;
revoke all on function public.join_room_by_code(text) from public;
revoke all on function public.play_room_move(uuid,integer) from public;
grant execute on function public.join_room_by_code(text) to authenticated;
grant execute on function public.play_room_move(uuid,integer) to authenticated;

-- Prevent clients from directly rewriting board state. The security-definer RPCs above are the write path.
drop policy if exists "Participants update room" on public.rooms;
create policy "Participants may update room metadata" on public.rooms for update to authenticated using (auth.uid()=host_id or auth.uid()=guest_id) with check (auth.uid()=host_id or auth.uid()=guest_id);

create or replace function public.rematch_room(p_room_id uuid) returns public.rooms
language plpgsql security definer set search_path=public as $$
declare r public.rooms;
begin
  if auth.uid() is null then raise exception 'Sign in required'; end if;
  select * into r from public.rooms where id=p_room_id for update;
  if not found then raise exception 'Room not found'; end if;
  if auth.uid()<>r.host_id and auth.uid()<>r.guest_id then raise exception 'You are not a player in this room'; end if;
  update public.rooms set board='[null,null,null,null,null,null,null,null,null]'::jsonb,turn='X',winner=null,status=case when guest_id is null then 'waiting' else 'playing' end,updated_at=now() where id=p_room_id returning * into r;
  return r;
end; $$;
revoke all on function public.rematch_room(uuid) from public;
grant execute on function public.rematch_room(uuid) to authenticated;
-- All board mutations are restricted to the validated RPC functions.
drop policy if exists "Participants may update room metadata" on public.rooms;
revoke update on public.rooms from authenticated;
