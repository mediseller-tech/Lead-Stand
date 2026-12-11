-- Ingestion contract: idempotency, partial failure, batch limits, who may call it.
\set ON_ERROR_STOP on

-- normalisation / classification of the fixture rows
select tests.ok((select lead_type from public.live_leads where lead_id = 'INDIAMART_1002') = 'Domestic',
                'lead_type is case-insensitive on input ("domestic" -> Domestic)');
select tests.ok((select mobile_norm from public.live_lead_private p join public.live_leads l on l.id = p.live_lead_id
                  where l.lead_id = 'INDIAMART_1001') = '919911169308',
                'domestic 10-digit number gets country code 91');
select tests.ok((select mobile_norm from public.live_lead_private p join public.live_leads l on l.id = p.live_lead_id
                  where l.lead_id = 'INDIAMART_1002') = '919876543210',
                'spreadsheet float artefact ".0" is stripped');
select tests.ok((select mobile_norm from public.live_lead_private p join public.live_leads l on l.id = p.live_lead_id
                  where l.lead_id = 'INDIAMART_2001') = '49465995573',
                'international number is NOT given a +91 prefix');
select tests.ok((select inquiry_at from public.live_leads where lead_id = 'INDIAMART_1001') = timestamptz '2026-06-19 18:37:00+05:30',
                'inquiry_at parsed from DD/MM/YYYY + 12h time (IST)');
select tests.ok((select inquiry_at from public.live_leads where lead_id = 'INDIAMART_1002') = timestamptz '2026-06-20 14:05:00+05:30',
                'inquiry_at parsed from ISO date + 24h time (IST)');
select tests.ok((select source from public.live_leads where lead_id = 'INDIAMART_1002') = 'TradeIndia',
                'source preserved (multi-portal)');
select tests.ok((select raw_json ->> 'SENDER_MOBILE' from public.live_lead_private p join public.live_leads l on l.id = p.live_lead_id
                  where l.lead_id = 'INDIAMART_1001') = '+91-9911169308',
                'raw_json kept, but only in the private table');
select tests.ok((select message_raw from public.live_lead_private p join public.live_leads l on l.id = p.live_lead_id
                  where l.lead_id = 'INDIAMART_1001') like '%9911169308%',
                'original message kept in private table');

-- idempotent re-run + progressive status updates ---------------------------------
begin;
select tests.login(null, 'service_role');
select public.ingest_live_leads($j$[
  {"lead_id":"INDIAMART_1001","lead_type":"Domestic","call_status":"SUCCESS","call_timestamp":"2026-06-19T20:05:00+05:30",
   "whatsapp_status":"SUCCESS","improted_at":"2026-06-19 21:00:00"}
]$j$::jsonb) as res \gset
select tests.logout();
select tests.ok((:'res'::jsonb ->> 'inserted')::int = 0 and (:'res'::jsonb ->> 'updated')::int = 1,
                're-ingest of an existing lead_id updates, never duplicates');
select tests.ok((select count(*) from public.live_leads) = 3, 'still exactly 3 leads');
select tests.ok((select call_status from public.live_leads where lead_id = 'INDIAMART_1001') = 'SUCCESS', 'status column progressed');
select tests.ok((select call_at from public.live_leads where lead_id = 'INDIAMART_1001') = timestamptz '2026-06-19 20:05:00+05:30',
                'ISO timestamp with offset parsed');
select tests.ok((select imported_at is not null from public.live_leads where lead_id = 'INDIAMART_1001'),
                'legacy header typo "improted_at" accepted');
select tests.ok((select name from public.live_leads where lead_id = 'INDIAMART_1001') = 'Anil Kumar',
                'a partial payload does not wipe existing columns');
select tests.ok((select p.mobile_norm from public.live_lead_private p join public.live_leads l on l.id = p.live_lead_id
                  where l.lead_id = 'INDIAMART_1001') = '919911169308', 'a partial payload does not wipe the stored number');
select tests.ok((select p.source_payload ? 'name' and p.source_payload ? 'call_status'
                   from public.live_lead_private p join public.live_leads l on l.id = p.live_lead_id
                  where l.lead_id = 'INDIAMART_1001'), 'source_payload merges old + new payload');
rollback;

-- identity columns are immutable after first insert
begin;
select tests.login(null, 'service_role');
select public.ingest_live_leads($j$[{"lead_id":"INDIAMART_1001","lead_type":"International","source":"Other"}]$j$::jsonb);
select tests.logout();
select tests.ok((select lead_type from public.live_leads where lead_id = 'INDIAMART_1001') = 'Domestic',
                'lead_type cannot be flipped by a later payload');
select tests.ok((select source from public.live_leads where lead_id = 'INDIAMART_1001') = 'IndiaMart',
                'source cannot be changed by a later payload');
rollback;

-- bad inputs -----------------------------------------------------------------------
begin;
select tests.login(null, 'service_role');
select tests.raises($q$select public.ingest_live_leads('{"lead_id":"x"}'::jsonb)$q$, '22023', 'object instead of array rejected');
select tests.raises($q$select public.ingest_live_leads(null)$q$, '22023', 'null payload rejected');
select tests.raises($q$select public.ingest_live_leads((select jsonb_agg(jsonb_build_object('lead_id', 'L' || g, 'lead_type', 'Domestic')) from generate_series(1, 1001) g))$q$,
                    '22023', 'batch > 1000 rows rejected');
select public.ingest_live_leads($j$[
  {"lead_id":"   ","lead_type":"Domestic"},
  {"lead_id":"OK_ONE","lead_type":"Domestic","source_row":"not-a-number","automation_timestamp":"06/19/2026"},
  "just a string"
]$j$::jsonb) as res \gset
select tests.logout();
select tests.ok((:'res'::jsonb ->> 'inserted')::int = 1 and (:'res'::jsonb ->> 'failed')::int = 2,
                'blank lead_id + non-object rows fail individually, valid row still inserted');
select tests.ok((select source_row is null and automation_at is null from public.live_leads where lead_id = 'OK_ONE'),
                'garbage source_row / non-ISO timestamp become NULL instead of failing the row');
rollback;

-- who may call ingest ---------------------------------------------------------------
begin;
select tests.login('a0000000-0000-0000-0000-000000000001', 'authenticated');
select tests.raises($q$select public.ingest_live_leads('[]'::jsonb)$q$, '42501', 'admin via the browser role cannot call ingest');
select tests.logout();
select tests.login(null, 'anon');
select tests.raises($q$select public.ingest_live_leads('[]'::jsonb)$q$, '42501', 'anon cannot call ingest');
select tests.logout();
rollback;
