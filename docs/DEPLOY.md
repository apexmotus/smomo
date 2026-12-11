# Deploying SMOMO

```
push to main ─▶ DEV (auto) ─▶ smoke ─▶ DEMO (approval) ─▶ smoke ─▶ PROD (approval) ─▶ smoke
```

| Stage | Web | API | Console (admin) | Supabase project | Must stay stable? |
|---|---|---|---|---|---|
| DEV | dev.smomo.co.za | api.dev.smomo.co.za | console.dev.smomo.co.za | `quuhukesyyqkerbjtmpw` (free org) | no |
| DEMO | demo.smomo.co.za | api.demo.smomo.co.za | console.demo.smomo.co.za | `qsowyldkuyrlwwhmkskk` (free org) | **yes, shown to clients** |
| PROD | www.smomo.co.za (smomo.co.za redirects) | smomo-api.vercel.app | console.smomo.co.za | `ltnjiihfgvwtzrmtkclh` (apex-products, Pro) | **yes, top priority** |

Every stage runs on the same three Vercel projects (`smomo` = web, `smomo-api`,
`smomo-admin`) in the `apex-dev-3eb17e33` team, all from the same commit. Only the hosts and the database differ. The mobile app
ships through EAS (`apps/mobile/eas.json`) and talks to the PROD api at
`smomo-api.vercel.app`, so that host must keep pointing at production.

## How it works

- **GitHub Actions owns every deploy** through the Vercel CLI. The Vercel Git integration
  must stay **disconnected** on all three projects, or Vercel deploys to production on every
  push and skips the gates.
- **`stage.yml`** is one stage (DEV, DEMO or PROD). It:
  1. checks the stage is fully configured;
  2. migrates that stage's database (`supabase db push`);
  3. deploys the `send-push` edge function;
  4. builds and deploys api → admin → web against that database.
- **DEV** runs on every push to `main`. Outside PROD the web build is pinned to that run's
  own api deployment, so later re-aliasing can't mix commits.
- **DEMO** runs once approved, only for a commit DEV has smoke-tested. It rebuilds (each
  stage bakes its own Supabase project into the browser bundle) against its own database.
  That database has PROD's schema, so DEMO's migration step is the rehearsal for PROD's.
- **PROD** runs once approved, only for a commit DEMO has smoke-tested, and deploys with
  `--prod`, which moves the production domains.
- **`smoke.yml`** runs `scripts/smoke.mjs` after every stage. It checks:
  - api health plus a data-backed listing;
  - real page copy on web and console;
  - that no page was redirected off-host (a Vercel SSO wall would otherwise look like a 200).
- Runs never cancel each other (`concurrency: deploy-main`). A push made while a release
  waits for approval queues behind it. To skip a stage, **Reject** its approval; the run
  ends there.
- **`ci.yml`** runs lint, typecheck and builds on every PR. The api tests in
  `apps/api/test` are integration tests against a live Supabase project, so they are not
  run in CI. The `lint-and-build` check is required to merge into `main`.

## Approving a release

GitHub → **Actions** → the **Deploy** run → **Review deployments** → tick the stage →
**Approve and deploy**. Check dev.smomo.co.za before approving DEMO, and demo.smomo.co.za
before approving PROD. Approving DEMO puts the commit in front of clients, so only approve
what you'd be happy to demo.

## Database migrations

- Add a new file to `supabase/migrations/` (`supabase migration new <name>`). Never change
  a schema in the dashboard or SQL editor. That is how the repo and prod drifted apart
  before.
- Migrations reach the databases in release order: DEV → DEMO → PROD. They run **before**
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
| `VERCEL_TOKEN` | Vercel → Account Settings → Tokens, scoped to `apex-dev-3eb17e33` |
| `VERCEL_ORG_ID` | team id (`team_…`) |
| `VERCEL_PROJECT_ID_WEB` / `_API` / `_ADMIN` | project ids (`prj_…`) |
| `SUPABASE_ACCESS_TOKEN` | supabase.com → Account → Access Tokens; must reach both Supabase orgs. Migrations use it too (`supabase link` + `db push --linked`), so no database password is stored |
| `GOOGLE_MAPS_API_KEY` | optional. Without it, address search falls back to Photon |

**Per environment** (`dev`, `demo`, `production`)

| Name | Kind | Value |
|---|---|---|
| `SUPABASE_PROJECT_REF` | variable | the stage's project ref, from the table above |
| `NEXT_PUBLIC_SUPABASE_URL` | variable | `https://<ref>.supabase.co` (the job checks it matches the ref) |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | variable | that project's publishable key (public by design) |
| `NEXT_PUBLIC_GEOLOCATION_ENABLED`, `NEXT_PUBLIC_SHOW_RATINGS` | variable | optional feature flags |

**Repository variables** `NEXT_PUBLIC_SUPABASE_URL` / `_ANON_KEY` are set to DEV's values,
for CI builds only.

**GitHub environments:**
- `dev`: no rules.
- `demo`, `production`: required reviewer, `main` only.

**Vercel:**
- Team `apex-dev-3eb17e33` owns the `smomo.co.za` domain (DNS at GoDaddy). The CLI can only
  alias hosts on a domain the team owns, so it must stay in this team.
- Production domains: `smomo.co.za` + `www.smomo.co.za` → web, `console.smomo.co.za` → admin.
  The api's production host is `smomo-api.vercel.app`.
- DEV/DEMO hosts (`dev`, `api.dev`, `console.dev`, `demo`, `api.demo`, `console.demo`) are
  CNAME records at GoDaddy pointing to `cname.vercel-dns.com`. Each is also attached to its
  project tied to a placeholder branch (`stage-dev` / `stage-demo`), so a `--prod` deploy
  never moves it; only the pipeline's `vercel alias set` does.
- Each project's Root Directory is `apps/<name>`.
- Git integration is disconnected.
- Deployment Protection → Vercel Authentication is **disabled**.

**Supabase Auth** (per project, Authentication → URL Configuration):
- Site URL = that stage's web host.
- Allowed redirect URLs include the stage's web and console hosts.

## Rollback

- **Code, instant:** Vercel → project → Deployments → the last good production deployment →
  **Promote to Production**. Do this per project as needed. For DEMO, re-alias a previous
  deployment per project, e.g. `vercel alias set <old-deployment-url> demo.smomo.co.za`.
- **Code, reproducible:** Actions → Deploy → the last good run → **Re-run all jobs**. That
  rebuilds that commit and goes through the approvals again.
- **Database:** migrations don't roll back automatically. Write a new forward migration that
  undoes the change. PROD (Pro plan) has daily backups for real disasters. DEV and DEMO (free) have none.

## Run the smoke test yourself

```
pnpm exec playwright install chromium   # once
pnpm smoke --web https://demo.smomo.co.za --admin https://console.demo.smomo.co.za \
           --api https://api.demo.smomo.co.za
```

## Known limits

- **DEV's and DEMO's Supabase projects are on a free org** and pause after about a week
  without activity. A paused DEMO is down in front of clients, so open it (or restore it in
  the Supabase dashboard) before a demo. If a deploy fails at "Migrate database", restore
  the project and re-run.
- **Non-prod web is indexable.** robots/noindex for DEV and DEMO isn't enforced yet.
