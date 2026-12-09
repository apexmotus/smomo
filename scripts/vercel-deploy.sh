#!/usr/bin/env bash
# Build one Vercel project locally and upload the prebuilt output.
#
#   VERCEL_PROJECT_ID=prj_... scripts/vercel-deploy.sh <preview|production> [KEY=VALUE ...]
#
# Build-time env comes from the calling shell (NEXT_PUBLIC_* gets inlined here). Every
# KEY=VALUE argument is also handed to `vercel deploy --env`, because server-rendered
# routes read process.env at request time and nothing is stored in Vercel itself.
#
# Needs VERCEL_TOKEN, VERCEL_ORG_ID and VERCEL_PROJECT_ID. Run from the repo root: each
# project's Root Directory setting (apps/<name>) tells the CLI where the app lives.
# Prints only the deployment URL on stdout; everything else goes to stderr.
set -euo pipefail

target="${1:?usage: vercel-deploy.sh <preview|production> [KEY=VALUE ...]}"
shift

env_args=()
for kv in "$@"; do
  # Skip optional values that weren't configured; the CLI rejects `--env KEY=`.
  [ -n "${kv#*=}" ] && env_args+=(--env "$kv")
done

prod_args=()
[ "$target" = production ] && prod_args=(--prod)

# A previous project's pull/build in this checkout must not leak into this one.
rm -rf .vercel

vercel pull --yes --environment="$target" --token="$VERCEL_TOKEN" >&2
vercel build "${prod_args[@]}" --token="$VERCEL_TOKEN" >&2
vercel deploy --prebuilt "${prod_args[@]}" "${env_args[@]}" --token="$VERCEL_TOKEN"
