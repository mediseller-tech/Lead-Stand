-- =====================================================================
-- Lead-Stand | Migration 0300 | Append-only audit log
-- Records sensitive actions (phone search, contact reveal, access changes, ingestion).
-- * Written ONLY through public.write_audit() (SECURITY DEFINER, not callable via the API).
-- * Readable by admins only (RLS).
-- * UPDATE / DELETE / TRUNCATE are blocked by trigger, even for the table owner.
-- * actor_id intentionally has NO foreign key: audit history must survive user deletion
--   and an FK "ON DELETE SET NULL" would itself be an UPDATE blocked by the append-only trigger.
-- * Never store full phone numbers here (store length / last4 only).
-- =====================================================================

create table if not exists public.audit_log (
  id           bigint      generated always as identity,
  occurred_at  timestamptz not null default now(),
  actor_id     uuid,
  action       text        not null,
  entity       text,
  entity_id    text,
  detail       jsonb       not null default '{}'::jsonb,
  constraint "const_audit_log_id_PK"           primary key (id),
  constraint "const_audit_log_action_CK"       check (length(btrim(action)) > 0),
  constraint "const_audit_log_detail_CK"       check (jsonb_typeof(detail) = 'object')
);

comment on table public.audit_log is
  'Append-only audit trail. No full phone numbers. actor_id has no FK on purpose (see migration header).';

-- quota look-ups: "how many X did this actor do in the last hour"
create index if not exists idx_audit_log_actor_action_time
  on public.audit_log (actor_id, action, occurred_at desc);
create index if not exists idx_audit_log_time
  on public.audit_log (occurred_at desc);

create or replace function public.audit_log_block_mutation()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  raise exception 'audit_log is append-only (% blocked)', tg_op using errcode = '42501';
end
$$;

drop trigger if exists trg_audit_log_no_update_delete on public.audit_log;
create trigger trg_audit_log_no_update_delete
  before update or delete on public.audit_log
  for each row execute function public.audit_log_block_mutation();

drop trigger if exists trg_audit_log_no_truncate on public.audit_log;
create trigger trg_audit_log_no_truncate
  before truncate on public.audit_log
  for each statement execute function public.audit_log_block_mutation();

alter table public.audit_log enable row level security;

revoke all on public.audit_log from anon, authenticated;
grant select on public.audit_log to authenticated;

drop policy if exists "audit_log_select_admin" on public.audit_log;
create policy "audit_log_select_admin"
  on public.audit_log
  for select
  to authenticated
  using ((select public.is_admin()));

-- Internal writer. Callable only from other SECURITY DEFINER functions (owner context).
create or replace function public.write_audit(
  p_action    text,
  p_entity    text,
  p_entity_id text,
  p_detail    jsonb default '{}'::jsonb
)
returns void
language plpgsql
volatile
security definer
set search_path = ''
as $$
begin
  insert into public.audit_log (actor_id, action, entity, entity_id, detail)
  values ((select auth.uid()), p_action, p_entity, p_entity_id, coalesce(p_detail, '{}'::jsonb));
end
$$;

revoke all on function public.write_audit(text, text, text, jsonb) from public, anon, authenticated, service_role;
