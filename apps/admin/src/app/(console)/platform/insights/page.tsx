import Link from 'next/link';

import { CATEGORIES, CLIENT_BOOKING_MODE_LABEL, categoryLabel, type BookingMode, type ServiceCategory } from '@smomo/shared';

import { createClient } from '@/lib/supabase/server';

export const metadata = { title: 'Insights' };

const RANGES = [
  { key: '30', label: 'Last 30 days', days: 30 },
  { key: '90', label: 'Last 90 days', days: 90 },
  { key: 'all', label: 'All time', days: null },
] as const;

const OUTCOME_LABEL: Record<string, string> = {
  open: 'Still open',
  matched: 'Booked',
  expired: 'Expired, no booking',
  cancelled: 'Cancelled by client',
};

/** Where traffic and clicks are measured: the web project's Web Analytics. */
const WEB_ANALYTICS_URL = 'https://vercel.com/apex-dev-3eb17e33/smomo/analytics';

/** Start of the period as an ISO timestamp; the epoch for "all time". */
function periodStart(days: number | null): string {
  return days ? new Date(Date.now() - days * 86_400_000).toISOString() : '1970-01-01T00:00:00Z';
}

const PAGE = 1000;

/**
 * Reads every row of a query in pages. PostgREST caps a response at 1000 rows, and a
 * silently truncated count would be worse than a slow one.
 */
async function all<T>(page: (from: number, to: number) => PromiseLike<{ data: T[] | null; error: unknown }>) {
  const rows: T[] = [];
  for (let from = 0; ; from += PAGE) {
    const { data, error } = await page(from, from + PAGE - 1);
    if (error) throw error;
    rows.push(...(data ?? []));
    if (!data || data.length < PAGE) return rows;
  }
}

function count<T, K extends string>(rows: T[], key: (r: T) => K) {
  const out = new Map<K, number>();
  for (const r of rows) out.set(key(r), (out.get(key(r)) ?? 0) + 1);
  return [...out.entries()].sort((a, b) => b[1] - a[1]);
}

function pct(part: number, whole: number) {
  return whole ? `${Math.round((part / whole) * 100)}%` : '—';
}

function median(xs: number[]) {
  if (!xs.length) return null;
  const s = [...xs].sort((a, b) => a - b);
  const m = Math.floor(s.length / 2);
  return s.length % 2 ? s[m] : (s[m - 1] + s[m]) / 2;
}

function duration(minutes: number | null) {
  if (minutes === null) return '—';
  if (minutes < 60) return `${Math.round(minutes)} min`;
  if (minutes < 60 * 48) return `${(minutes / 60).toFixed(1)} h`;
  return `${Math.round(minutes / 60 / 24)} days`;
}

function Section({ id, title, sub, children }: { id: string; title: string; sub?: string; children: React.ReactNode }) {
  return (
    <section aria-labelledby={id} className="space-y-3">
      <div>
        <h2 id={id} className="text-sm font-semibold uppercase tracking-[0.06em] text-text-muted">
          {title}
        </h2>
        {sub ? <p className="mt-0.5 text-xs text-text-muted">{sub}</p> : null}
      </div>
      {children}
    </section>
  );
}

function Stat({ label, value, sub }: { label: string; value: string; sub?: string }) {
  return (
    <div className="panel">
      <div className="stat">
        <p className="stat-label">{label}</p>
        <p className="stat-value tnum">{value}</p>
        {sub ? <p className="mt-0.5 text-xs text-text-muted">{sub}</p> : null}
      </div>
    </div>
  );
}

/** A labelled count with a bar scaled to the largest row, so the ranking reads at a glance. */
function Bars({ rows, total }: { rows: [string, number][]; total: number }) {
  const max = Math.max(1, ...rows.map(([, n]) => n));
  if (!rows.length) return <p className="panel-body text-sm text-text-muted">Nothing in this period yet.</p>;
  return (
    <ul className="panel-body space-y-2.5">
      {rows.map(([label, n]) => (
        <li key={label} className="grid grid-cols-[9rem_1fr_5.5rem] items-center gap-3 text-sm">
          <span className="truncate">{label}</span>
          <span className="h-2 rounded-full bg-card-muted" aria-hidden>
            <span className="block h-2 rounded-full bg-primary" style={{ width: `${(n / max) * 100}%` }} />
          </span>
          <span className="tnum text-right text-text-muted">
            {n} · {pct(n, total)}
          </span>
        </li>
      ))}
    </ul>
  );
}

/**
 * What people use SMOMO for, from what the marketplace itself records: which services are
 * requested, how they want to be served, and how far a request gets (offer, booking,
 * completed). Traffic and clicks are measured separately, in Vercel Web Analytics.
 *
 * Read with the staff member's own session: `is_admin()` in each table's RLS is what makes
 * every row visible here, exactly as on the Platform page. Rows are aggregated in memory,
 * which is fine at this size; move it into a SQL function once requests reach the tens of
 * thousands.
 */
export default async function Insights({
  searchParams,
}: {
  searchParams: Promise<{ range?: string }>;
}) {
  const { range: raw } = await searchParams;
  const range = RANGES.find((r) => r.key === raw) ?? RANGES[1];
  const from = periodStart(range.days);

  const supabase = await createClient();

  const [requests, offers, bookings, signups] = await Promise.all([
    all((a, b) =>
      supabase
        .from('booking_requests')
        .select('id, category, booking_mode, status, target_practitioner_id, city, created_at')
        .gte('created_at', from)
        .order('created_at')
        .range(a, b),
    ),
    all((a, b) =>
      supabase
        .from('request_offers')
        .select('request_id, created_at')
        .gte('created_at', from)
        .order('created_at')
        .range(a, b),
    ),
    all((a, b) =>
      supabase
        .from('bookings')
        .select('request_id, category, status, created_at')
        .gte('created_at', from)
        .order('created_at')
        .range(a, b),
    ),
    all((a, b) =>
      supabase
        .from('profiles')
        .select('is_practitioner, created_at')
        .gte('created_at', from)
        .order('created_at')
        .range(a, b),
    ),
  ]);

  // How far each request got.
  const firstOffer = new Map<string, string>();
  for (const o of offers) if (!firstOffer.has(o.request_id)) firstOffer.set(o.request_id, o.created_at);
  const bookingByRequest = new Map(bookings.filter((b) => b.request_id).map((b) => [b.request_id!, b]));

  const total = requests.length;
  const withOffer = requests.filter((r) => firstOffer.has(r.id)).length;
  const booked = requests.filter((r) => bookingByRequest.has(r.id)).length;
  const completed = requests.filter((r) => bookingByRequest.get(r.id)?.status === 'completed').length;

  const waits = requests.flatMap((r) => {
    const at = firstOffer.get(r.id);
    return at ? [(Date.parse(at) - Date.parse(r.created_at)) / 60_000] : [];
  });

  const byCategory = count(requests, (r) => categoryLabel(r.category as ServiceCategory));
  const byMode = count(requests, (r) => CLIENT_BOOKING_MODE_LABEL[r.booking_mode as BookingMode] ?? r.booking_mode);
  const byTarget = count(requests, (r) => (r.target_practitioner_id ? 'Sent to one pro' : 'Open to all pros'));
  const byCity = count(requests, (r) => r.city?.trim() || 'Not given').slice(0, 8);
  const byOutcome = count(requests, (r) => OUTCOME_LABEL[r.status] ?? r.status);

  // Per category: how often a request in it turns into a booking.
  const conversion = CATEGORIES.map(({ value, label }) => {
    const inCat = requests.filter((r) => r.category === value);
    return {
      label,
      requests: inCat.length,
      offered: inCat.filter((r) => firstOffer.has(r.id)).length,
      booked: inCat.filter((r) => bookingByRequest.has(r.id)).length,
    };
  }).sort((a, b) => b.requests - a.requests);

  const newClients = signups.filter((p) => !p.is_practitioner).length;
  const newPros = signups.length - newClients;

  return (
    <div className="space-y-6">
      <div className="flex flex-wrap items-end justify-between gap-3">
        <div>
          <h1 className="text-2xl font-semibold">Insights</h1>
          <p className="mt-1 text-sm text-text-muted">What people come to SMOMO for, and how far they get.</p>
        </div>
        <nav aria-label="Period" className="flex flex-wrap gap-1.5">
          {RANGES.map((r) => (
            <Link
              key={r.key}
              href={r.key === '90' ? '/platform/insights' : `/platform/insights?range=${r.key}`}
              className="btn-console"
              aria-current={range.key === r.key ? 'page' : undefined}
              style={range.key === r.key ? { borderColor: 'var(--color-text)' } : undefined}
            >
              {r.label}
            </Link>
          ))}
        </nav>
      </div>

      <Section id="funnel" title="From request to booking" sub="Of the requests posted in this period.">
        <div className="grid gap-3 sm:grid-cols-2 lg:grid-cols-5">
          <Stat label="Requests" value={String(total)} />
          <Stat label="Got an offer" value={String(withOffer)} sub={pct(withOffer, total)} />
          <Stat label="Booked" value={String(booked)} sub={pct(booked, total)} />
          <Stat label="Completed" value={String(completed)} sub={pct(completed, total)} />
          <Stat label="First offer" value={duration(median(waits))} sub="Median wait" />
        </div>
      </Section>

      <div className="grid gap-6 lg:grid-cols-2">
        <Section id="services" title="What they ask for">
          <div className="panel">
            <Bars rows={byCategory} total={total} />
          </div>
        </Section>

        <Section id="outcomes" title="How requests end">
          <div className="panel">
            <Bars rows={byOutcome} total={total} />
          </div>
        </Section>

        <Section id="where" title="Where they want it">
          <div className="panel">
            <Bars rows={byMode} total={total} />
            <div className="border-t border-border" />
            <Bars rows={byTarget} total={total} />
          </div>
        </Section>

        <Section id="cities" title="Top cities">
          <div className="panel">
            <Bars rows={byCity} total={total} />
          </div>
        </Section>
      </div>

      <Section id="conversion" title="By service" sub="Which services find a pro, and which stall.">
        <div className="panel overflow-x-auto">
          <table className="table">
            <thead>
              <tr>
                <th>Service</th>
                <th className="text-right">Requests</th>
                <th className="text-right">Got an offer</th>
                <th className="text-right">Booked</th>
              </tr>
            </thead>
            <tbody>
              {conversion.map((c) => (
                <tr key={c.label}>
                  <td>{c.label}</td>
                  <td className="text-right">{c.requests}</td>
                  <td className="text-right">
                    {c.offered} <span className="text-text-muted">({pct(c.offered, c.requests)})</span>
                  </td>
                  <td className="text-right">
                    {c.booked} <span className="text-text-muted">({pct(c.booked, c.requests)})</span>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </Section>

      <Section id="growth" title="New accounts">
        <div className="grid gap-3 sm:grid-cols-2">
          <Stat label="New clients" value={String(newClients)} />
          <Stat label="New pros" value={String(newPros)} />
        </div>
      </Section>

      <div className="panel">
        <div className="panel-body text-sm text-text-muted">
          Website traffic (top pages, where visitors come from, devices) and button clicks are in{' '}
          <a href={WEB_ANALYTICS_URL} target="_blank" rel="noopener noreferrer" className="underline">
            Vercel Web Analytics
          </a>
          . The mobile app is not measured there; its usage shows up here through the requests it creates.
        </div>
      </div>
    </div>
  );
}
