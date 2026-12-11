# Lead-Stand — Architecture (Phase 1)

One platform for Mediseller's two lead products:

| Module | Source | Data |
|---|---|---|
| **Live Leads** | B2B portals (IndiaMART, ExportersIndia, TradeIndia …) → ingestion → Supabase | `live_leads` (+ private side table) |
| **Broadcast** | Admin uploads CSV/Excel/XML/JSON (WhatsApp campaign lists, ex-LeadHub) | `uploads`, `broadcast_records` (+ PII side table) |

Live Leads are read **from Supabase only** — the Google Sheet is no longer in the read path.

```mermaid
flowchart LR
  P[B2B portals] --> N8[n8n ingestion<br/>service_role key]
  N8 -->|POST /rest/v1/rpc/ingest_live_leads| DB
  A[Admin browser<br/>CSV / XLSX upload] -->|Phase 3 import RPC| DB
  subgraph Supabase
    DB[(Postgres<br/>RLS + SECURITY DEFINER RPCs)]
    AUTH[Auth<br/>invite-only]
    RT[Realtime<br/>live_leads only]
    DB --- RT
    DB --- AUTH
  end
  W[Web app: React + Vite<br/>Cloudflare] -->|publishable key + user JWT| DB
  RT -->|redacted rows, RLS-filtered| W
```

## Roles and scope

| | admin | sales |
|---|---|---|
| Created as | bootstrap SQL (once) | Dashboard → Add user; **inactive until an admin approves** |
| `modules` | all | any of `live_leads`, `broadcast` |
| `lead_types` | both | any of `Domestic`, `International` |
| Manage users / read audit log | yes | no |
| Upload broadcast data | yes | no |
| Reveal a lead's number | unlimited, audited | quota/hour (default 30), audited |
| Search by number | unlimited, audited | quota/hour (default 120), audited |

Users cannot change their own access: `profiles` has no UPDATE/INSERT/DELETE grant for API roles; the only writer is `admin_set_user_access()` (admin-only, refuses self-demotion, audited).

## Phone-number protection (server-side, not cosmetic)

```
live_leads          sales-visible, published to Realtime. NO number. phone_last4 hint only.
                    message / quantity / product / name / company have phone-like digit runs (>= 8 digits) redacted.
live_lead_private   number, original message, raw payload. RLS on, zero policies, zero grants -> unreachable from the API.
```

The only ways to a number, all scope-checked, quota-limited and written to `audit_log` (never with the full number):

* `reveal_live_lead_contact(id)` → dialable digits for one lead (click-to-call / WhatsApp).
* `search_live_leads_by_phone(q)` → needs a (nearly) complete number: ≥ 8 digits, **exact** match (or last-10 match for ≥ 10 digits). No prefix/contains search, so it cannot be used to guess a number digit by digit.

Known, deliberate trade-offs: `email` stays visible to sales (as in the old Live Leads UI); the redaction regex may over-redact long digit runs (e.g. dates written `2026-06-19` in free text) — originals are always kept in `live_lead_private.source_payload`.

## Ingestion contract (n8n → Supabase)

`POST {SUPABASE_URL}/rest/v1/rpc/ingest_live_leads` with the **secret** key (n8n credential store only), body `{"p_rows":[ {...}, ... ]}` (≤ 1000 rows).
Row keys = the Master Sheet's 33 headers in snake_case: `lead_id, source, lead_type, date, time, name, mobile, country, email, company, product, medicine_name, city, state, message, query_id, raw_json, assigned_shift, quantity, extra_json, automation_status, automation_timestamp, automation_notes, call_status, call_timestamp, whatsapp_status, whatsapp_timestamp, email_status, email_timestamp, master_created_at, imported_at (alias improted_at), source_sheet, source_row`.
Required per row: `lead_id` (unique, idempotency key) and `lead_type` (`Domestic`|`International`).
Upsert semantics: re-sending a `lead_id` only fills/updates non-null values (status columns progress over time); `lead_type`/`source` never change. Per-row failures are returned in `errors[]`; good rows in the same batch still commit. Timestamps must be ISO-8601 (naive = Asia/Kolkata); anything else becomes NULL (the original stays in `source_payload`).

## Conventions

* Every constraint is explicitly named `const_<table>_<column-or-purpose>_<PK|FK|UQ|CK>` (double-quoted, exact case). A test enforces it.
* Every function pins `search_path = ''`. A test enforces it.
* Object privileges are always explicit (`revoke all … from anon, authenticated`, then `grant` what is needed) because Supabase grants everything to the API roles by default.
* RLS is enabled on every `public` table (test-enforced).

## Roadmap

| Phase | Scope | Status |
|---|---|---|
| 1 | Schema, RLS, roles, audit, ingest/search/reveal RPCs, DB test harness, web shell + admin Users/Audit | **this change** |
| 2 | Live Leads UI: tabs (All/Domestic/International), Realtime feed, text search, phone search, call/WhatsApp/copy actions; one-time Sheet history import | next |
| 3 | Broadcast upload: column picker, duplicate keys, sensitive-column split, history, import RPC | |
| 4 | Unified contact lookup across Live Leads + Broadcast, reveal UX, audit viewer filters | |
| 5 | Hardening, observability, backups, cutover from the old apps | |
