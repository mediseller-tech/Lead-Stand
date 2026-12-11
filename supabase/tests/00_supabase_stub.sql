-- =====================================================================
-- LOCAL TEST HARNESS ONLY - never run this against a real Supabase project.
-- Recreates the parts of Supabase that the migrations depend on, in a scratch database:
--   roles anon / authenticated / service_role, auth schema (users, uid()), extensions schema,
--   the supabase_realtime publication, and Supabase's (permissive) default privileges, so that
--   the tests prove our explicit REVOKE/GRANT/RLS work even in the worst-case default setup.
-- Run as a superuser. The migrations themselves are executed as `sb_postgres`
-- (non-superuser, BYPASSRLS, like the `postgres` role on Supabase).
-- =====================================================================

do $$
begin
  if not exists (select 1 from pg_roles where rolname = 'anon')          then create role anon          nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname = 'authenticated') then create role authenticated nologin noinherit; end if;
  if not exists (select 1 from pg_roles where rolname = 'service_role')  then create role service_role  nologin noinherit bypassrls; end if;
  if not exists (select 1 from pg_roles where rolname = 'sb_postgres')   then create role sb_postgres   nosuperuser createrole createdb bypassrls login; end if;
end
$$;

select format('grant create on database %I to sb_postgres', current_database()) \gexec

create schema if not exists extensions;
create schema if not exists auth;
create schema if not exists tests;

grant usage on schema public, extensions, auth, tests to anon, authenticated, service_role;
grant usage, create on schema public, extensions to sb_postgres;
grant usage on schema auth, tests to sb_postgres;

create table if not exists auth.users (
  id                 uuid        primary key,
  email              text,
  raw_user_meta_data jsonb       not null default '{}'::jsonb,
  created_at         timestamptz not null default now()
);
grant all on auth.users to sb_postgres;

create or replace function auth.uid()
returns uuid
language sql
stable
as $$
  select coalesce(
    nullif(current_setting('request.jwt.claim.sub', true), ''),
    (nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'sub')
  )::uuid
$$;

do $$
begin
  if not exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    create publication supabase_realtime;
  end if;
end
$$;
alter publication supabase_realtime owner to sb_postgres;   -- on Supabase the publication is owned by `postgres`

-- Supabase default privileges (permissive!): everything created by sb_postgres in public is
-- granted to the API roles. The migrations must REVOKE what is not meant to be reachable.
alter default privileges for role sb_postgres in schema public grant all on tables    to anon, authenticated, service_role;
alter default privileges for role sb_postgres in schema public grant all on sequences to anon, authenticated, service_role;
alter default privileges for role sb_postgres in schema public grant all on functions to anon, authenticated, service_role;

-- Test helpers ------------------------------------------------------
create or replace function tests.login(p_uid uuid, p_role text default 'authenticated')
returns void
language plpgsql
as $$
begin
  perform set_config('request.jwt.claims',
                     json_build_object('sub', p_uid, 'role', p_role)::text, true);
  perform set_config('request.jwt.claim.sub', coalesce(p_uid::text, ''), true);
  execute format('set local role %I', p_role);
end
$$;

create or replace function tests.logout()
returns void
language plpgsql
as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  perform set_config('request.jwt.claim.sub', '', true);
end
$$;

create or replace function tests.ok(p_cond boolean, p_msg text)
returns void
language plpgsql
as $$
begin
  if p_cond is not true then
    raise exception 'ASSERT FAILED: %', p_msg;
  end if;
  raise notice 'ok - %', p_msg;
end
$$;

-- Runs p_sql and demands it fails with SQLSTATE p_state.
create or replace function tests.raises(p_sql text, p_state text, p_msg text)
returns void
language plpgsql
as $$
begin
  begin
    execute p_sql;
  exception when others then
    if sqlstate = p_state then
      raise notice 'ok - % (raised %)', p_msg, sqlstate;
      return;
    end if;
    raise exception 'ASSERT FAILED: % -- expected SQLSTATE %, got % (%)', p_msg, p_state, sqlstate, sqlerrm;
  end;
  raise exception 'ASSERT FAILED: % -- expected SQLSTATE % but statement succeeded', p_msg, p_state;
end
$$;

grant execute on all functions in schema tests to public;
