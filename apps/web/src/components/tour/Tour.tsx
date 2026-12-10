'use client';

import Link from 'next/link';
import { usePathname } from 'next/navigation';
import { useCallback, useEffect, useRef, useState } from 'react';

import { useMe } from '@/lib/use-me';

import { TOURS, type TourRole, type TourStep } from './steps';
import { SCRIM, findVisible, placeCard, spotStyle, trapTab, useTargetBox } from './tour-core';

/** Set when a new account finishes (or skips) Profile: open the tour once, on the next app screen. */
const START_KEY = 'smomo:tour-start';
/** The role chosen at sign-up. A new pro isn't a pro in the data until they save their studio. */
const ROLE_KEY = 'smomo:tour-role';
/** The "Help" button sends this event to open the tour again. */
const OPEN_EVENT = 'smomo:tour';

/** Storage can throw (private mode, blocked site data). The tour is optional, so it fails quietly. */
function store(kind: 'session' | 'local', key: string, value?: string | null): string | null {
  try {
    const s = kind === 'session' ? sessionStorage : localStorage;
    if (value === undefined) return s.getItem(key);
    if (value === null) s.removeItem(key);
    else s.setItem(key, value);
  } catch {
    /* ignore */
  }
  return null;
}

/** Called by sign-up: remember the role for the tour's wording. */
export function rememberTourRole(role: TourRole) {
  store('local', ROLE_KEY, role);
}

/** Called when a new account leaves Profile: the next app screen opens the tour. */
export function queueTour() {
  store('session', START_KEY, store('local', ROLE_KEY) === 'pro' ? 'pro' : 'client');
}

export function openTour() {
  window.dispatchEvent(new Event(OPEN_EVENT));
}

/**
 * A short guided tour of the signed-in app. It points at one part of the screen at a time and
 * says what it does. It opens by itself once, after a new account's first visit to Profile,
 * and again from the "Help" button.
 */
export function Tour() {
  const me = useMe();
  const pathname = usePathname();
  const [run, setRun] = useState<{ steps: TourStep[] } | null>(null);
  const [i, setI] = useState(0);
  const card = useRef<HTMLDivElement>(null);
  const returnFocus = useRef<HTMLElement | null>(null);

  const isPro = !!me.data?.profile?.is_practitioner;

  const start = useCallback((role: TourRole) => {
    // Steps whose part isn't on this screen (or this screen size) are left out.
    const steps = TOURS[role].filter((s) => !s.needsTarget || findVisible(s.target));
    returnFocus.current = document.activeElement as HTMLElement | null;
    setI(0);
    setRun({ steps });
  }, []);

  // Once, on the first app screen after Profile. The layout stays mounted between pages, so
  // this checks on every navigation rather than only on mount.
  useEffect(() => {
    if (pathname.startsWith('/app/profile')) return;
    const role = store('session', START_KEY);
    if (role !== 'client' && role !== 'pro') return;
    store('session', START_KEY, null);
    // Let the screen draw before pointing at it.
    const t = setTimeout(() => start(role), 400);
    return () => clearTimeout(t);
  }, [pathname, start]);

  // Again, from the Help button.
  useEffect(() => {
    const open = () => start(isPro || store('local', ROLE_KEY) === 'pro' ? 'pro' : 'client');
    window.addEventListener(OPEN_EVENT, open);
    return () => window.removeEventListener(OPEN_EVENT, open);
  }, [isPro, start]);

  const step = run?.steps[i];
  const last = !!run && i === run.steps.length - 1;

  const close = useCallback(() => {
    setRun(null);
    returnFocus.current?.focus?.();
  }, []);

  // Keep the ring on its target while the page moves, loads or resizes.
  const box = useTargetBox(step?.target, step ?? null);

  // Move focus to the card on each step so screen readers read it.
  useEffect(() => {
    if (step) card.current?.focus();
  }, [step]);

  if (!run || !step) return null;

  const onKeyDown = (e: React.KeyboardEvent) => {
    if (e.key === 'Escape') {
      e.preventDefault();
      close();
      return;
    }
    trapTab(e, card.current);
  };

  const place = placeCard(box, window.innerWidth, window.innerHeight);

  return (
    <div>
      {/* Blocks the page while the tour is open. Without a target it also dims the page. */}
      <div className="fixed inset-0 z-[70]" style={box ? undefined : { background: SCRIM }} aria-hidden />
      {box ? <div aria-hidden className="pointer-events-none fixed z-[71]" style={spotStyle(box)} /> : null}

      <div
        ref={card}
        role="dialog"
        aria-modal="true"
        aria-labelledby="tour-title"
        aria-describedby="tour-body"
        tabIndex={-1}
        onKeyDown={onKeyDown}
        className="fixed z-[72] overflow-auto rounded-3xl border border-border bg-card p-5 text-text shadow-2xl outline-none"
        style={place}
      >
        <div className="flex items-center justify-between gap-3">
          <p className="text-xs font-medium text-text-muted" aria-live="polite">
            Step {i + 1} of {run.steps.length}
          </p>
          <button type="button" onClick={close} className="text-sm font-medium text-text-muted underline underline-offset-4 hover:text-text">
            Skip tour
          </button>
        </div>

        <h2 id="tour-title" className="mt-2 text-2xl">
          {step.title}
        </h2>
        <div id="tour-body" className="mt-2 space-y-1.5 text-[15px] leading-snug">
          {step.body.map((line) => (
            <p key={line}>{line}</p>
          ))}
        </div>
        {step.open && !box ? (
          <p className="mt-3 text-sm">
            <Link href={step.open.href} onClick={close} className="font-medium text-primary-700 underline underline-offset-4">
              {step.open.label}
            </Link>
          </p>
        ) : null}

        <div className="mt-4 flex items-center gap-2">
          <span className="mr-auto flex gap-1" aria-hidden>
            {run.steps.map((s, n) => (
              <span key={s.key} className={`h-1.5 rounded-full ${n === i ? 'w-4 bg-primary-700' : 'w-1.5 bg-border'}`} />
            ))}
          </span>
          {i > 0 ? (
            <button type="button" onClick={() => setI(i - 1)} className="btn btn-outline">
              Back
            </button>
          ) : null}
          <button type="button" onClick={() => (last ? close() : setI(i + 1))} className="btn btn-primary">
            {last ? 'Start using SMOMO' : i === 0 ? 'Show me' : 'Next'}
          </button>
        </div>
      </div>
    </div>
  );
}
