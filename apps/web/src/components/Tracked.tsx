'use client';

import Link from 'next/link';
import type { ComponentProps } from 'react';

import { track, type EventName, type EventProps } from '@/lib/analytics';

type Tracking<E extends EventName> = { event: E; eventProps: EventProps<E> };

/**
 * A `next/link` that records an analytics event when clicked, so a server component can
 * track its call-to-action without becoming a client component itself.
 */
export function TrackedLink<E extends EventName>({
  event,
  eventProps,
  onClick,
  ...rest
}: ComponentProps<typeof Link> & Tracking<E>) {
  return (
    <Link
      {...rest}
      onClick={(e) => {
        track(event, eventProps);
        onClick?.(e);
      }}
    />
  );
}

/** The same for a plain `<a>` (external links and downloads). */
export function TrackedAnchor<E extends EventName>({
  event,
  eventProps,
  onClick,
  ...rest
}: ComponentProps<'a'> & Tracking<E>) {
  return (
    <a
      {...rest}
      onClick={(e) => {
        track(event, eventProps);
        onClick?.(e);
      }}
    />
  );
}
