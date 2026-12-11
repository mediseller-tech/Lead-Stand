-- Structural guarantees: constraint naming standard, function hardening, privilege matrix, realtime exposure.
\set ON_ERROR_STOP on

-- ---- every constraint is explicitly named: const_<table>_<col|purpose>_<PK|FK|UQ|CK> -------------
select tests.ok(
  not exists (
    select 1
      from pg_constraint c
      join pg_class t on t.oid = c.conrelid
      join pg_namespace n on n.oid = t.relnamespace
     where n.nspname = 'public' and c.contype in ('p', 'f', 'u', 'c', 'x')
       and c.conname !~ '^const_[a-z0-9_]+_(PK|FK|UQ|CK)$'),
  'all public constraints follow const_<table>_<col>_<PK|FK|UQ|CK>');

select tests.ok(
  not exists (
    select 1
      from pg_constraint c
      join pg_class t on t.oid = c.conrelid
      join pg_namespace n on n.oid = t.relnamespace
     where n.nspname = 'public'
       and not ((c.contype = 'p' and c.conname ~ '_PK$') or (c.contype = 'f' and c.conname ~ '_FK$')
             or (c.contype = 'u' and c.conname ~ '_UQ$') or (c.contype = 'c' and c.conname ~ '_CK$'))),
  'constraint type suffix matches the real constraint type');

select tests.ok(
  not exists (
    select 1
      from pg_constraint c
      join pg_class t on t.oid = c.conrelid
      join pg_namespace n on n.oid = t.relnamespace
     where n.nspname = 'public' and c.conname !~ ('^const_' || t.relname || '_')),
  'constraint names start with their own table name');

-- ---- row level security is ON for every public table -------------------------------------------
select tests.ok(
  not exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
     where n.nspname = 'public' and c.relkind = 'r' and not c.relrowsecurity),
  'RLS enabled on every public table');

-- ---- functions: fixed search_path everywhere, definers never run with a mutable path -------------
select tests.ok(
  not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public'
       and not exists (select 1 from unnest(coalesce(p.proconfig, '{}'::text[])) cfg where cfg = 'search_path=""')),
  'every public function pins search_path to empty (no search_path hijack)');

-- ---- privilege matrix: tables ---------------------------------------------------------------------
select tests.ok(not has_table_privilege('anon', t, p), 'anon has no ' || p || ' on ' || t)
  from unnest(array['public.live_leads','public.live_lead_private','public.profiles','public.audit_log',
                    'public.uploads','public.broadcast_records','public.broadcast_record_pii']) t,
       unnest(array['select','insert','update','delete']) p;

select tests.ok(not has_table_privilege('authenticated', t, 'select'), 'authenticated cannot select ' || t)
  from unnest(array['public.live_lead_private','public.broadcast_record_pii']) t;
select tests.ok(not has_table_privilege('authenticated', t, p), 'authenticated has no ' || p || ' on ' || t)
  from unnest(array['public.live_leads','public.profiles','public.audit_log']) t,
       unnest(array['insert','update','delete']) p;
select tests.ok(not has_table_privilege('authenticated', 'public.live_lead_private', p), 'authenticated has no ' || p || ' on live_lead_private')
  from unnest(array['insert','update','delete','truncate','references','trigger']) p;
select tests.ok(not has_any_column_privilege('authenticated', 'public.live_lead_private', 'select'), 'no column-level select either on live_lead_private');
select tests.ok(not has_any_column_privilege('authenticated', 'public.broadcast_record_pii', 'select'), 'no column-level select either on broadcast_record_pii');
select tests.ok(not has_table_privilege('authenticated', t, 'truncate'), 'authenticated cannot truncate ' || t)
  from unnest(array['public.live_leads','public.audit_log','public.profiles','public.broadcast_records','public.uploads']) t;

-- ---- privilege matrix: functions --------------------------------------------------------------------
select tests.ok(not has_function_privilege('anon', f, 'execute'), 'anon cannot execute ' || f)
  from unnest(array[
    'public.ingest_live_leads(jsonb)', 'public.search_live_leads_by_phone(text,integer)',
    'public.reveal_live_lead_contact(uuid)', 'public.write_audit(text,text,text,jsonb)',
    'public.admin_set_user_access(uuid,text,boolean,text[],text[],integer,integer)',
    'public.is_admin()', 'public.has_module(text)', 'public.visible_lead_types()',
    'public.handle_new_user()']) f;

select tests.ok(not has_function_privilege('authenticated', f, 'execute'), 'authenticated cannot execute ' || f)
  from unnest(array['public.ingest_live_leads(jsonb)', 'public.write_audit(text,text,text,jsonb)', 'public.handle_new_user()']) f;
select tests.ok(has_function_privilege('authenticated', f, 'execute'), 'authenticated can execute ' || f)
  from unnest(array['public.search_live_leads_by_phone(text,integer)', 'public.reveal_live_lead_contact(uuid)',
                    'public.admin_set_user_access(uuid,text,boolean,text[],text[],integer,integer)']) f;
select tests.ok(has_function_privilege('service_role', 'public.ingest_live_leads(jsonb)', 'execute'), 'service_role can execute ingest');
select tests.ok(not has_function_privilege('service_role', 'public.write_audit(text,text,text,jsonb)', 'execute'), 'service_role cannot forge audit rows');

-- ---- realtime: ONLY the redacted lead table is published ----------------------------------------------
select tests.ok(
  (select array_agg(schemaname || '.' || tablename order by tablename) from pg_publication_tables where pubname = 'supabase_realtime')
    = array['public.live_leads'],
  'supabase_realtime publishes exactly public.live_leads (no private/PII/audit/profile tables)');

-- ---- indexes the access paths rely on ------------------------------------------------------------------
select tests.ok(exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'idx_live_leads_type_received'), 'per-tab feed index exists');
select tests.ok(exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'idx_live_lead_private_mobile_last10'), 'phone last-10 index exists');
select tests.ok(exists (select 1 from pg_indexes where schemaname = 'public' and indexname = 'idx_audit_log_actor_action_time'), 'quota-count index exists');

-- ---- migrations are re-runnable (idempotent) -------------------------------------------------------------
-- (executed by run.sh as a second pass; see 90_rerun check in run.sh)
