-- Fixtures shared by all later test files (committed, scratch DB only).
-- Users (all created via auth.users -> trigger -> INACTIVE profile, then promoted as needed):
--   a..01 admin                 a..02 sales (all modules, both lead types)
--   a..03 sales Domestic only   a..04 sales left INACTIVE (fresh signup)
--   a..05 sales live_leads only a..06 sales broadcast only
\set ON_ERROR_STOP on

insert into auth.users (id, email) values
  ('a0000000-0000-0000-0000-000000000001', 'admin@test.local'),
  ('a0000000-0000-0000-0000-000000000002', 'sales.all@test.local'),
  ('a0000000-0000-0000-0000-000000000003', 'sales.dom@test.local'),
  ('a0000000-0000-0000-0000-000000000004', 'sales.inactive@test.local'),
  ('a0000000-0000-0000-0000-000000000005', 'sales.live@test.local'),
  ('a0000000-0000-0000-0000-000000000006', 'sales.bcast@test.local');

select tests.ok((select count(*) from public.profiles) = 6, 'signup trigger created 6 profiles');
select tests.ok((select count(*) from public.profiles where is_active) = 0, 'every fresh signup is INACTIVE (deny by default)');
select tests.ok((select count(*) from public.profiles where role = 'sales') = 6, 'every fresh signup is role=sales, never admin');

update public.profiles set role = 'admin', is_active = true where email = 'admin@test.local';
update public.profiles set is_active = true where email = 'sales.all@test.local';
update public.profiles set is_active = true, lead_types = array['Domestic'] where email = 'sales.dom@test.local';
update public.profiles set is_active = true, modules = array['live_leads'] where email = 'sales.live@test.local';
update public.profiles set is_active = true, modules = array['broadcast'] where email = 'sales.bcast@test.local';

-- Live leads through the ONLY write path (service_role -> ingest_live_leads)
select $json$
[
 {"lead_id":"INDIAMART_1001","source":"IndiaMart","lead_type":"Domestic","date":"19/06/2026","time":"6:37 PM",
  "name":"Anil Kumar","mobile":"9911169308","country":"India","email":"anil@example.com","company":"Sub Chemist",
  "product":"Requirement for Liraglutide Injection","medicine_name":"Liraglutide Injection","city":"Delhi","state":"Delhi",
  "message":"Need 100 boxes. Call me on 9911169308 or +91 99111 69308 today","query_id":"1001",
  "quantity":"Quantity: 8303128452 Box","assigned_shift":"Shift 3","automation_status":"PROCESSED",
  "automation_timestamp":"2026-06-19 20:00:06","call_status":"PENDING","raw_json":{"SENDER_MOBILE":"+91-9911169308"}},
 {"lead_id":"INDIAMART_1002","source":"TradeIndia","lead_type":"domestic","date":"2026-06-20","time":"14:05",
  "name":"Sunita","mobile":"919876543210.0","city":"Sonipat","state":"Haryana","message":"Requirement for Terbovate Cream"},
 {"lead_id":"INDIAMART_2001","source":"IndiaMart","lead_type":"International","date":"19/06/2026","time":"8:57 PM",
  "name":"Diaa Sameer","mobile":"49465995573","country":"Germany","email":"diaa@example.com",
  "product":"Requirement for Anavar Oxandrolone 10 Mg","message":"I am interested in Anavar"},
 {"lead_id":"BAD_NO_TYPE","name":"No Type"}
]
$json$::jsonb as payload \gset

begin;
select tests.login(null, 'service_role');
select public.ingest_live_leads(:'payload'::jsonb) as res \gset
select tests.logout();
select tests.ok((:'res'::jsonb ->> 'received')::int = 4, 'ingest: received 4');
select tests.ok((:'res'::jsonb ->> 'inserted')::int = 3, 'ingest: inserted 3 good rows');
select tests.ok((:'res'::jsonb ->> 'failed')::int = 1,   'ingest: 1 bad row reported, good rows still committed');
commit;

-- Broadcast fixtures (as table owner/superuser = what the future import RPC will do)
with up as (
  insert into public.uploads (id, filename, columns, sensitive_columns, unique_key_columns, row_count, created_by)
  values ('b0000000-0000-0000-0000-000000000001', 'campaign_june.xlsx',
          array['Name', 'City', 'Phone'], array['Phone'], array['Phone'], 2,
          'a0000000-0000-0000-0000-000000000001')
  returning id
), rec as (
  insert into public.broadcast_records (upload_id, data, search_text, unique_key)
  select up.id, v.data::jsonb, v.st, v.uk
    from up, (values
      ('{"Name":"Ravi","City":"Pune"}',   'ravi pune',   '919000011111'),
      ('{"Name":"Meena","City":"Jaipur"}', 'meena jaipur', '919000022222')
    ) as v(data, st, uk)
  returning id, unique_key
)
insert into public.broadcast_record_pii (record_id, phone_norm, data)
select id, unique_key, jsonb_build_object('Phone', unique_key) from rec;

select tests.ok((select count(*) from public.broadcast_records) = 2, 'broadcast fixtures loaded');
