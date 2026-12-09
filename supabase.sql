-- Side Quest: archivio condiviso delle missioni.
-- Ogni coppia ha un codice "stanza" segreto e lungo; si legge e si scrive solo conoscendolo.
create table if not exists public.missions (
  room text not null check (length(room) between 20 and 64),
  id text not null check (length(id) <= 40),
  data jsonb not null check (octet_length(data::text) < 6000),
  updated_at timestamptz not null default now(),
  primary key (room, id)
);
alter table public.missions enable row level security;
revoke all on public.missions from anon, authenticated;

create or replace function public.sq_list(p_room text)
returns table (id text, data jsonb, updated_at timestamptz)
language sql security definer set search_path = public as $$
  select m.id, m.data, m.updated_at from public.missions m
  where m.room = p_room and length(p_room) >= 20
  order by m.updated_at desc limit 500;
$$;

create or replace function public.sq_put(p_room text, p_id text, p_data jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if length(p_room) < 20 then raise exception 'room'; end if;
  if (select count(*) from public.missions where room = p_room) >= 500
     and not exists (select 1 from public.missions where room = p_room and id = p_id) then
    raise exception 'full';
  end if;
  insert into public.missions (room, id, data, updated_at) values (p_room, p_id, p_data, now())
  on conflict (room, id) do update set data = excluded.data, updated_at = now();
end $$;

create or replace function public.sq_del(p_room text, p_id text)
returns void language sql security definer set search_path = public as $$
  delete from public.missions where room = p_room and id = p_id and length(p_room) >= 20;
$$;

revoke all on function public.sq_list(text), public.sq_put(text, text, jsonb), public.sq_del(text, text) from public;
grant execute on function public.sq_list(text), public.sq_put(text, text, jsonb), public.sq_del(text, text) to anon;

-- Notifiche: un abbonamento push per ogni telefono collegato
create table if not exists public.push_subs (
  endpoint text primary key check (length(endpoint) < 1000),
  room text not null check (length(room) between 20 and 64),
  uid text not null check (length(uid) < 40),
  sub jsonb not null check (octet_length(sub::text) < 2000),
  updated_at timestamptz not null default now()
);
alter table public.push_subs enable row level security;
revoke all on public.push_subs from anon, authenticated;

create or replace function public.sq_sub(p_room text, p_uid text, p_sub jsonb)
returns void language plpgsql security definer set search_path = public as $$
begin
  if length(p_room) < 20 or p_sub->>'endpoint' is null then raise exception 'bad'; end if;
  insert into public.push_subs (endpoint, room, uid, sub, updated_at)
  values (p_sub->>'endpoint', p_room, p_uid, p_sub, now())
  on conflict (endpoint) do update set room = excluded.room, uid = excluded.uid, sub = excluded.sub, updated_at = now();
end $$;
revoke all on function public.sq_sub(text, text, jsonb) from public;
grant execute on function public.sq_sub(text, text, jsonb) to anon;
grant select, delete on public.push_subs to service_role;
