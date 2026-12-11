# Lead-Stand

Mediseller's unified lead platform: **Live Leads** (B2B portal inquiries) and **Broadcast** data (manual WhatsApp-campaign uploads) in one app, with an admin panel and role-based access. Backend = Supabase (Postgres + RLS + Auth + Realtime), frontend = React + Vite.

```
supabase/
  migrations/   schema, RLS, roles, audit, ingest/search/reveal RPCs   (apply in order)
  tests/        local Postgres harness + 250+ access/masking/integrity checks  (run.sh)
  seed/         bootstrap_admin.sql (run once, edit the email)
web/            React + Vite app (login, role-gated tabs, admin Users/Audit)
docs/           ARCHITECTURE.md, SETUP.md
```

* Architecture, roles, phone-number protection, n8n ingestion contract: [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
* Setup (Supabase, first admin, web, n8n): [`docs/SETUP.md`](docs/SETUP.md)

**Security stance:** the phone number of a lead is never sent to sales browsers. It lives in a table no API role can read; it is reachable only through audited, quota-limited, scope-checked functions. New signups are inactive until an admin approves them. No secret ever belongs in this repo or in the web app.

Status: Phase 1 (foundation) — see the roadmap in the architecture doc.
