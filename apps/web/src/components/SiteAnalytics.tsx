'use client';

import { Analytics, type BeforeSendEvent } from '@vercel/analytics/next';
import { SpeedInsights } from '@vercel/speed-insights/next';

/**
 * Drops the query string from every pageview and event before it leaves the browser, so
 * analytics never collects ids or free text that ride in URLs (`?target=<uuid>`, search
 * terms). Only campaign tags survive, because they answer "where did this visit come from".
 */
function stripQuery(event: BeforeSendEvent): BeforeSendEvent {
  const url = new URL(event.url);
  const kept = new URLSearchParams();
  url.searchParams.forEach((value, key) => {
    if (key.startsWith('utm_')) kept.set(key, value);
  });
  url.search = kept.toString();
  return { ...event, url: url.toString() };
}

/** Vercel Web Analytics (traffic, referrers, custom events) and Speed Insights. */
export function SiteAnalytics() {
  return (
    <>
      <Analytics beforeSend={stripQuery} />
      <SpeedInsights />
    </>
  );
}
