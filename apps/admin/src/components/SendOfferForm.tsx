'use client';

import { useState, useTransition } from 'react';

import { needLabel } from '@smomo/shared';

import { sendOffer } from '@/app/(console)/offers/actions';

/**
 * Inline offer form, opened from a feed row.
 *
 * Prefilled with the client's stated maximum where there is one: that is the number the
 * pro is most likely to send, and it saves retyping. Collapsed by default so a feed of
 * twenty requests is a readable list rather than twenty forms.
 */
export function SendOfferForm({
  requestId,
  suggested,
  needs = [],
}: {
  requestId: string;
  suggested: number | null;
  /** What the client asked for. The pro ticks the ones this offer meets. */
  needs?: string[];
}) {
  const [open, setOpen] = useState(false);
  const [price, setPrice] = useState(suggested != null ? String(suggested) : '');
  const [message, setMessage] = useState('');
  const [met, setMet] = useState<string[]>([]);
  const [error, setError] = useState<string>();
  const [pending, startTransition] = useTransition();

  if (!open) {
    return (
      <button type="button" className="btn-console btn-console-primary" onClick={() => setOpen(true)}>
        Send offer
      </button>
    );
  }

  const submit = () => {
    setError(undefined);
    const data = new FormData();
    data.set('requestId', requestId);
    data.set('price', price);
    data.set('message', message);
    for (const n of met) data.append('needsMet', n);
    startTransition(async () => {
      const result = await sendOffer(data);
      if (result.ok) setOpen(false);
      else setError(result.error);
    });
  };

  return (
    <div className="flex min-w-[20rem] flex-col gap-2">
      <div className="flex gap-2">
        <label className="field">
          <span className="text-xs font-medium text-text">Your price (R)</span>
          <input
            className="input tnum w-28"
            inputMode="numeric"
            value={price}
            onChange={(e) => setPrice(e.target.value)}
            autoFocus
          />
        </label>
        <label className="field flex-1">
          <span className="text-xs font-medium text-text">Message (optional)</span>
          <input
            className="input"
            value={message}
            onChange={(e) => setMessage(e.target.value)}
            placeholder="What's included, when you're free"
          />
        </label>
      </div>
      {needs.length ? (
        <fieldset className="field">
          <legend className="text-xs font-medium text-text">The client asked for these. Tick the ones this offer includes:</legend>
          <div className="flex flex-col gap-1">
            {needs.map((n) => (
              <label key={n} className="flex items-center gap-2 text-sm">
                <input
                  type="checkbox"
                  checked={met.includes(n)}
                  onChange={(e) => setMet((cur) => (e.target.checked ? [...cur, n] : cur.filter((x) => x !== n)))}
                />
                {needLabel(n)}
              </label>
            ))}
          </div>
        </fieldset>
      ) : null}
      {error ? (
        <p className="text-xs text-danger" role="alert">
          {error}
        </p>
      ) : null}
      <div className="flex gap-2">
        <button
          type="button"
          className="btn-console btn-console-primary"
          disabled={pending || !price.trim()}
          onClick={submit}
        >
          {pending ? 'Sending…' : 'Send offer'}
        </button>
        <button
          type="button"
          className="btn-console"
          disabled={pending}
          onClick={() => {
            setOpen(false);
            setError(undefined);
          }}
        >
          Cancel
        </button>
      </div>
    </div>
  );
}
