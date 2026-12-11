-- =====================================================================
-- Lead-Stand | Migration 0200 | Profiles, roles and access helpers
-- Model: Supabase Auth (email + password, invite-only) + public.profiles.
--   role        : admin | sales
--   is_active   : NEW SIGNUPS ARE INACTIVE until an admin activates them (deny by default)
--   modules     : which tabs/data areas a user may use  (live_leads, broadcast)
--   lead_types  : which Live Lead streams a user may see (Domestic, International)
--   *_quota_per_hour : anti-scraping limits for phone search / contact reveal
-- Users can never change their own access; all changes go through admin_set_user_access().
-- =====================================================================

create table if not exists public.profiles (
  id                       uuid        not null,
  email                    text,
  full_name                text,
  role                     text        not null default 'sales',
  is_active                boolean     not null default false,
  modules                  text[]      not null default array['live_leads', 'broadcast']::text[],
  lead_types               text[]      not null default array['Domestic', 'International']::text[],
  reveal_quota_per_hour    integer     not null default 30,
  search_quota_per_hour    integer     not null default 120,
  created_at               timestamptz not null default now(),
  updated_at               timestamptz not null default now(),
  constraint "const_profiles_id_PK"                    primary key (id),
  constraint "const_profiles_id_FK"                    foreign key (id) references auth.users (id) on delete cascade,
  constraint "const_profiles_role_CK"                  check (role in ('admin', 'sales')),
  constraint "const_profiles_modules_CK"               check (modules <@ array['live_leads', 'broadcast']::text[]),
  constraint "const_profiles_lead_types_CK"            check (lead_types <@ array['Domestic', 'International']::text[]),
  constraint "const_profiles_reveal_quota_per_hour_CK" check (reveal_quota_per_hour between 0 and 1000),
  constraint "const_profiles_search_quota_per_hour_CK" check (search_quota_per_hour between 0 and 5000)
);

comment on table public.profiles is
  'One row per auth user. Holds role + access scope. New rows are inactive (is_active=false) until an admin approves.';
comment on column public.profiles.modules is 'Allowed areas: live_leads, broadcast. Admins implicitly have all.';
comment on column public.profiles.lead_types is 'Allowed Live Lead streams: Domestic, International. Admins implicitly have all.';

create index if not exists idx_profiles_email on public.profiles (lower(email));

drop trigger if exists trg_profiles_touch_updated_at on public.profiles;
create trigger trg_profiles_touch_updated_at
  before update on public.profiles
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- New auth user -> inactive sales profile (never trust signup)
-- ---------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  insert into public.profiles (id, email, full_name)
  values (new.id, new.email, nullif(btrim(coalesce(new.raw_user_meta_data ->> 'full_name', '')), ''))
  on conflict (id) do nothing;
  return new;
end
$$;

-- auth.users is owned by Supabase's auth admin: we may CREATE a trigger on it (TRIGGER privilege)
-- but not DROP one, so create-if-missing keeps this migration re-runnable.
do $$
begin
  if not exists (
    select 1 from pg_trigger
     where tgname = 'on_auth_user_created' and tgrelid = 'auth.users'::regclass and not tgisinternal)
  then
    create trigger on_auth_user_created
      after insert on auth.users
      for each row execute function public.handle_new_user();
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- Access helpers (SECURITY DEFINER so RLS policies can call them without recursion)
-- All return false/empty for anonymous callers and inactive users.
-- ---------------------------------------------------------------------
create or replace function public.is_admin()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active and p.role = 'admin'
  );
$$;

create or replace function public.is_active_staff()
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid()) and p.is_active and p.role in ('admin', 'sales')
  );
$$;

create or replace function public.has_module(p_module text)
returns boolean
language sql
stable
security definer
set search_path = ''
as $$
  select exists (
    select 1 from public.profiles p
    where p.id = (select auth.uid())
      and p.is_active
      and (p.role = 'admin' or p_module = any (p.modules))
  );
$$;

create or replace function public.visible_lead_types()
returns text[]
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce(
    (select case when p.role = 'admin' then array['Domestic', 'International']::text[] else p.lead_types end
       from public.profiles p
      where p.id = (select auth.uid()) and p.is_active),
    array[]::text[]
  );
$$;

-- ---------------------------------------------------------------------
-- Table privileges + RLS
-- ---------------------------------------------------------------------
alter table public.profiles enable row level security;

revoke all on public.profiles from anon, authenticated;
grant select on public.profiles to authenticated;

drop policy if exists "profiles_select_self_or_admin" on public.profiles;
create policy "profiles_select_self_or_admin"
  on public.profiles
  for select
  to authenticated
  using (id = (select auth.uid()) or (select public.is_admin()));

-- ---------------------------------------------------------------------
-- Admin-only access management (the ONLY way to change role/active/scope)
-- ---------------------------------------------------------------------
create or replace function public.admin_set_user_access(
  p_user_id               uuid,
  p_role                  text,
  p_is_active             boolean,
  p_modules               text[],
  p_lead_types            text[],
  p_reveal_quota_per_hour integer default null,
  p_search_quota_per_hour integer default null
)
returns public.profiles
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_row public.profiles;
begin
  if not public.is_admin() then
    raise exception 'Only an active admin can change user access' using errcode = '42501';
  end if;

  if p_user_id = (select auth.uid()) and (p_role <> 'admin' or not coalesce(p_is_active, false)) then
    raise exception 'You cannot remove your own admin access' using errcode = '22023';
  end if;

  update public.profiles
     set role                  = p_role,
         is_active             = p_is_active,
         modules               = coalesce(p_modules, modules),
         lead_types            = coalesce(p_lead_types, lead_types),
         reveal_quota_per_hour = coalesce(p_reveal_quota_per_hour, reveal_quota_per_hour),
         search_quota_per_hour = coalesce(p_search_quota_per_hour, search_quota_per_hour)
   where id = p_user_id
  returning * into v_row;

  if not found then
    raise exception 'User % has no profile', p_user_id using errcode = 'P0002';
  end if;

  perform public.write_audit(
    'user.access_changed', 'profiles', p_user_id::text,
    jsonb_build_object('role', v_row.role, 'is_active', v_row.is_active,
                       'modules', v_row.modules, 'lead_types', v_row.lead_types));
  return v_row;
end
$$;

comment on function public.admin_set_user_access(uuid, text, boolean, text[], text[], integer, integer) is
  'Admin-only. Sets role / active flag / modules / lead types / quotas for a user. Audited.';

-- Function privileges: nothing is callable by default; grant only what is needed.
revoke all on function public.is_admin()                   from public, anon;
revoke all on function public.is_active_staff()            from public, anon;
revoke all on function public.has_module(text)             from public, anon;
revoke all on function public.visible_lead_types()         from public, anon;
grant execute on function public.is_admin()                to authenticated, service_role;
grant execute on function public.is_active_staff()         to authenticated, service_role;
grant execute on function public.has_module(text)          to authenticated, service_role;
grant execute on function public.visible_lead_types()      to authenticated, service_role;

revoke all on function public.admin_set_user_access(uuid, text, boolean, text[], text[], integer, integer)
  from public, anon, authenticated;
grant execute on function public.admin_set_user_access(uuid, text, boolean, text[], text[], integer, integer)
  to authenticated;

revoke all on function public.handle_new_user() from public, anon, authenticated;
