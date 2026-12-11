# Setup — Supabase project + web app

## 0. Secrets hygiene (do this first)

* The **database password** and the **secret/service_role key** are never needed by the web app and must never be committed or pasted into chats/tickets. If either was shared anywhere, rotate it: Dashboard → Project Settings → Database → *Reset database password*; Project Settings → API Keys → rotate the secret key.
* Only the **Project URL** and the **publishable key** go into the web app (they are public by design — security comes from RLS).

## 1. Lock down Auth (Dashboard → Authentication)

1. Sign In / Providers → Email → **Allow new users to sign up: OFF** (users are created by an admin).
2. Keep email confirmation ON for anything that is not created via the Dashboard.
3. Settings → API: expose only the `public` schema.

> New signups are inactive by design (`profiles.is_active = false`), so an accidental open signup still yields zero data access — but turn it off anyway.

## 2. Apply the database migrations

Either paste each file into **SQL Editor → New query → Run**, in this order:

```
supabase/migrations/20261211000100_foundation.sql
supabase/migrations/20261211000200_profiles_and_access.sql
supabase/migrations/20261211000300_audit_log.sql
supabase/migrations/20261211000400_live_leads.sql
supabase/migrations/20261211000500_broadcast.sql
```

or with the Supabase CLI (asks for the DB password interactively; do not put it in a file):

```bash
supabase link --project-ref <project-ref>
supabase db push
```

All migrations are idempotent (safe to re-run).

## 3. First admin

1. Authentication → Users → **Add user** → email + password, tick *Auto Confirm User*.
2. SQL Editor → run `supabase/seed/bootstrap_admin.sql` with that email (expects exactly 1 row back).
3. Add sales users the same way, then approve them in the web app: **Admin → Users** (they are *inactive* until approved).

## 4. Web app

```bash
cd web
cp .env.example .env        # VITE_SUPABASE_URL, VITE_SUPABASE_PUBLISHABLE_KEY
npm install
npm run dev
```

Deploy (Cloudflare): set the same two `VITE_` variables as build variables, build command `npm run build`, output `dist`. SPA fallback is configured in `web/wrangler.jsonc`.

## 5. Point n8n at Supabase

HTTP Request node → `POST https://<project-ref>.supabase.co/rest/v1/rpc/ingest_live_leads`.
Headers: `apikey: <secret key>`, `Content-Type: application/json` (store the key in an n8n *Header Auth* credential; never hard-code). Body: `{"p_rows": [ ... ]}` — see *Ingestion contract* in `docs/ARCHITECTURE.md`.
The function is granted to `service_role` only; the browser roles get `permission denied` (tested).
Smoke test with one row, then check **Table Editor → live_leads**.

## 6. Run the database tests locally

Requires a local PostgreSQL 15+ server (the harness creates a scratch database and a Supabase stub; it never touches Supabase).

```bash
supabase/tests/run.sh                     # all checks
VERBOSE=1 supabase/tests/run.sh           # list every check
PSQL_CMD="runuser -u postgres -- psql" supabase/tests/run.sh   # if you need to connect as the postgres OS user
```
