# Deploying SMOMO

```
push to main ─▶ DEV (auto) ─▶ smoke test ─▶ UAT (approval) ─▶ PROD (approval) ─▶ smoke test
```

Three Vercel projects ship together, from the same commit, in every stage:

| App | Vercel project | DEV | UAT | PROD |
|---|---|---|---|---|
| `apps/web` | `smomo` | smomo-dev.vercel.app | smomo-uat.vercel.app | smomo.vercel.app |
| `apps/api` | `smomo-api` | smomo-api-dev.vercel.app | smomo-api-uat.vercel.app | smomo-api.vercel.app |
| `apps/admin` | `smomo-admin` | smomo-admin-dev.vercel.app | smomo-admin-uat.vercel.app | smomo-admin.vercel.app |

The mobile app is not part of this pipeline; it ships through EAS (`apps/mobile/eas.json`) and
talks to the PROD api.

## How it works

- **GitHub Actions owns every deploy** (`.github/workflows/deploy.yml`) through the Vercel CLI.
  The Vercel Git integration must stay **disconnected** on all three projects, or Vercel
  deploys straight to production on every push and skips the gates.
- **DEV** builds api → admin → web and points the `-dev` aliases at them. The web build is
  pinned to that run's own api deployment URL, not the moving alias.
- **smoke-dev** runs `scripts/smoke.mjs` against DEV: api health, a data-backed api listing,
  and real page copy on web and admin. It also fails if a page got redirected off-host
  (a Deployment Protection SSO wall would otherwise look like a 200).
- **UAT** is not a rebuild. It points the `-uat` aliases at the exact deployments DEV
  smoke-tested.
- **PROD** rebuilds with production URLs baked into the browser bundle, deploys with
  `--prod` (which moves the production domains), then smoke-tests production.
- Runs never cancel each other (`concurrency: deploy-main`). A push made while a release
  waits for approval queues behind it.
- `.github/workflows/ci.yml` runs lint, typecheck, api tests and builds on every PR. The
  `lint-and-build` check is required to merge into `main`.

## Approving a release

GitHub → **Actions** → the **Deploy** run → **Review deployments** → tick `uat` (or
`production`) → **Approve and deploy**. Check smomo-uat.vercel.app before approving
production.

## Configuration

GitHub is the only place env values live. Nothing is stored in Vercel: build-time values
come from the job's environment, and runtime values are passed with `vercel deploy --env`.
(Server-rendered routes read `process.env` at request time, so build-time inlining alone is
not enough.)

**Repository secrets**

| Name | What |
|---|---|
| `VERCEL_TOKEN` | Vercel → Account Settings → Tokens, scoped to `thabomollos-projects` |
| `VERCEL_ORG_ID` | team id (`team_…`) |
| `VERCEL_PROJECT_ID_WEB` / `_API` / `_ADMIN` | project ids (`prj_…`) |
| `GOOGLE_MAPS_API_KEY` | optional. Without it, address search falls back to Photon |

**Repository variables** (used by CI and DEV/UAT)

| Name | Value |
|---|---|
| `NEXT_PUBLIC_SUPABASE_URL` | `https://ltnjiihfgvwtzrmtkclh.supabase.co` |
| `NEXT_PUBLIC_SUPABASE_ANON_KEY` | the publishable key (public by design) |
| `NEXT_PUBLIC_GEOLOCATION_ENABLED` | optional feature flag |
| `NEXT_PUBLIC_SHOW_RATINGS` | optional feature flag |

The api receives the same Supabase values as `SUPABASE_URL` / `SUPABASE_ANON_KEY`.

**`production` environment variables.** The prod job refuses to run without these:

| Name | Value |
|---|---|
| `NEXT_PUBLIC_SITE_URL` | `https://smomo.vercel.app` |
| `NEXT_PUBLIC_API_URL` | `https://smomo-api.vercel.app/v1` |
| `NEXT_PUBLIC_CONSOLE_URL` | `https://smomo-admin.vercel.app` |

Set a production-only Supabase value (or any variable above) on the `production` environment
to override the repo-level one.

**GitHub environments:** `dev` (no rules), `uat` and `production` (required reviewer, `main`
only).

**Vercel project settings** (each project): Root Directory = `apps/<name>`, Git integration
disconnected, Deployment Protection → Vercel Authentication **disabled** (otherwise every
DEV/UAT URL redirects to a Vercel login).

## Rollback

- **Instant:** Vercel dashboard → project → Deployments → pick the last good production
  deployment → **Promote to Production**. Do this per project (web, api, admin) as needed.
- **Reproducible:** Actions → Deploy → the last good run → **Re-run all jobs**. That rebuilds
  that commit and goes through the approvals again.

## Run the smoke test yourself

```
pnpm exec playwright install chromium   # once
pnpm smoke --web https://smomo-uat.vercel.app --admin https://smomo-admin-uat.vercel.app \
           --api https://smomo-api-uat.vercel.app
```

## Deferred

- **One database for every stage.** DEV and UAT use the production Supabase project, so UAT
  testing touches real data. Next step: a staging Supabase project with the migrations from
  `supabase/migrations`, then set its URL/key on the `dev` and `uat` environments.
- **Supabase migrations are applied by hand**, not by this pipeline.
- **Non-prod web is indexable.** `NEXT_PUBLIC_SITE_URL` differs per stage, but robots/noindex
  for DEV/UAT is not enforced yet.
