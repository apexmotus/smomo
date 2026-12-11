import { track as vercelTrack } from '@vercel/analytics';

/**
 * Every product event the site sends, with the properties each one carries. One list, so
 * the names stay consistent and the Web Analytics "Events" view reads as a funnel:
 * Search → Request Started → Request Created → Offer Accepted.
 *
 * Custom events are a Vercel Pro feature. On Hobby the call is accepted and dropped, so
 * these start reporting the day the team upgrades, with no code change. Properties must
 * never carry personal data (names, emails, addresses, free text).
 */
type Events = {
  Search: { category: string; city: string };
  'Request Started': { source: 'pro_profile' | 'landing'; category: string };
  'Request Created': { category: string; mode: string; targeted: boolean };
  'Offer Accepted': Record<string, never>;
  'Signed Up': Record<string, never>;
  'App Downloaded': { version: string };
};

export type EventName = keyof Events;
export type EventProps<E extends EventName> = Events[E];

export function track<E extends EventName>(event: E, props: EventProps<E>): void {
  vercelTrack(event, props);
}
