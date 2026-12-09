#!/usr/bin/env node
// Read-only smoke test for one deployed stage.
//
//   pnpm smoke --web https://smomo-dev.vercel.app --admin https://smomo-admin-dev.vercel.app \
//              --api https://smomo-api-dev.vercel.app
//
// Checks real page copy rather than "any 200", and that every page is still on the host we
// asked for: Vercel Deployment Protection answers with a redirect to an SSO page that would
// otherwise pass as a healthy 200.
import { parseArgs } from 'node:util';
import { chromium } from 'playwright';

const { values: target } = parseArgs({
  options: { web: { type: 'string' }, admin: { type: 'string' }, api: { type: 'string' } },
});
for (const k of ['web', 'admin', 'api']) {
  if (!target[k]) {
    console.error(`missing --${k} <url>`);
    process.exit(2);
  }
  target[k] = target[k].replace(/\/+$/, '');
}

// Public, read-only routes only. `text` must appear in the rendered page.
const PAGES = [
  { base: 'web', path: '/', text: 'Your look.' },
  { base: 'web', path: '/how-it-works', text: 'How SMOMO works' },
  { base: 'web', path: '/download', text: 'SMOMO, on your phone.' },
  { base: 'web', path: '/login', text: 'Welcome back' },
  { base: 'admin', path: '/login', text: 'Sign in' },
];

const failures = [];
const fail = (what, why) => {
  failures.push(`${what}: ${why}`);
  console.log(`  FAIL ${what}: ${why}`);
};
const pass = (what) => console.log(`  ok   ${what}`);

async function checkApi() {
  const health = `${target.api}/v1/health`;
  try {
    const res = await fetch(health);
    const body = await res.json().catch(() => null);
    if (res.ok && body?.ok === true && body?.service === 'smomo-api') pass(health);
    else fail(health, `status ${res.status}, body ${JSON.stringify(body)?.slice(0, 120)}`);
  } catch (e) {
    fail(health, e.message);
  }

  // Exercises the runtime Supabase env, which /health does not touch.
  const listing = `${target.api}/v1/public/hairdressers?limit=1`;
  try {
    const res = await fetch(listing);
    const body = await res.json().catch(() => null);
    if (res.ok && Array.isArray(body?.items)) pass(`${listing} (${body.total} total)`);
    else fail(listing, `status ${res.status}, body ${JSON.stringify(body)?.slice(0, 120)}`);
  } catch (e) {
    fail(listing, e.message);
  }
}

async function checkPages() {
  const browser = await chromium.launch();
  try {
    for (const { base, path, text } of PAGES) {
      const url = `${target[base]}${path}`;
      const page = await browser.newPage();
      const errors = [];
      page.on('pageerror', (e) => errors.push(e.message));
      page.on('console', (m) => m.type() === 'error' && errors.push(m.text()));
      try {
        const res = await page.goto(url, { waitUntil: 'networkidle', timeout: 30_000 });
        const landed = new URL(page.url());
        if (landed.host !== new URL(target[base]).host) {
          fail(url, `redirected off-host to ${landed.origin} (Deployment Protection?)`);
        } else if (!res || res.status() >= 400) {
          fail(url, `status ${res?.status()}`);
        } else if (!(await page.getByText(text, { exact: false }).first().isVisible())) {
          fail(url, `expected text "${text}" not visible`);
        } else if (errors.length) {
          fail(url, `console errors: ${errors.slice(0, 3).join(' | ')}`);
        } else {
          pass(url);
        }
      } catch (e) {
        fail(url, e.message.split('\n')[0]);
      } finally {
        await page.close();
      }
    }
  } finally {
    await browser.close();
  }
}

console.log(`Smoke: web=${target.web} admin=${target.admin} api=${target.api}`);
await checkApi();
await checkPages();

if (failures.length) {
  console.log(`\n${failures.length} check(s) failed`);
  process.exit(1);
}
console.log('\nAll checks passed');
