create table if not exists public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  email text not null,
  name text not null default '',
  role text not null default 'mesario'
    check (role in ('admin', 'mesario', 'organizador', 'publicador')),
  is_active boolean not null default false,
  must_change_password boolean not null default false,
  created_at timestamptz not null default now()
);

alter table public.profiles
  add column if not exists is_active boolean not null default false;

create or replace function public.current_profile_role()
returns text
language sql
stable
security definer
set search_path = public
as $$
  select role
  from public.profiles
  where id = (select auth.uid())
    and is_active
$$;

revoke all on function public.current_profile_role() from public;
grant execute on function public.current_profile_role() to authenticated;

create or replace function public.handle_new_auth_user()
returns trigger
language plpgsql
security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, email, name)
  values (
    new.id,
    new.email,
    coalesce(new.raw_user_meta_data ->> 'name', '')
  )
  on conflict (id) do update
  set email = excluded.email;
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute procedure public.handle_new_auth_user();

insert into public.profiles (id, email, name)
select
  id,
  coalesce(email, ''),
  coalesce(raw_user_meta_data ->> 'name', '')
from auth.users
on conflict (id) do nothing;

alter table public.profiles enable row level security;
revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;
grant update (name, must_change_password) on public.profiles to authenticated;

drop policy if exists "Users can read their own profile or admins can read all" on public.profiles;
create policy "Users can read their own profile or admins can read all"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()) or (select public.current_profile_role()) = 'admin');

drop policy if exists "Users can update their own profile" on public.profiles;
create policy "Users can update their own profile"
  on public.profiles for update to authenticated
  using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create table if not exists public.tournament_state (
  id text primary key check (id = 'current'),
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

insert into public.tournament_state (id, data)
values ('current', '{}'::jsonb)
on conflict (id) do nothing;

alter table public.tournament_state enable row level security;
revoke all on public.tournament_state from anon, authenticated;
grant select on public.tournament_state to anon, authenticated;
grant update (data) on public.tournament_state to authenticated;

drop policy if exists "Tournament state is public to read" on public.tournament_state;
create policy "Tournament state is public to read"
  on public.tournament_state for select to anon, authenticated
  using (true);

drop policy if exists "Authorized staff can update tournament state" on public.tournament_state;
create policy "Authorized staff can update tournament state"
  on public.tournament_state for update to authenticated
  using ((select public.current_profile_role()) in ('admin', 'mesario', 'organizador', 'publicador'))
  with check ((select public.current_profile_role()) in ('admin', 'mesario', 'organizador', 'publicador'));

create or replace function public.guard_tournament_state_update()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
declare
  actor_role text := public.current_profile_role();
  changed_key text;
  allowed_keys text[];
begin
  if actor_role = 'admin' then
    new.updated_at := now();
    return new;
  end if;

  if actor_role = 'organizador' then
    allowed_keys := array[
      'registeredTeams', 'regulation', 'schedulePublished', 'scheduledMatches',
      'activeFixtureKey', 'selectedFixtureKey', 'activeMatch', 'scoringRule'
    ];
  elsif actor_role = 'mesario' then
    allowed_keys := array[
      'score', 'sets', 'setNumber', 'setResults', 'matchRecords', 'matchFinished',
      'pendingSet', 'resting', 'restingTeam', 'timeoutsUsed', 'timeoutLog',
      'pausedDurationMs', 'pauseStartedAt', 'matchStarted', 'matchStartedAt',
      'matchFinishedAt', 'activeMatch', 'serveAdvantage', 'rallies',
      'scheduledMatches', 'activeFixtureKey', 'selectedFixtureKey'
    ];
  elsif actor_role = 'publicador' then
    allowed_keys := array['posts'];
  else
    raise exception 'Acesso não autorizado para atualizar o torneio.'
      using errcode = '42501';
  end if;

  for changed_key in
    select key
    from jsonb_object_keys(coalesce(old.data, '{}'::jsonb) || coalesce(new.data, '{}'::jsonb)) as keys(key)
    where old.data -> key is distinct from new.data -> key
  loop
    if not (changed_key = any(allowed_keys)) then
      raise exception 'Seu perfil não pode alterar o campo %.', changed_key
        using errcode = '42501';
    end if;
  end loop;

  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists guard_tournament_state_update on public.tournament_state;
create trigger guard_tournament_state_update
  before update on public.tournament_state
  for each row execute procedure public.guard_tournament_state_update();

create table if not exists public.admin_state (
  id text primary key check (id = 'current'),
  data jsonb not null default '{}'::jsonb,
  updated_at timestamptz not null default now()
);

insert into public.admin_state (id, data)
values ('current', '{}'::jsonb)
on conflict (id) do nothing;

alter table public.admin_state enable row level security;
revoke all on public.admin_state from anon, authenticated;
grant select, update (data) on public.admin_state to authenticated;

drop policy if exists "Tournament staff can read private state" on public.admin_state;
create policy "Tournament staff can read private state"
  on public.admin_state for select to authenticated
  using ((select public.current_profile_role()) in ('admin', 'mesario', 'organizador'));

drop policy if exists "Tournament staff can update private state" on public.admin_state;
create policy "Tournament staff can update private state"
  on public.admin_state for update to authenticated
  using ((select public.current_profile_role()) in ('admin', 'mesario', 'organizador'))
  with check ((select public.current_profile_role()) in ('admin', 'mesario', 'organizador'));

create or replace function public.guard_admin_state_update()
returns trigger
language plpgsql
security invoker
set search_path = public
as $$
begin
  if public.current_profile_role() not in ('admin', 'mesario', 'organizador') then
    raise exception 'Acesso não autorizado à súmula privada.'
      using errcode = '42501';
  end if;
  new.updated_at := now();
  return new;
end;
$$;

drop trigger if exists guard_admin_state_update on public.admin_state;
create trigger guard_admin_state_update
  before update on public.admin_state
  for each row execute procedure public.guard_admin_state_update();

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('tournament-media', 'tournament-media', true, 10485760, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do update
set public = excluded.public,
    file_size_limit = excluded.file_size_limit,
    allowed_mime_types = excluded.allowed_mime_types;

drop policy if exists "Tournament photos are public to read" on storage.objects;
create policy "Tournament photos are public to read"
  on storage.objects for select to anon, authenticated
  using (bucket_id = 'tournament-media');

drop policy if exists "Authorized publishers can upload tournament photos" on storage.objects;
create policy "Authorized publishers can upload tournament photos"
  on storage.objects for insert to authenticated
  with check (
    bucket_id = 'tournament-media'
    and (select public.current_profile_role()) in ('admin', 'publicador')
  );

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'tournament_state'
    ) then
      execute 'alter publication supabase_realtime add table public.tournament_state';
    end if;
    if not exists (
      select 1
      from pg_publication_tables
      where pubname = 'supabase_realtime'
        and schemaname = 'public'
        and tablename = 'admin_state'
    ) then
      execute 'alter publication supabase_realtime add table public.admin_state';
    end if;
  end if;
end;
$$;
