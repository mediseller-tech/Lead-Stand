-- =====================================================================
-- Lead-Stand | Migration 0500 | Broadcast data (manual CSV/Excel uploads, ex-LeadHub)
--
--   uploads                 one row per uploaded file (columns kept, duplicate-key columns, sensitive columns)
--   broadcast_records       one row per sheet row; `data` holds ONLY non-sensitive columns
--   broadcast_record_pii    phone / other columns the admin marked "sensitive" at upload time.
--                           NO API privilege; used only by (future) SECURITY DEFINER lookup functions.
--
-- Access: users with module 'broadcast' can READ uploads + records. Only admins write.
-- The bulk-import RPC that fills the PII table atomically ships in Phase 3.
-- =====================================================================

create table if not exists public.uploads (
  id                  uuid        not null default gen_random_uuid(),
  filename            text        not null,
  columns             text[]      not null default '{}'::text[],
  sensitive_columns   text[]      not null default '{}'::text[],
  unique_key_columns  text[]      not null default '{}'::text[],
  row_count           integer     not null default 0,
  created_by          uuid,
  created_at          timestamptz not null default now(),
  constraint "const_uploads_id_PK"                 primary key (id),
  constraint "const_uploads_created_by_FK"         foreign key (created_by) references auth.users (id) on delete set null,
  constraint "const_uploads_filename_CK"           check (length(btrim(filename)) > 0),
  constraint "const_uploads_row_count_CK"          check (row_count >= 0),
  constraint "const_uploads_sensitive_columns_CK"  check (sensitive_columns <@ columns)
);

comment on table public.uploads is 'Broadcast upload history: which file, which columns were kept, which were marked sensitive.';

create index if not exists idx_uploads_created_by on public.uploads (created_by);
create index if not exists idx_uploads_created_at on public.uploads (created_at desc);

create table if not exists public.broadcast_records (
  id          uuid        not null default gen_random_uuid(),
  upload_id   uuid        not null,
  data        jsonb       not null,
  search_text text        not null default '',
  unique_key  text,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint "const_broadcast_records_id_PK"          primary key (id),
  constraint "const_broadcast_records_upload_id_FK"   foreign key (upload_id) references public.uploads (id) on delete cascade,
  constraint "const_broadcast_records_unique_key_UQ"  unique (unique_key),
  constraint "const_broadcast_records_data_CK"        check (jsonb_typeof(data) = 'object')
);

comment on table public.broadcast_records is
  'Uploaded broadcast rows (non-sensitive columns only). unique_key (optional) lets a later upload update instead of duplicate.';

create index if not exists idx_broadcast_records_upload on public.broadcast_records (upload_id);
create index if not exists idx_broadcast_records_created on public.broadcast_records (created_at desc, id desc);
create index if not exists idx_broadcast_records_search_trgm
  on public.broadcast_records using gin (search_text extensions.gin_trgm_ops);

drop trigger if exists trg_broadcast_records_touch_updated_at on public.broadcast_records;
create trigger trg_broadcast_records_touch_updated_at
  before update on public.broadcast_records
  for each row execute function public.touch_updated_at();

create table if not exists public.broadcast_record_pii (
  record_id   uuid        not null,
  phone_norm  text,
  data        jsonb       not null default '{}'::jsonb,
  created_at  timestamptz not null default now(),
  constraint "const_broadcast_record_pii_record_id_PK"   primary key (record_id),
  constraint "const_broadcast_record_pii_record_id_FK"   foreign key (record_id) references public.broadcast_records (id) on delete cascade,
  constraint "const_broadcast_record_pii_phone_norm_CK"  check (phone_norm is null or phone_norm ~ '^\d+$'),
  constraint "const_broadcast_record_pii_data_CK"        check (jsonb_typeof(data) = 'object')
);

comment on table public.broadcast_record_pii is
  'Sensitive broadcast columns (phone etc.). Unreachable from the API; read only via SECURITY DEFINER functions.';

create index if not exists idx_broadcast_record_pii_phone_norm on public.broadcast_record_pii (phone_norm);
create index if not exists idx_broadcast_record_pii_phone_last10 on public.broadcast_record_pii (right(phone_norm, 10));

-- ---------------------------------------------------------------------
-- RLS + privileges
-- ---------------------------------------------------------------------
alter table public.uploads              enable row level security;
alter table public.broadcast_records    enable row level security;
alter table public.broadcast_record_pii enable row level security;

revoke all on public.uploads              from anon, authenticated;
revoke all on public.broadcast_records    from anon, authenticated;
revoke all on public.broadcast_record_pii from anon, authenticated;

grant select                         on public.uploads           to authenticated;
grant insert, update, delete         on public.uploads           to authenticated;
grant select                         on public.broadcast_records to authenticated;
grant insert, update, delete         on public.broadcast_records to authenticated;

-- read: module 'broadcast' (admins always)
drop policy if exists "uploads_select_by_module" on public.uploads;
create policy "uploads_select_by_module"
  on public.uploads for select to authenticated
  using ((select public.has_module('broadcast')));

drop policy if exists "broadcast_records_select_by_module" on public.broadcast_records;
create policy "broadcast_records_select_by_module"
  on public.broadcast_records for select to authenticated
  using ((select public.has_module('broadcast')));

-- write: admins only
drop policy if exists "uploads_insert_admin" on public.uploads;
create policy "uploads_insert_admin"
  on public.uploads for insert to authenticated
  with check ((select public.is_admin()));
drop policy if exists "uploads_update_admin" on public.uploads;
create policy "uploads_update_admin"
  on public.uploads for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
drop policy if exists "uploads_delete_admin" on public.uploads;
create policy "uploads_delete_admin"
  on public.uploads for delete to authenticated
  using ((select public.is_admin()));

drop policy if exists "broadcast_records_insert_admin" on public.broadcast_records;
create policy "broadcast_records_insert_admin"
  on public.broadcast_records for insert to authenticated
  with check ((select public.is_admin()));
drop policy if exists "broadcast_records_update_admin" on public.broadcast_records;
create policy "broadcast_records_update_admin"
  on public.broadcast_records for update to authenticated
  using ((select public.is_admin())) with check ((select public.is_admin()));
drop policy if exists "broadcast_records_delete_admin" on public.broadcast_records;
create policy "broadcast_records_delete_admin"
  on public.broadcast_records for delete to authenticated
  using ((select public.is_admin()));
