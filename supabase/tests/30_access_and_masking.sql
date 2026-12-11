-- Access control + phone-number protection, tested as the real API roles.
\set ON_ERROR_STOP on
\set admin      'a0000000-0000-0000-0000-000000000001'
\set sales_all  'a0000000-0000-0000-0000-000000000002'
\set sales_dom  'a0000000-0000-0000-0000-000000000003'
\set inactive   'a0000000-0000-0000-0000-000000000004'
\set live_only  'a0000000-0000-0000-0000-000000000005'
\set bcast_only 'a0000000-0000-0000-0000-000000000006'

-- ======================= anonymous =======================
begin;
select tests.login(null, 'anon');
select tests.raises('select count(*) from public.live_leads',        '42501', 'anon: live_leads unreachable');
select tests.raises('select count(*) from public.live_lead_private', '42501', 'anon: live_lead_private unreachable');
select tests.raises('select count(*) from public.profiles',          '42501', 'anon: profiles unreachable');
select tests.raises('select count(*) from public.broadcast_records', '42501', 'anon: broadcast_records unreachable');
select tests.raises('select count(*) from public.audit_log',         '42501', 'anon: audit_log unreachable');
select tests.raises($q$select * from public.search_live_leads_by_phone('9911169308')$q$, '42501', 'anon: phone search not callable');
select tests.raises($q$select public.reveal_live_lead_contact(gen_random_uuid())$q$,     '42501', 'anon: reveal not callable');
select tests.logout();
rollback;

-- ======================= inactive (fresh signup) =======================
begin;
select tests.login(:'inactive');
select tests.ok((select count(*) from public.profiles) = 1, 'inactive user can read exactly their own profile (to show "pending approval")');
select tests.ok((select is_active from public.profiles) = false, '... and it says inactive');
select tests.ok((select count(*) from public.live_leads) = 0, 'inactive user sees zero live leads');
select tests.ok((select count(*) from public.broadcast_records) = 0, 'inactive user sees zero broadcast rows');
select tests.raises($q$select * from public.search_live_leads_by_phone('9911169308')$q$, '42501', 'inactive: phone search denied');
select tests.raises($q$select public.reveal_live_lead_contact(gen_random_uuid())$q$, '42501', 'inactive: reveal denied');
select tests.logout();
rollback;

-- ======================= sales: row visibility + masking =======================
begin;
select tests.login(:'sales_all');
select tests.ok((select count(*) from public.live_leads) = 3, 'sales sees all 3 live leads');
select tests.ok(not exists (
    select 1 from public.live_leads l
     where row_to_json(l)::text ~ '(9911169308|99111 69308|8303128452|9876543210|465995573)'),
  'NO phone digits anywhere in any sales-visible row (message/quantity redacted)');
select tests.ok((select phone_last4 from public.live_leads where lead_id = 'INDIAMART_1001') = '9308', 'phone_last4 hint available');
select tests.ok((select message from public.live_leads where lead_id = 'INDIAMART_1001') = 'Need 100 boxes. Call me on [number hidden] or [number hidden] today',
                'phone numbers inside free text are redacted, quantities like "100" survive');
select tests.ok((select quantity from public.live_leads where lead_id = 'INDIAMART_1001') = 'Quantity: [number hidden] Box',
                'a phone number typed into the Quantity field is redacted');
select tests.raises('select * from public.live_lead_private',                    '42501', 'sales: private table unreachable');
select tests.raises('select mobile_norm from public.live_lead_private',          '42501', 'sales: cannot read mobile_norm directly');
select tests.raises($q$insert into public.live_leads (lead_id, lead_type) values ('HACK', 'Domestic')$q$, '42501', 'sales: cannot insert leads');
select tests.raises($q$update public.live_leads set name = 'x'$q$,               '42501', 'sales: cannot update leads');
select tests.raises($q$delete from public.live_leads$q$,                         '42501', 'sales: cannot delete leads');
select tests.raises($q$select public.ingest_live_leads('[]'::jsonb)$q$,          '42501', 'sales: cannot call ingest');
select tests.raises($q$select public.write_audit('x', 'y', 'z', '{}'::jsonb)$q$, '42501', 'sales: cannot forge audit rows');
select tests.raises($q$insert into public.audit_log (action) values ('forged')$q$, '42501', 'sales: cannot insert into audit_log');
select tests.ok((select count(*) from public.audit_log) = 0, 'sales: audit_log shows nothing (admin only)');
select tests.logout();
rollback;

-- ======================= sales cannot escalate =======================
begin;
select tests.login(:'sales_all');
select tests.ok((select count(*) from public.profiles) = 1, 'sales reads only their own profile');
select tests.raises($q$update public.profiles set role = 'admin'$q$,            '42501', 'sales: cannot self-promote to admin');
select tests.raises($q$update public.profiles set is_active = true, modules = array['live_leads','broadcast']$q$, '42501', 'sales: cannot edit own scope');
select tests.raises($q$insert into public.profiles (id, role, is_active) values (gen_random_uuid(), 'admin', true)$q$, '42501', 'sales: cannot insert profiles');
select tests.raises($q$delete from public.profiles$q$,                          '42501', 'sales: cannot delete profiles');
select tests.raises($q$select public.admin_set_user_access(auth.uid(), 'admin', true, null, null)$q$, '42501', 'sales: admin RPC refuses non-admin');
select tests.logout();
rollback;

-- ======================= lead_type scope (Domestic-only user) =======================
begin;
select tests.login(:'sales_dom');
select tests.ok((select count(*) from public.live_leads) = 2, 'domestic-only user sees only the 2 Domestic leads');
select tests.ok((select count(*) from public.live_leads where lead_type = 'International') = 0, '... and no International lead');
select tests.ok((select count(*) from public.search_live_leads_by_phone('9911169308')) = 1, 'domestic-only: searching a Domestic number works');
select tests.ok((select count(*) from public.search_live_leads_by_phone('49465995573')) = 0, 'domestic-only: International number is invisible to search');
rollback;

begin;
select tests.login(:'admin');
select id as intl_id from public.live_leads where lead_id = 'INDIAMART_2001' \gset
select tests.logout();
select tests.login(:'sales_dom');
select tests.raises(format('select public.reveal_live_lead_contact(%L::uuid)', :'intl_id'), 'P0002', 'domestic-only: cannot reveal an International lead (looks like not found)');
select tests.logout();
rollback;

-- ======================= module scope =======================
begin;
select tests.login(:'live_only');
select tests.ok((select count(*) from public.live_leads) = 3, 'live-only user sees live leads');
select tests.ok((select count(*) from public.broadcast_records) = 0, 'live-only user sees NO broadcast rows');
select tests.ok((select count(*) from public.uploads) = 0, 'live-only user sees NO uploads');
select tests.logout();
select tests.login(:'bcast_only');
select tests.ok((select count(*) from public.live_leads) = 0, 'broadcast-only user sees NO live leads');
select tests.ok((select count(*) from public.broadcast_records) = 2, 'broadcast-only user sees broadcast rows');
select tests.raises($q$select * from public.search_live_leads_by_phone('9911169308')$q$, '42501', 'broadcast-only: phone search of live leads denied');
select tests.raises('select * from public.broadcast_record_pii', '42501', 'broadcast PII table unreachable by sales');
select tests.raises($q$insert into public.uploads (filename) values ('x')$q$, '42501', 'sales: cannot write uploads');
with d as (delete from public.broadcast_records returning 1)
select tests.ok((select count(*) from d) = 0, 'sales: DELETE on broadcast rows removes nothing (RLS admin-only)');
with u as (update public.broadcast_records set data = '{"x":1}'::jsonb returning 1)
select tests.ok((select count(*) from u) = 0, 'sales: UPDATE on broadcast rows changes nothing (RLS admin-only)');
select tests.logout();
rollback;

-- ======================= phone search rules =======================
begin;
select tests.login(:'sales_all');
select tests.ok((select count(*) from public.search_live_leads_by_phone('9911169308')) = 1,     'search: bare 10-digit number');
select tests.ok((select count(*) from public.search_live_leads_by_phone('+91 99111-69308')) = 1, 'search: formatted number with country code');
select tests.ok((select count(*) from public.search_live_leads_by_phone('9876543210')) = 1,     'search: number stored with .0 artefact');
select tests.ok((select count(*) from public.search_live_leads_by_phone('+49 465 995573')) = 1, 'search: international number');
select tests.ok((select count(*) from public.search_live_leads_by_phone('0049465995573')) = 1,  'search: 00-prefixed international number (last-10 match)');
select tests.ok((select count(*) from public.search_live_leads_by_phone('465995573')) = 0,       'search: 9-digit PARTIAL number does not match (no suffix/contains oracle)');
select tests.raises($q$select * from public.search_live_leads_by_phone('99111')$q$, '22023', 'search: < 8 digits rejected');
select tests.raises($q$select * from public.search_live_leads_by_phone('')$q$,      '22023', 'search: empty rejected');
select tests.raises($q$select * from public.search_live_leads_by_phone(null)$q$,    '22023', 'search: null rejected');
select tests.ok((select max(phone_last4) from public.search_live_leads_by_phone('9911169308')) = '9308', 'search results carry only the last-4 hint');
select tests.ok(not exists (select 1 from public.search_live_leads_by_phone('9911169308') l where row_to_json(l)::text ~ '9911169308'),
                'search results contain no full number');
select tests.logout();
rollback;

-- ======================= reveal =======================
begin;
select tests.login(:'sales_all');
select tests.ok(public.reveal_live_lead_contact((select id from public.live_leads where lead_id = 'INDIAMART_1001')) = '919911169308',
                'reveal returns the dialable number');
select tests.ok(public.reveal_live_lead_contact((select id from public.live_leads where lead_id = 'INDIAMART_2001')) = '49465995573',
                'reveal works for International when scope allows');
select tests.raises($q$select public.reveal_live_lead_contact(gen_random_uuid())$q$, 'P0002', 'reveal of unknown id');
select tests.logout();
select tests.login(:'admin');
select tests.ok((select count(*) from public.audit_log where action = 'live_lead.contact_revealed') = 2, 'both reveals audited');
select tests.ok((select bool_and(actor_id = :'sales_all'::uuid) from public.audit_log where action = 'live_lead.contact_revealed'), 'audit rows carry the actor');
select tests.ok(not exists (select 1 from public.audit_log where detail::text ~ '(919911169308|9911169308|49465995573)'),
                'audit log never contains a full phone number');
select tests.ok((select detail ->> 'last4' from public.audit_log where action = 'live_lead.contact_revealed' order by id limit 1) = '9308', 'audit keeps last4 only');
select tests.logout();
rollback;

-- searching writes audit rows without the number
begin;
select tests.login(:'sales_all');
select count(*) from public.search_live_leads_by_phone('9911169308');
select tests.logout();
select tests.login(:'admin');
select tests.ok((select count(*) from public.audit_log where action = 'live_lead.phone_search') = 1, 'search audited');
select tests.ok(not exists (select 1 from public.audit_log where action = 'live_lead.phone_search' and detail::text ~ '9911169308'), 'search audit has no full number');
select tests.logout();
rollback;

-- ======================= quotas =======================
begin;
select tests.login(:'admin');
select public.admin_set_user_access(:'sales_all', 'sales', true, null, null, 1, 2);
select tests.logout();
select tests.login(:'sales_all');
select public.reveal_live_lead_contact((select id from public.live_leads where lead_id = 'INDIAMART_1001'));
select tests.raises($q$select public.reveal_live_lead_contact((select id from public.live_leads where lead_id = 'INDIAMART_1001'))$q$, '54000', 'reveal quota (1/h) enforced');
select count(*) from public.search_live_leads_by_phone('9911169308');
select count(*) from public.search_live_leads_by_phone('9911169308');
select tests.raises($q$select * from public.search_live_leads_by_phone('9911169308')$q$, '54000', 'search quota (2/h) enforced');
select tests.logout();
-- admin is exempt
select tests.login(:'admin');
do $$
declare i int; v text;
begin
  for i in 1..40 loop
    v := public.reveal_live_lead_contact((select id from public.live_leads where lead_id = 'INDIAMART_1001'));
  end loop;
end $$;
select tests.ok(true, 'admin is exempt from reveal quota (40 reveals, all audited)');
select tests.ok((select count(*) from public.audit_log where actor_id = :'admin'::uuid and action = 'live_lead.contact_revealed') = 40, 'admin reveals still audited');
select tests.logout();
rollback;

-- ======================= admin: access management =======================
begin;
select tests.login(:'admin');
select tests.ok((select count(*) from public.profiles) = 6, 'admin reads all profiles');
select tests.raises($q$select public.admin_set_user_access(auth.uid(), 'sales', true, null, null)$q$, '22023', 'admin cannot demote self');
select tests.raises($q$select public.admin_set_user_access(auth.uid(), 'admin', false, null, null)$q$, '22023', 'admin cannot deactivate self');
select tests.raises(format($q$select public.admin_set_user_access(%L::uuid, 'root', true, null, null)$q$, :'sales_all'), '23514', 'invalid role rejected by CHECK');
select tests.raises(format($q$select public.admin_set_user_access(%L::uuid, 'sales', true, array['everything'], null)$q$, :'sales_all'), '23514', 'invalid module rejected by CHECK');
select tests.raises($q$select public.admin_set_user_access(gen_random_uuid(), 'sales', true, null, null)$q$, 'P0002', 'unknown user');
select public.admin_set_user_access(:'inactive', 'sales', true, null, null);
select tests.logout();
select tests.login(:'inactive');
select tests.ok((select count(*) from public.live_leads) = 3, 'activated user immediately gets access');
select tests.logout();
select tests.login(:'admin');
select public.admin_set_user_access(:'inactive', 'sales', false, null, null);
select tests.logout();
select tests.login(:'inactive');
select tests.ok((select count(*) from public.live_leads) = 0, 'deactivated user loses access immediately');
select tests.logout();
select tests.login(:'admin');
select tests.ok((select count(*) from public.audit_log where action = 'user.access_changed') = 2, 'access changes audited');
select tests.logout();
rollback;

-- ======================= admin: data access =======================
begin;
select tests.login(:'admin');
select tests.ok((select count(*) from public.live_leads) = 3, 'admin sees every lead');
select tests.raises('select * from public.live_lead_private', '42501', 'even admin cannot read the private table directly (reveal RPC is audited)');
select tests.raises('select * from public.broadcast_record_pii', '42501', 'even admin cannot read broadcast PII directly');
select tests.raises($q$update public.live_leads set name = 'x'$q$, '42501', 'admin cannot edit leads through the API (ingest only)');
with ins as (
  insert into public.uploads (filename, columns, created_by) values ('x.csv', array['A'], :'admin'::uuid) returning id
) select tests.ok((select count(*) from ins) = 1, 'admin can create uploads');
select tests.ok((select count(*) from public.audit_log) >= 1, 'admin reads the audit log');
select tests.logout();
rollback;

-- ======================= audit log is append-only (even for the owner) =======================
begin;
select tests.raises($q$update public.audit_log set action = 'tampered'$q$, '42501', 'audit_log: UPDATE blocked for owner');
select tests.raises($q$delete from public.audit_log$q$,                       '42501', 'audit_log: DELETE blocked for owner');
select tests.raises($q$truncate public.audit_log$q$,                          '42501', 'audit_log: TRUNCATE blocked for owner');
rollback;

-- ======================= signup safety =======================
begin;
insert into auth.users (id, email) values ('a0000000-0000-0000-0000-0000000000ff', 'attacker@test.local');
select tests.ok((select role from public.profiles where email = 'attacker@test.local') = 'sales', 'new signup: role sales');
select tests.ok((select is_active from public.profiles where email = 'attacker@test.local') = false, 'new signup: INACTIVE');
select tests.login('a0000000-0000-0000-0000-0000000000ff');
select tests.ok((select count(*) from public.live_leads) = 0, 'new signup sees no live leads');
select tests.ok((select count(*) from public.broadcast_records) = 0, 'new signup sees no broadcast data');
select tests.ok((select count(*) from public.profiles) = 1, 'new signup sees only own profile');
select tests.logout();
rollback;
