import { useEffect, useState, type CSSProperties } from 'react';

/**
 * Positioning for the guided tour (./Tour.tsx): find the part of the page a step points at,
 * follow it while the page moves, and place the card beside it. Kept apart from the
 * component so the maths can be read on its own.
 */
export type Box = { left: number; top: number; width: number; height: number };

const PAD = 6;
/** Dims the page. Ink at 55%, from the design tokens so it follows a token change. */
export const SCRIM = 'color-mix(in srgb, var(--color-ink) 55%, transparent)';

/** The first element that matches and is on the screen (the desktop menu and the phone tab bar carry the same markers). */
export function findVisible(selector?: string): HTMLElement | null {
  if (!selector || typeof document === 'undefined') return null;
  for (const el of document.querySelectorAll<HTMLElement>(selector)) {
    const r = el.getBoundingClientRect();
    if (r.width > 0 && r.height > 0 && getComputedStyle(el).visibility !== 'hidden') return el;
  }
  return null;
}

const sameBox = (a: Box | null, b: Box | null) =>
  a === b || (!!a && !!b && a.left === b.left && a.top === b.top && a.width === b.width && a.height === b.height);

/**
 * Follows the target while the page moves, loads or resizes, and scrolls it into view once.
 * `stepKey` changes on each step; null means the tour is closed.
 */
export function useTargetBox(target: string | undefined, stepKey: unknown): Box | null {
  const [box, setBox] = useState<Box | null>(null);
  useEffect(() => {
    if (stepKey == null) {
      setBox(null);
      return;
    }
    let raf = 0;
    let scrolled = false;
    const reduce = window.matchMedia('(prefers-reduced-motion: reduce)').matches;
    const tick = () => {
      const el = findVisible(target);
      if (el) {
        const r = el.getBoundingClientRect();
        if (!scrolled && (r.top < 0 || r.bottom > window.innerHeight)) {
          scrolled = true;
          el.scrollIntoView({ block: 'center', behavior: reduce ? 'auto' : 'smooth' });
        }
        const next = { left: r.left, top: r.top, width: r.width, height: r.height };
        setBox((prev) => (sameBox(prev, next) ? prev : next));
      } else {
        setBox((prev) => (prev === null ? prev : null));
      }
      raf = requestAnimationFrame(tick);
    };
    tick();
    return () => cancelAnimationFrame(raf);
  }, [target, stepKey]);
  return box;
}

/** Where the card goes: beside the target on the side with more room, or centred when there is no target. */
export function placeCard(box: Box | null, vw: number, vh: number, maxWidth = 400): CSSProperties {
  const width = Math.min(maxWidth, vw - 24);
  const place: CSSProperties = { width };
  if (box) {
    place.left = Math.min(Math.max(box.left + box.width / 2 - width / 2, 12), vw - width - 12);
    if (box.top + box.height / 2 < vh / 2) {
      place.top = box.top + box.height + PAD + 14;
      place.maxHeight = vh - (place.top as number) - 12;
    } else {
      place.bottom = vh - box.top + PAD + 14;
      place.maxHeight = box.top - PAD - 26;
    }
  } else {
    place.left = (vw - width) / 2;
    place.top = '50%';
    place.transform = 'translateY(-50%)';
    place.maxHeight = vh - 24;
  }
  return place;
}

/** The lime ring round the target. Its very wide shadow dims everything else. */
export function spotStyle(box: Box): CSSProperties {
  return {
    left: box.left - PAD,
    top: box.top - PAD,
    width: box.width + PAD * 2,
    height: box.height + PAD * 2,
    borderRadius: 18,
    boxShadow: `0 0 0 3px var(--color-lime), 0 0 0 9999px ${SCRIM}`,
  };
}

/** Keeps keyboard focus inside the card while it is open. */
export function trapTab(e: React.KeyboardEvent, card: HTMLElement | null) {
  if (e.key !== 'Tab' || !card) return;
  const items = [...card.querySelectorAll<HTMLElement>('a[href], button:not([disabled])')];
  if (!items.length) return;
  const first = items[0];
  const end = items[items.length - 1];
  if (e.shiftKey && (document.activeElement === first || document.activeElement === card)) {
    e.preventDefault();
    end.focus();
  } else if (!e.shiftKey && document.activeElement === end) {
    e.preventDefault();
    first.focus();
  }
}
