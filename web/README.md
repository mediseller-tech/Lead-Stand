# Lead-Stand web

Single-page app for Mediseller Lead-Stand: Vite 5, React 18, `@supabase/supabase-js` v2 and `react-router-dom` v6. JavaScript only, one CSS file, no UI framework.

Phase 1 ships sign-in, role/module access control and the full admin area (user access management and the audit log). Live Leads and Broadcast are placeholders that already run one real query each, to prove the Supabase wiring and row-level security (RLS). The data contract is `../supabase/migrations`.

## Environment variables

| Variable | Value |
| --- | --- |
| `VITE_SUPABASE_URL` | Project URL, `https://YOUR-PROJECT-REF.supabase.co` |
| `VITE_SUPABASE_PUBLISHABLE_KEY` | The project's publishable key |

`VITE_SUPABASE_ANON_KEY` is accepted as a fallback for the legacy key name.

The publishable key is public by design: it ships inside the browser bundle, and every table and function is protected by RLS and explicit grants in the database, not by hiding the key. **Never put the database password or the project's secret (server-side) key in this app or in any `VITE_` variable.** Everything prefixed `VITE_` is readable by anyone who opens the site.

If the variables are missing (or still contain the `YOUR-` placeholders) the app shows a setup screen instead of the login form.

## Run locally

```sh
cd web
cp .env.example .env      # then fill in the two values; .env is git-ignored
npm install
npm run dev               # http://localhost:5173
```

## Build

```sh
npm run build             # outputs ./dist
npm run preview           # serve the production build locally
```

Vite inlines the `VITE_` variables at build time, so they must exist when `npm run build` runs.

## Deploy to Cloudflare (Workers static assets)

`wrangler.jsonc` serves `./dist` as a single-page app (unknown paths fall back to `index.html`, so deep links such as `/admin/audit` work).

1. In Cloudflare, create a Worker from this Git repository (Workers & Pages > Create > Import a repository).
2. Set the **root directory** to `web`.
3. Build command: `npm run build`. Deploy command: `npx wrangler deploy`.
4. Under the build settings, add **build variables** (not only runtime variables) `VITE_SUPABASE_URL` and `VITE_SUPABASE_PUBLISHABLE_KEY`.
5. Deploy. To deploy by hand instead: set the two variables in your shell, then `npm run build && npx wrangler deploy`.

## Supabase setup this app expects

Full walkthrough: [`../docs/SETUP.md`](../docs/SETUP.md). In short:

- Apply the migrations in `../supabase/migrations`.
- Auth is email + password only and invite-only. In the Supabase Dashboard turn **off** "Allow new users to sign up" and add users under Authentication > Users. The app has no sign-up, magic-link or password-reset screens.
- New users get an inactive `sales` profile and see an "awaiting approval" screen until an admin approves them in **Admin > Users**.
- The first admin cannot approve themselves: run `../supabase/seed/bootstrap_admin.sql` once (with your admin's email) in the SQL editor.

## Access model in the UI

| Area | Route | Visible when |
| --- | --- | --- |
| Live Leads | `/live` | admin, or `live_leads` in the user's modules |
| Broadcast | `/broadcast` | admin, or `broadcast` in the user's modules |
| Admin | `/admin/users`, `/admin/audit`, `/admin/uploads` | admin |

Tabs are hidden when not allowed, and the same rules guard direct URLs (a blocked URL redirects to the first allowed tab; a user with no areas sees a "No access" page). This is convenience only: the database enforces the real access rules through RLS and the `admin_set_user_access` function.

## Layout

```
src/
  lib/        supabase client, constants, API helpers, useAsync, formatting
  auth/       AuthProvider (session + own profile), tab definitions, route guards
  components/ shell, login-adjacent screens, small shared pieces
  pages/      Login, LiveLeads, Broadcast, admin/{Users,Audit,Uploads}
```
