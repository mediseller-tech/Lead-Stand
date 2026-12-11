-- =====================================================================
-- Lead-Stand | Migration 0400 | Live Leads (B2B portal inquiries)
--
-- Data split (this is the anti-theft design):
--   public.live_leads         -> everything a sales user may see. NO phone number, free-text fields are
--                                redacted. Published to Supabase Realtime. RLS: module + lead_type scope.
--   public.live_lead_private  -> mobile number, original (unredacted) message, full source payload,
--                                raw_json / extra_json. NO API role has any privilege on it.
--
-- Access paths for the number (all audited, quota-limited, scope-checked):
--   search_live_leads_by_phone(q)   find leads by a FULLY KNOWN number (>= 8 digits, exact match)
--   reveal_live_lead_contact(id)    returns the dial number for one lead (click-to-call / WhatsApp)
-- Writes: only ingest_live_leads(jsonb) (service_role). Idempotent upsert on lead_id.
--
-- Ingest JSON contract = the Master Sheet's 33 headers, snake_cased:
--   lead_id, source, lead_type, date, time, name, mobile, country, email, company, product,
--   medicine_name, city, state, message, query_id, raw_json, assigned_shift, quantity, extra_json,
--   automation_status, automation_timestamp, automation_notes, call_status, call_timestamp,
--   whatsapp_status, whatsapp_timestamp, email_status, email_timestamp, master_created_at,
--   imported_at (alias: improted_at), source_sheet, source_row
-- =====================================================================

create table if not exists public.live_leads (
  id                uuid        not null default gen_random_uuid(),
  lead_id           text        not null,
  source            text        not null default 'IndiaMart',
  lead_type         text        not null,
  date_raw          text,
  time_raw          text,
  inquiry_at        timestamptz,
  name              text,
  country           text,
  email             text,
  company           text,
  product           text,
  medicine_name     text,
  city              text,
  state             text,
  message           text,
  query_id          text,
  assigned_shift    text,
  quantity          text,
  phone_last4       text,
  automation_status text,
  automation_at     timestamptz,
  automation_notes  text,
  call_status       text,
  call_at           timestamptz,
  whatsapp_status   text,
  whatsapp_at       timestamptz,
  email_status      text,
  email_at          timestamptz,
  master_created_at timestamptz,
  imported_at       timestamptz,
  source_sheet      text,
  source_row        integer,
  received_at       timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  -- concat_ws() is only STABLE, so build the haystack with || (IMMUTABLE) as generated columns require
  search_text       text generated always as (
    lower(
      coalesce(name, '')          || ' ' || coalesce(company, '') || ' ' ||
      coalesce(product, '')       || ' ' || coalesce(medicine_name, '') || ' ' ||
      coalesce(city, '')          || ' ' || coalesce(state, '') || ' ' ||
      coalesce(country, '')       || ' ' || coalesce(email, '')
    )
  ) stored,
  constraint "const_live_leads_id_PK"          primary key (id),
  constraint "const_live_leads_lead_id_UQ"     unique (lead_id),
  constraint "const_live_leads_lead_id_CK"     check (length(btrim(lead_id)) > 0),
  constraint "const_live_leads_source_CK"      check (length(btrim(source)) > 0),
  constraint "const_live_leads_lead_type_CK"   check (lead_type in ('Domestic', 'International')),
  constraint "const_live_leads_phone_last4_CK" check (phone_last4 is null or phone_last4 ~ '^\d{1,4}$')
);

comment on table public.live_leads is
  'Live B2B inquiries (IndiaMart, ExportersIndia, TradeIndia...). Sales-visible columns only: no phone number, free text redacted.';
comment on column public.live_leads.lead_id is 'Portal-prefixed unique id, e.g. INDIAMART_3149898922. Idempotency key for ingestion.';
comment on column public.live_leads.received_at is 'Insert time in this system. The feed is ordered by this, not by portal date/time.';
comment on column public.live_leads.inquiry_at is 'Best-effort parse of portal date+time (Asia/Kolkata). May be NULL.';
comment on column public.live_leads.phone_last4 is 'Last 4 digits of the number, a verification hint for sales. Never the full number.';
comment on column public.live_leads.search_text is 'Generated lowercase haystack for trigram search (name, company, product, medicine, place, email).';

-- Feed (all) and per-tab feeds, newest first; keyset-pagination friendly.
create index if not exists idx_live_leads_received
  on public.live_leads (received_at desc, id desc);
create index if not exists idx_live_leads_type_received
  on public.live_leads (lead_type, received_at desc, id desc);
create index if not exists idx_live_leads_search_trgm
  on public.live_leads using gin (search_text extensions.gin_trgm_ops);

drop trigger if exists trg_live_leads_touch_updated_at on public.live_leads;
create trigger trg_live_leads_touch_updated_at
  before update on public.live_leads
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- Private side table. RLS on + zero policies + zero grants = unreachable from the API.
-- ---------------------------------------------------------------------
create table if not exists public.live_lead_private (
  live_lead_id   uuid        not null,
  mobile_raw     text,
  mobile_norm    text,
  message_raw    text,
  raw_json       jsonb,
  extra_json     jsonb,
  source_payload jsonb       not null default '{}'::jsonb,
  created_at     timestamptz not null default now(),
  updated_at     timestamptz not null default now(),
  constraint "const_live_lead_private_live_lead_id_PK"     primary key (live_lead_id),
  constraint "const_live_lead_private_live_lead_id_FK"     foreign key (live_lead_id)
    references public.live_leads (id) on delete cascade,
  constraint "const_live_lead_private_mobile_norm_CK"      check (mobile_norm is null or mobile_norm ~ '^\d+$'),
  constraint "const_live_lead_private_source_payload_CK"   check (jsonb_typeof(source_payload) = 'object')
);

comment on table public.live_lead_private is
  'Sensitive half of a live lead: number, original message, full ingest payload. Reachable only via SECURITY DEFINER functions.';

create index if not exists idx_live_lead_private_mobile_norm
  on public.live_lead_private (mobile_norm);
create index if not exists idx_live_lead_private_mobile_last10
  on public.live_lead_private (right(mobile_norm, 10));

drop trigger if exists trg_live_lead_private_touch_updated_at on public.live_lead_private;
create trigger trg_live_lead_private_touch_updated_at
  before update on public.live_lead_private
  for each row execute function public.touch_updated_at();

-- ---------------------------------------------------------------------
-- RLS + privileges
-- ---------------------------------------------------------------------
alter table public.live_leads        enable row level security;
alter table public.live_lead_private enable row level security;

revoke all on public.live_leads        from anon, authenticated;
revoke all on public.live_lead_private from anon, authenticated;
grant select on public.live_leads to authenticated;

drop policy if exists "live_leads_select_by_access" on public.live_leads;
create policy "live_leads_select_by_access"
  on public.live_leads
  for select
  to authenticated
  using (
    (select public.has_module('live_leads'))
    and lead_type = any (((select public.visible_lead_types()))::text[])   -- cast = array semantics + cached initplan
  );

-- ---------------------------------------------------------------------
-- Realtime: only the redacted table is published (RLS applies to subscribers).
-- ---------------------------------------------------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (
       select 1 from pg_publication_tables
        where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'live_leads')
  then
    alter publication supabase_realtime add table public.live_leads;
  end if;
end
$$;

-- ---------------------------------------------------------------------
-- ingest_live_leads(p_rows jsonb) -> jsonb   [service_role only]
-- Accepts a JSON array (max 1000) of lead objects. Per-row failures are collected, good rows still commit.
-- Upsert on lead_id: later calls only FILL IN / UPDATE non-null values (status columns progress over time);
-- identity columns (lead_type, source) never change after first insert.
-- Returns {received, inserted, updated, failed, errors:[{lead_id,error}]}
-- ---------------------------------------------------------------------
create or replace function public.ingest_live_leads(p_rows jsonb)
returns jsonb
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  r            jsonb;
  v_lead_id    text;
  v_type       text;
  v_mobile     text;
  v_norm       text;
  v_id         uuid;
  v_inserted   boolean;
  n_in         integer := 0;
  n_up         integer := 0;
  v_errors     jsonb   := '[]'::jsonb;
  v_received   integer;
begin
  if p_rows is null or jsonb_typeof(p_rows) <> 'array' then
    raise exception 'p_rows must be a JSON array of lead objects' using errcode = '22023';
  end if;
  v_received := jsonb_array_length(p_rows);
  if v_received > 1000 then
    raise exception 'Max 1000 rows per call (got %)', v_received using errcode = '22023';
  end if;

  for r in select value from jsonb_array_elements(p_rows)
  loop
    begin
      if jsonb_typeof(r) <> 'object' then
        raise exception 'row is not a JSON object';
      end if;

      v_lead_id := nullif(btrim(coalesce(r ->> 'lead_id', '')), '');
      if v_lead_id is null then
        raise exception 'lead_id is required';
      end if;

      v_type := case lower(btrim(coalesce(r ->> 'lead_type', '')))
                  when 'domestic'      then 'Domestic'
                  when 'international' then 'International'
                  else null
                end;
      if v_type is null then
        raise exception 'lead_type must be Domestic or International';
      end if;

      v_mobile := nullif(btrim(coalesce(r ->> 'mobile', '')), '');
      v_norm   := public.normalize_phone(v_mobile, case when v_type = 'Domestic' then '91' end);

      insert into public.live_leads as l (
        lead_id, source, lead_type, date_raw, time_raw, inquiry_at,
        name, country, email, company, product, medicine_name, city, state, message,
        query_id, assigned_shift, quantity, phone_last4,
        automation_status, automation_at, automation_notes,
        call_status, call_at, whatsapp_status, whatsapp_at, email_status, email_at,
        master_created_at, imported_at, source_sheet, source_row)
      values (
        v_lead_id,
        coalesce(nullif(btrim(coalesce(r ->> 'source', '')), ''), 'IndiaMart'),
        v_type,
        nullif(btrim(coalesce(r ->> 'date', '')), ''),
        nullif(btrim(coalesce(r ->> 'time', '')), ''),
        public.parse_inquiry_at(r ->> 'date', r ->> 'time'),
        public.redact_phones(nullif(btrim(coalesce(r ->> 'name', '')), '')),
        nullif(btrim(coalesce(r ->> 'country', '')), ''),
        nullif(btrim(coalesce(r ->> 'email', '')), ''),
        public.redact_phones(nullif(btrim(coalesce(r ->> 'company', '')), '')),
        public.redact_phones(nullif(btrim(coalesce(r ->> 'product', '')), '')),
        public.redact_phones(nullif(btrim(coalesce(r ->> 'medicine_name', '')), '')),
        nullif(btrim(coalesce(r ->> 'city', '')), ''),
        nullif(btrim(coalesce(r ->> 'state', '')), ''),
        public.redact_phones(nullif(btrim(coalesce(r ->> 'message', '')), '')),
        nullif(btrim(coalesce(r ->> 'query_id', '')), ''),
        nullif(btrim(coalesce(r ->> 'assigned_shift', '')), ''),
        public.redact_phones(nullif(btrim(coalesce(r ->> 'quantity', '')), '')),
        case when v_norm is not null then right(v_norm, 4) end,
        nullif(btrim(coalesce(r ->> 'automation_status', '')), ''),
        public.try_parse_timestamptz(r ->> 'automation_timestamp'),
        nullif(btrim(coalesce(r ->> 'automation_notes', '')), ''),
        nullif(btrim(coalesce(r ->> 'call_status', '')), ''),
        public.try_parse_timestamptz(r ->> 'call_timestamp'),
        nullif(btrim(coalesce(r ->> 'whatsapp_status', '')), ''),
        public.try_parse_timestamptz(r ->> 'whatsapp_timestamp'),
        nullif(btrim(coalesce(r ->> 'email_status', '')), ''),
        public.try_parse_timestamptz(r ->> 'email_timestamp'),
        public.try_parse_timestamptz(r ->> 'master_created_at'),
        public.try_parse_timestamptz(coalesce(r ->> 'imported_at', r ->> 'improted_at')),
        nullif(btrim(coalesce(r ->> 'source_sheet', '')), ''),
        case when (r ->> 'source_row') ~ '^\d{1,9}$' then (r ->> 'source_row')::integer end
      )
      on conflict (lead_id) do update set
        date_raw          = coalesce(excluded.date_raw,          l.date_raw),
        time_raw          = coalesce(excluded.time_raw,          l.time_raw),
        inquiry_at        = coalesce(excluded.inquiry_at,        l.inquiry_at),
        name              = coalesce(excluded.name,              l.name),
        country           = coalesce(excluded.country,           l.country),
        email             = coalesce(excluded.email,             l.email),
        company           = coalesce(excluded.company,           l.company),
        product           = coalesce(excluded.product,           l.product),
        medicine_name     = coalesce(excluded.medicine_name,     l.medicine_name),
        city              = coalesce(excluded.city,              l.city),
        state             = coalesce(excluded.state,             l.state),
        message           = coalesce(excluded.message,           l.message),
        query_id          = coalesce(excluded.query_id,          l.query_id),
        assigned_shift    = coalesce(excluded.assigned_shift,    l.assigned_shift),
        quantity          = coalesce(excluded.quantity,          l.quantity),
        phone_last4       = coalesce(excluded.phone_last4,       l.phone_last4),
        automation_status = coalesce(excluded.automation_status, l.automation_status),
        automation_at     = coalesce(excluded.automation_at,     l.automation_at),
        automation_notes  = coalesce(excluded.automation_notes,  l.automation_notes),
        call_status       = coalesce(excluded.call_status,       l.call_status),
        call_at           = coalesce(excluded.call_at,           l.call_at),
        whatsapp_status   = coalesce(excluded.whatsapp_status,   l.whatsapp_status),
        whatsapp_at       = coalesce(excluded.whatsapp_at,       l.whatsapp_at),
        email_status      = coalesce(excluded.email_status,      l.email_status),
        email_at          = coalesce(excluded.email_at,          l.email_at),
        master_created_at = coalesce(excluded.master_created_at, l.master_created_at),
        imported_at       = coalesce(excluded.imported_at,       l.imported_at),
        source_sheet      = coalesce(excluded.source_sheet,      l.source_sheet),
        source_row        = coalesce(excluded.source_row,        l.source_row)
      returning l.id, (l.xmax = 0) into v_id, v_inserted;

      insert into public.live_lead_private as p (
        live_lead_id, mobile_raw, mobile_norm, message_raw, raw_json, extra_json, source_payload)
      values (
        v_id,
        v_mobile,
        v_norm,
        nullif(btrim(coalesce(r ->> 'message', '')), ''),
        case when jsonb_typeof(r -> 'raw_json')   in ('object', 'array') then r -> 'raw_json'   end,
        case when jsonb_typeof(r -> 'extra_json') in ('object', 'array') then r -> 'extra_json' end,
        r
      )
      on conflict (live_lead_id) do update set
        mobile_raw     = coalesce(excluded.mobile_raw,     p.mobile_raw),
        mobile_norm    = coalesce(excluded.mobile_norm,    p.mobile_norm),
        message_raw    = coalesce(excluded.message_raw,    p.message_raw),
        raw_json       = coalesce(excluded.raw_json,       p.raw_json),
        extra_json     = coalesce(excluded.extra_json,     p.extra_json),
        source_payload = p.source_payload || excluded.source_payload;

      if v_inserted then n_in := n_in + 1; else n_up := n_up + 1; end if;
    exception when others then
      v_errors := v_errors || jsonb_build_array(
        jsonb_build_object('lead_id', r ->> 'lead_id', 'error', sqlerrm));
    end;
  end loop;

  perform public.write_audit(
    'live_leads.ingested', 'live_leads', null,
    jsonb_build_object('received', v_received, 'inserted', n_in, 'updated', n_up,
                       'failed', jsonb_array_length(v_errors)));

  return jsonb_build_object(
    'received', v_received, 'inserted', n_in, 'updated', n_up,
    'failed', jsonb_array_length(v_errors), 'errors', v_errors);
end
$$;

comment on function public.ingest_live_leads(jsonb) is
  'service_role only. Idempotent batch upsert (<=1000 rows) of live leads; splits public/private data and redacts phone numbers in free text.';

-- ---------------------------------------------------------------------
-- search_live_leads_by_phone(q): the verification flow ("customer wrote to us - which lead is this?")
-- * needs a (nearly) complete number: >= 8 digits, EXACT match (no prefix/contains = no digit-by-digit oracle)
-- * numbers with >= 10 digits also match on their last 10 digits (country-code differences)
-- * respects module + lead_type scope, per-user hourly quota, audited without the full number
-- ---------------------------------------------------------------------
create or replace function public.search_live_leads_by_phone(p_query text, p_limit integer default 50)
returns setof public.live_leads
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_digits text := regexp_replace(coalesce(p_query, ''), '\D', '', 'g');
  v_actor  uuid := (select auth.uid());
  v_quota  integer;
  v_used   integer;
  v_n      integer;
begin
  if not public.has_module('live_leads') then
    raise exception 'Not authorized' using errcode = '42501';
  end if;
  if length(v_digits) < 8 then
    raise exception 'Enter the full mobile number (at least 8 digits)' using errcode = '22023';
  end if;
  p_limit := least(greatest(coalesce(p_limit, 50), 1), 100);

  if not public.is_admin() then
    perform pg_advisory_xact_lock(hashtextextended('phone_search:' || v_actor::text, 0));
    select search_quota_per_hour into v_quota from public.profiles where id = v_actor;
    select count(*) into v_used
      from public.audit_log
     where actor_id = v_actor and action = 'live_lead.phone_search'
       and occurred_at > now() - interval '1 hour';
    if v_used >= coalesce(v_quota, 0) then
      raise exception 'Hourly search limit reached. Try again later.' using errcode = '54000';
    end if;
  end if;

  return query
    select l.*
      from public.live_leads l
      join public.live_lead_private p on p.live_lead_id = l.id
     where l.lead_type = any (public.visible_lead_types())
       and (p.mobile_norm = v_digits
            or (length(v_digits) >= 10 and right(p.mobile_norm, 10) = right(v_digits, 10)))
     order by l.received_at desc, l.id desc
     limit p_limit;

  get diagnostics v_n = row_count;
  perform public.write_audit(
    'live_lead.phone_search', 'live_leads', null,
    jsonb_build_object('digits', length(v_digits), 'last4', right(v_digits, 4), 'results', v_n));
end
$$;

comment on function public.search_live_leads_by_phone(text, integer) is
  'Exact phone lookup (>= 8 digits) returning redacted lead rows. Quota-limited and audited.';

-- ---------------------------------------------------------------------
-- reveal_live_lead_contact(id): returns the dial number (digits, with country code) for ONE lead.
-- Scope-checked, per-user hourly quota (admins exempt), always audited.
-- ---------------------------------------------------------------------
create or replace function public.reveal_live_lead_contact(p_live_lead_id uuid)
returns text
language plpgsql
volatile
security definer
set search_path = ''
as $$
declare
  v_actor  uuid := (select auth.uid());
  v_type   text;
  v_ref    text;
  v_norm   text;
  v_quota  integer;
  v_used   integer;
begin
  if not public.has_module('live_leads') then
    raise exception 'Not authorized' using errcode = '42501';
  end if;

  select l.lead_type, l.lead_id into v_type, v_ref
    from public.live_leads l where l.id = p_live_lead_id;
  if v_type is null or not (v_type = any (public.visible_lead_types())) then
    raise exception 'Lead not found' using errcode = 'P0002';
  end if;

  if not public.is_admin() then
    perform pg_advisory_xact_lock(hashtextextended('reveal:' || v_actor::text, 0));
    select reveal_quota_per_hour into v_quota from public.profiles where id = v_actor;
    select count(*) into v_used
      from public.audit_log
     where actor_id = v_actor and action = 'live_lead.contact_revealed'
       and occurred_at > now() - interval '1 hour';
    if v_used >= coalesce(v_quota, 0) then
      raise exception 'Hourly contact-reveal limit reached. Try again later.' using errcode = '54000';
    end if;
  end if;

  select p.mobile_norm into v_norm from public.live_lead_private p where p.live_lead_id = p_live_lead_id;
  if v_norm is null then
    raise exception 'No contact number on file for this lead' using errcode = 'P0002';
  end if;

  perform public.write_audit(
    'live_lead.contact_revealed', 'live_leads', p_live_lead_id::text,
    jsonb_build_object('lead_id', v_ref, 'last4', right(v_norm, 4)));

  return v_norm;
end
$$;

comment on function public.reveal_live_lead_contact(uuid) is
  'Returns the dialable number for one lead. Scope-checked, quota-limited, audited.';

-- ---------------------------------------------------------------------
-- Function privileges
-- ---------------------------------------------------------------------
revoke all on function public.ingest_live_leads(jsonb)                        from public, anon, authenticated;
revoke all on function public.search_live_leads_by_phone(text, integer)       from public, anon, authenticated;
revoke all on function public.reveal_live_lead_contact(uuid)                  from public, anon, authenticated;
grant execute on function public.ingest_live_leads(jsonb)                     to service_role;
grant execute on function public.search_live_leads_by_phone(text, integer)    to authenticated;
grant execute on function public.reveal_live_lead_contact(uuid)               to authenticated;
