-- =====================================================================
-- Lead-Stand | Migration 0100 | Foundation
-- Extensions + pure (side-effect free) helper functions.
-- Safe to run on an empty database; idempotent (CREATE OR REPLACE / IF NOT EXISTS).
-- Constraint naming convention for ALL migrations (always double-quoted, exact case):
--   "const_<table>_<column-or-purpose>_<PK|FK|UQ|CK>"
-- =====================================================================

create schema if not exists extensions;
create extension if not exists pg_trgm with schema extensions;

-- ---------------------------------------------------------------------
-- updated_at maintenance trigger (shared)
-- ---------------------------------------------------------------------
create or replace function public.touch_updated_at()
returns trigger
language plpgsql
set search_path = ''
as $$
begin
  new.updated_at := now();
  return new;
end
$$;

comment on function public.touch_updated_at() is
  'Generic BEFORE UPDATE trigger: stamps updated_at = now().';

-- ---------------------------------------------------------------------
-- normalize_phone: digits-only form used for matching.
--   * strips every non-digit, a trailing ".0" (spreadsheet float artefact) and a leading "00"
--   * when p_default_cc is given: 10-digit national numbers (and 0 + 10 digits) get the country code
-- Returns NULL for empty input.
-- ---------------------------------------------------------------------
create or replace function public.normalize_phone(p_raw text, p_default_cc text default null)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  with d as (
    select regexp_replace(regexp_replace(coalesce(p_raw, ''), '\.0+$', ''), '\D', '', 'g') as digits
  ), s as (
    select case when left(digits, 2) = '00' then substr(digits, 3) else digits end as digits from d
  )
  select case
    when digits = '' then null
    when p_default_cc is not null and length(digits) = 10 then p_default_cc || digits
    when p_default_cc is not null and length(digits) = 11 and left(digits, 1) = '0' then p_default_cc || substr(digits, 2)
    else digits
  end
  from s;
$$;

comment on function public.normalize_phone(text, text) is
  'Digits-only phone normaliser. p_default_cc (e.g. 91) is prepended to 10-digit national numbers.';

-- ---------------------------------------------------------------------
-- redact_phones: hides phone-like digit runs inside free text so that
-- message/quantity/product fields cannot be used to read a lead's number.
-- A run = >= 8 digits, optionally separated by single space / dot / dash.
-- ---------------------------------------------------------------------
create or replace function public.redact_phones(p_text text)
returns text
language sql
immutable
parallel safe
set search_path = ''
as $$
  select case
    when p_text is null then null
    else regexp_replace(p_text, '\+?\d(?:[\s.-]?\d){7,}', '[number hidden]', 'g')
  end;
$$;

comment on function public.redact_phones(text) is
  'Replaces phone-like digit runs (>= 8 digits) with [number hidden]. Originals stay in live_lead_private.source_payload.';

-- ---------------------------------------------------------------------
-- try_parse_timestamptz: ISO-8601 only (never guesses d/m vs m/d). Naive values = Asia/Kolkata.
-- Returns NULL when the text is not a clean ISO timestamp.
-- ---------------------------------------------------------------------
create or replace function public.try_parse_timestamptz(p_text text)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v text := btrim(coalesce(p_text, ''));
begin
  if v = '' then
    return null;
  end if;
  if v !~ '^\d{4}-\d{2}-\d{2}([ T]\d{2}:\d{2}(:\d{2}(\.\d+)?)?)?(Z|[+-]\d{2}(:?\d{2})?)?$' then
    return null;
  end if;
  if v ~ '[ T]\d{2}:\d{2}' and v ~ '(Z|[+-]\d{2}(:?\d{2})?)$' then
    return v::timestamptz;                       -- explicit offset present
  end if;
  return (v::timestamp) at time zone 'Asia/Kolkata';
exception when others then
  return null;
end
$$;

-- ---------------------------------------------------------------------
-- parse_inquiry_at: portal date + time strings -> timestamptz (Asia/Kolkata).
--   date: YYYY-MM-DD | DD/MM/YYYY | DD-MM-YYYY      time: HH24:MI[:SS] | H:MI AM/PM
-- Best effort; NULL when unparseable (ordering uses received_at, never this value).
-- ---------------------------------------------------------------------
create or replace function public.parse_inquiry_at(p_date text, p_time text)
returns timestamptz
language plpgsql
stable
set search_path = ''
as $$
declare
  v_date text := btrim(coalesce(p_date, ''));
  v_time text := btrim(coalesce(p_time, ''));
  d date;
  t time := time '00:00';
begin
  if v_date ~ '^\d{4}-\d{2}-\d{2}$' then
    d := to_date(v_date, 'YYYY-MM-DD');
  elsif v_date ~ '^\d{1,2}[/-]\d{1,2}[/-]\d{4}$' then
    d := to_date(replace(v_date, '-', '/'), 'DD/MM/YYYY');
  else
    return null;
  end if;

  if v_time ~* '^\d{1,2}:\d{2}(:\d{2})?\s*([ap]m)?$' then
    t := v_time::time;
  end if;

  return (d + t) at time zone 'Asia/Kolkata';
exception when others then
  return null;
end
$$;
