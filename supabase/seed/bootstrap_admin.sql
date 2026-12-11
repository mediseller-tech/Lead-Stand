-- =====================================================================
-- Run ONCE in Supabase Dashboard -> SQL Editor, after creating the first admin user in
-- Authentication -> Users -> Add user (email + password, "Auto Confirm User" ticked).
--
-- Replace the email below. Everything else in the app (activating sales users, scope, quotas)
-- is then done from the web UI: Admin -> Users.
-- Do NOT commit a real email address or password into this file.
-- =====================================================================
with promoted as (
  update public.profiles
     set role = 'admin',
         is_active = true
   where lower(email) = lower('REPLACE_WITH_ADMIN_EMAIL')
  returning id, email, role, is_active
)
select * from promoted;
-- Expected: exactly 1 row. 0 rows = the user does not exist yet (create it first) or the email is misspelled.
