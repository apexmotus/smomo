# Deploying SMOMO

```
push to main ─▶ DEV (auto) ─▶ smoke ─▶ UAT (approval) ─▶ PROD (approval) ─▶ smoke ─▶ DEMO (approval) ─▶ smoke
```

| Stage | Web | API | Console (admin) | Supabase project | Must stay stable? |
|---|---|---|---|---|---|
| DEV | dev.smomo.co.za | api.dev.smomo.co.za | console.dev.smomo.co.za | `quuhukesyyqkerbjtmpw` (free org) | no |
| UAT | uat.smomo.co.za | api.uat.smomo.co.za | console.uat.smomo.co.za | same as DEV | no |
| PROD | smomo.co.za | api.smomo.co.za | console.smomo.co.za | `ltnjiihfgvwtzrmtkclh` (apex-products, Pro) | **yes, top priority** |
| DEMO | demo.smomo.co.za | api.demo.smomo.co.za | console.demo.smomo.co.za | `ruldcuzyqzclpwlmgkck` (apex-products, Pro) | **yes, shown to clients** |

Every stage runs on the same three Vercel projects (`smomo` = web, `smomo-api`, and the admin
project), all from the same commit. Only the hosts and the database differ. The mobile app
ships through EAS (`apps/mobile/eas.json`) and talks to the PROD api.

## How it works

- **GitHub Actions owns every deploy** through the Vercel CLI. The Vercel Git integration
  must stay **disconnected** on all three projects, or Vercel deploys to production on every
  push and skips the gates.
- **`stage.yml`** is one stage (DEV, PROD or DEMO). It:
  1. checks the stage is fully configured;
  2. migrates that stage's database (`supabase db push`);
  3. deploys the `send-push` edge function;
  4. builds and deploys api → admin → web against that database.
- **DEV** runs on every push to `main`. The web build is pinned to that run's own api
  deployment, so later re-aliasing can't mix commits.
- **UAT** is not a rebuild. Once approved, it points the `uat` hosts at the exact
  deployments DEV smoke-tested. It shares DEV's database.
- **PROD** rebuilds (each stage bakes its own Supabase project into the browser bundle) and
  deploys with `--prod`, which moves the production domains.
- **DEMO** only ever gets a commit that is already live and smoke-tested in PROD.
- **`smoke.yml`** runs `scripts/smoke.mjs` after DEV, PROD and DEMO. It checks:
  - api health plus a data-backed listing;
  - real page copy on web and console;
  - that no page was redirected off-host (a Vercel SSO wall would otherwise look like a 200).
- Runs never cancel each other (`concurrency: deploy-main`). A push made while a release
  waits for approval queues behind it. To skip a stage, **Reject** its approval; the run
  ends there.
- **`ci.yml`** runs lint, typecheck and builds on every PR. The api tests in
  `apps/api/test` are integration tests against a live Supabase project, so they are not
  run in CI. The `lint-and-build`
  check is required to merge into `main`.

## Approving a release

GitHub → **Actions** → the **Deploy** run → **Review deployments** → tick the stage →
**Approve and deploy**. Check uat.smomo.co.za before approving PROD, and smomo.co.za before
approving DEMO.

## Database migrations

- Add a new file to `supabase/migrations/` (`supabase migration new <name>`). Never change
  a schema in the dashboard or SQL editor. That is how the repo and prod drifted apart
  before.
- Migrations reach the databases in release order: DEV → PROD → DEMO. They run **before**
  the new code deploys, so the old code keeps running against the new schema for a moment.
  Every migration must therefore be backwards compatible: add first, remove in a later
  release (expand → contract).
- A failed migration stops that stage before any code deploys.

## Configuration

GitHub is the only place config lives. Build-time values come from the job's environment.
Runtime values are passed with `vercel deploy --env`, because server-rendered routes read
`process.env` at request time.

**Repository secrets** (shared by every stage)

| Name | What |
|---|---|
| `VERCEL_TOKEN` | Vercel → Account Settings → Tokens, scoped to `thabomollos-projects` |
| `VERCEL_ORG_ID` | team id (`team_…`) |
| `VERCEL_PROJECT_ID_WEB` / `_API` / `_ADMIN` | project ids (`prj_…`) |
| `SUPABASE_ACCESS_TOKEN` | supabase.com → Account → Access Tokens; must reach both Supabase orgs |
| `GOOGLE_MAPS_API_KEY` | optional. Without it, address search falls back to Photon |

**Per environment** (`dev`, `production`, `demo`; `uat` needs none, since it reuses DEV's deployments)

| Name | Kind | Value |
|---|---|---|
| `SUPABASE_PROJECT_REF` | variable | the stage's project ref, from the table above |
| `NEXT_PUBLIC_SUPABASE_URL` | variable | `https://<ref>.supabase.co` (the job checks it matches the ref) |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | variable | that project's publishable key (public by design) |
| `SUPABASE_DB_URL` | secret | **Session pooler** connection string with the DB password (Connect → Session pooler). The direct `db.<ref>` host is IPv6-only and unreachable from GitHub runners |
| `NEXT_PUBLIC_GEOLOCATION_ENABLED`, `NEXT_PUBLIC_SHOW_RATINGS` | variable | optional feature flags |

**Repository variables** `NEXT_PUBLIC_SUPABASE_URL` / `_ANON_KEY` are set to DEV's values,
for CI builds only.

**GitHub environments:**
- `dev`: no rules.
- `uat`, `production`, `demo`: required reviewer, `main` only.

**Vercel:**
- `smomo.co.za` is added to the team.
- Production domains: `smomo.co.za` → web, `api.smomo.co.za` → api, `console.smomo.co.za` → admin.
- Each project's Root Directory is `apps/<name>`.
- Git integration is disconnected.
- Deployment Protection → Vercel Authentication is **disabled**.

**Supabase Auth** (per project, Authentication → URL Configuration):
- Site URL = that stage's web host.
- Allowed redirect URLs include the stage's web and console hosts.

## Rollback

- **Code, instant:** Vercel → project → Deployments → the last good production deployment →
  **Promote to Production**. Do this per project as needed. For DEMO, re-alias a previous
  deployment: `vercel alias set <old-deployment-url> demo.smomo.co.za`.
- **Code, reproducible:** Actions → Deploy → the last good run → **Re-run all jobs**. That
  rebuilds that commit and goes through the approvals again.
- **Database:** migrations don't roll back automatically. Write a new forward migration that
  undoes the change. PROD and DEMO (Pro plan) have daily backups for real disasters.

## Run the smoke test yourself

```
pnpm exec playwright install chromium   # once
pnpm smoke --web https://uat.smomo.co.za --admin https://console.uat.smomo.co.za \
           --api https://api.uat.smomo.co.za
```

## Known limits

- **DEV/UAT's Supabase project is on a free org** and pauses after about a week without
  activity. If a DEV deploy fails at "Migrate database", restore the project in the
  Supabase dashboard and re-run.
- **Non-prod web is indexable.** robots/noindex for DEV, UAT and DEMO isn't enforced yet.
