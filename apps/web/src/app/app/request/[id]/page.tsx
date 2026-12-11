'use client';

import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import Image from 'next/image';
import Link from 'next/link';
import { useParams, useRouter } from 'next/navigation';

import {
  categoryLabel,
  formatBudget,
  formatTimeAgo,
  formatWhen,
  formatZar,
  needLabel,
  needsMetSummary,
  timeLeft,
  type BookingRequest,
} from '@smomo/shared';

import { Avatar, Badge, EmptyState, Skeleton, Stars } from '@/components/ui';
import { categoryImage } from '@/lib/catalog';
import { track } from '@/lib/analytics';
import { api } from '@/lib/api';

export default function RequestDetail() {
  const { id } = useParams<{ id: string }>();
  const router = useRouter();
  const qc = useQueryClient();

  const { data, isLoading } = useQuery({
    queryKey: ['request', id],
    queryFn: () => api.requests.get(id),
    refetchInterval: 8000,
  });

  const isOpenNow = data?.request?.status === 'open';
  const reach = useQuery({
    queryKey: ['request-reach', id],
    queryFn: () => api.requests.reach(id),
    // Pros go on and offline, so the count is kept current while the request is open.
    enabled: isOpenNow && !data?.request?.target_practitioner_id,
    refetchInterval: 30000,
  });

  const accept = useMutation({
    mutationFn: (offerId: string) => api.offers.accept(offerId),
    onSuccess: (res) => {
      track('Offer Accepted', {});
      qc.invalidateQueries({ queryKey: ['my-bookings'] });
      router.push(`/app/booking/${res.bookingId}`);
    },
  });

  const cancel = useMutation({
    mutationFn: () => api.requests.cancel(id),
    onSuccess: () => {
      qc.invalidateQueries({ queryKey: ['request', id] });
      qc.invalidateQueries({ queryKey: ['my-requests'] });
      router.push('/app');
    },
  });

  if (isLoading)
    return (
      <div className="mx-auto flex max-w-2xl flex-col gap-3">
        <Skeleton className="h-48" />
        <Skeleton className="h-32" />
      </div>
    );
  const request = data?.request;
  if (!request)
    return (
      <div className="mx-auto max-w-2xl">
        <EmptyState title="Request not found" action={<Link href="/app" className="btn btn-outline">Back to home</Link>} />
      </div>
    );
  const isOpen = request.status === 'open';
  const offers = data?.offers ?? [];

  return (
    <div className="mx-auto flex max-w-2xl flex-col gap-5">
      <section className="overflow-hidden rounded-[32px] bg-primary-950 text-white">
        <div className="flex items-start gap-4 p-6 sm:p-8">
          <Image src={categoryImage(request.category)} alt="" width={72} height={72} className="h-[72px] w-[72px] rounded-2xl object-cover" />
          <div className="min-w-0 flex-1">
            <div className="flex flex-wrap items-center gap-2">
              <span className={`rounded-full px-3 py-1 text-xs font-medium ${isOpen ? 'bg-primary text-white' : 'bg-primary-900 text-primary-200'}`}>
                {isOpen ? `Open · ${timeLeft(request.expires_at)}` : request.status}
              </span>
            </div>
            <h1 className="mt-3 text-4xl">{categoryLabel(request.category)}</h1>
            <p className="mt-1 text-primary-300">
              {formatWhen(request.scheduled_at)}
              {formatBudget(request.budget_min, request.budget_max) ? ` · ${formatBudget(request.budget_min, request.budget_max)}` : ''}
            </p>
          </div>
        </div>
        {request.description ? (
          <p className="border-t border-primary-900 px-6 py-5 text-primary-100 sm:px-8">{request.description}</p>
        ) : null}
        {request.needs.length || request.needs_note ? (
          <div className="border-t border-primary-900 px-6 py-5 sm:px-8">
            <p className="text-sm text-primary-300">You asked for</p>
            <div className="mt-2 flex flex-wrap gap-2">
              {request.needs.map((n) => (
                <span key={n} className="rounded-full bg-primary-900 px-3 py-1 text-sm text-primary-100">
                  {needLabel(n)}
                </span>
              ))}
            </div>
            {request.needs_note ? <p className="mt-2 text-sm text-primary-100">{request.needs_note}</p> : null}
          </div>
        ) : null}
      </section>

      <Progress request={request} offers={offers.length} reach={reach.data?.pros ?? null} />

      <section aria-live="polite">
        <div className="flex items-baseline justify-between">
          <h2 className="text-3xl">Offers</h2>
          <span className="tnum text-sm text-text-muted">{offers.length} received</span>
        </div>


        <div className="mt-4 flex flex-col gap-3">
          {offers.map((o) => {
            const name = o.practitioner?.business_name ?? o.provider?.full_name ?? 'Pro';
            return (
              <div key={o.id} className="rounded-[24px] border border-border bg-card p-5">
                <div className="flex items-start gap-4">
                  <Avatar name={name} src={o.provider?.avatar_url} size={52} />
                  <div className="min-w-0 flex-1">
                    <div className="flex items-center justify-between gap-2">
                      <span className="truncate font-medium">{name}</span>
                      {o.practitioner?.verification_status === 'verified' ? <Badge tone="success">Verified</Badge> : null}
                    </div>
                    <Stars rating={o.practitioner?.rating ?? null} count={o.practitioner?.rating_count ?? 0} />
                    {needsMetSummary(request.needs, o.needs_met) ? (
                      <p className={`mt-2 text-sm font-medium ${o.needs_met.length >= request.needs.length ? 'text-success' : 'text-text-muted'}`}>
                        {needsMetSummary(request.needs, o.needs_met)}
                        {o.needs_met.length ? (
                          <span className="block font-normal text-text-muted">{o.needs_met.map(needLabel).join(' · ')}</span>
                        ) : null}
                      </p>
                    ) : null}
                    {o.message ? <p className="mt-2 text-text-muted">“{o.message}”</p> : null}
                  </div>
                </div>
                <div className="mt-4 flex items-center justify-between gap-3 border-t border-border pt-4">
                  <span className="tnum font-[family-name:var(--font-heading)] text-3xl text-primary-700">
                    {formatZar(o.offered_price_zar)}
                  </span>
                  <div className="flex gap-2">
                    {o.practitioner_id ? (
                      <Link href={`/app/provider/${o.practitioner_id}`} className="btn btn-outline">
                        Profile
                      </Link>
                    ) : null}
                    {isOpen && o.status === 'pending' ? (
                      <button
                        type="button"
                        onClick={() => accept.mutate(o.id)}
                        disabled={accept.isPending}
                        className="btn btn-primary"
                      >
                        {accept.isPending && accept.variables === o.id ? 'Accepting…' : 'Accept offer'}
                      </button>
                    ) : (
                      <Badge tone={o.status === 'accepted' ? 'success' : 'default'}>{o.status}</Badge>
                    )}
                  </div>
                </div>
              </div>
            );
          })}
        </div>
      </section>

      {isOpen ? (
        <button
          type="button"
          onClick={() => {
            if (confirm('Stop receiving offers for this request?')) cancel.mutate();
          }}
          disabled={cancel.isPending}
          className="btn btn-danger self-center"
        >
          {cancel.isPending ? 'Cancelling…' : 'Cancel request'}
        </button>
      ) : null}
    </div>
  );
}

type Stage = { key: string; state: 'done' | 'now' | 'todo' | 'warn'; title: string; detail?: React.ReactNode };

/**
 * Where the request is, step by step. Every line is from real data: when it was posted, how
 * many pros can see it right now (the same rule as their feed), and the offers so far.
 */
function Progress({ request, offers, reach }: { request: BookingRequest; offers: number; reach: number | null }) {
  const open = request.status === 'open';
  const directed = !!request.target_practitioner_id;
  const stages: Stage[] = [{ key: 'posted', state: 'done', title: 'Posted', detail: formatTimeAgo(request.created_at) }];

  if (directed) {
    stages.push({ key: 'sent', state: 'done', title: 'Sent to the pro you picked' });
  } else if (open && reach === 0) {
    stages.push({
      key: 'sent',
      state: 'warn',
      title: 'No pros nearby are taking requests right now',
      detail: (
        <>
          It stays open for {timeLeft(request.expires_at)}, and pros who come online will see it. You can also{' '}
          <Link href="/app/discover" className="font-medium text-primary-700 underline underline-offset-4">
            browse pros
          </Link>{' '}
          and ask one directly.
        </>
      ),
    });
  } else if (open && reach != null) {
    stages.push({
      key: 'sent',
      state: 'done',
      title: `Sent to ${reach} ${reach === 1 ? 'pro' : 'pros'} nearby`,
      detail: `${categoryLabel(request.category)} pros who are online and work in your area.`,
    });
  } else {
    stages.push({ key: 'sent', state: 'done', title: 'Sent to pros nearby' });
  }

  if (offers > 0) {
    stages.push({ key: 'offers', state: 'done', title: `${offers} ${offers === 1 ? 'offer' : 'offers'} so far` });
  } else {
    stages.push({ key: 'offers', state: open ? 'now' : 'todo', title: open ? 'Waiting for the first offer' : 'No offers came in', detail: open ? 'This page updates on its own.' : undefined });
  }

  if (request.status === 'matched') {
    stages.push({ key: 'booked', state: 'done', title: 'Booked', detail: 'Your booking is on Home.' });
  } else if (request.status === 'expired') {
    stages.push({ key: 'booked', state: 'warn', title: 'Closed without a booking', detail: 'No offer was accepted in time.' });
  } else if (request.status === 'cancelled') {
    stages.push({ key: 'booked', state: 'todo', title: 'You cancelled this request' });
  } else {
    stages.push({
      key: 'booked',
      state: offers > 0 ? 'now' : 'todo',
      title: 'Choose an offer',
      detail: offers > 0 ? `Open for ${timeLeft(request.expires_at)}.` : undefined,
    });
  }

  const dot: Record<Stage['state'], string> = {
    done: 'bg-success',
    now: 'bg-primary',
    todo: 'bg-border',
    warn: 'bg-warning',
  };

  return (
    <section aria-label="Request progress" aria-live="polite" className="rounded-[24px] border border-border bg-card p-5 sm:p-6">
      <ol className="space-y-4">
        {stages.map((st) => (
          <li key={st.key} className="flex gap-3">
            <span className="relative mt-1.5 flex h-3 w-3 shrink-0" aria-hidden>
              {st.state === 'now' ? <span className="pulse-ring absolute inline-flex h-full w-full rounded-full bg-primary" /> : null}
              <span className={`relative inline-flex h-3 w-3 rounded-full ${dot[st.state]}`} />
            </span>
            <div>
              <p className={`font-medium ${st.state === 'todo' ? 'text-text-muted' : ''}`}>{st.title}</p>
              {st.detail ? <p className="text-sm text-text-muted">{st.detail}</p> : null}
            </div>
          </li>
        ))}
      </ol>
      {request.status === 'expired' || request.status === 'cancelled' ? (
        <Link href={`/app/request/new?category=${request.category}`} className="btn btn-primary mt-5">
          Post it again
        </Link>
      ) : null}
    </section>
  );
}
