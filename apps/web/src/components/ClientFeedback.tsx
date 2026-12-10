'use client';

import { useMutation } from '@tanstack/react-query';
import { useState, type ReactNode } from 'react';

import { LOOK_MATCH, type LookMatch } from '@smomo/shared';

import { Card, StarIcon } from '@/components/ui';
import { api } from '@/lib/api';

/**
 * The client's review of a finished appointment: stars, "Was this the look?" and a comment.
 * Used on the booking page and in the day-after card on Home, so both ask the same things.
 *
 * With a reference photo from the request, the question is about that look. Without one it
 * asks whether they got what they asked for; the answer is stored the same way (look_match).
 */
export function ClientFeedback({
  bookingId,
  practitionerId,
  title = 'Leave a review',
  intro = 'How was your experience with this provider?',
  lookImageUrl,
  onDone,
  extraAction,
}: {
  bookingId: string;
  practitionerId: string;
  title?: string;
  intro?: ReactNode;
  lookImageUrl?: string | null;
  onDone: () => void;
  /** A second button beside Submit, for example "Not now" on Home. */
  extraAction?: ReactNode;
}) {
  const [rating, setRating] = useState(5);
  const [lookMatch, setLookMatch] = useState<LookMatch | null>(null);
  const [comment, setComment] = useState('');
  const [error, setError] = useState<string>();

  const submit = useMutation({
    mutationFn: () =>
      api.reviews.client({
        bookingId,
        practitionerId,
        rating,
        comment: comment.trim() || undefined,
        lookMatch: lookMatch ?? undefined,
      }),
    onSuccess: onDone,
    onError: (e: Error) => setError(e.message || 'Could not submit review'),
  });

  return (
    <Card className="space-y-4">
      <div>
        <p className="font-medium">{title}</p>
        <p className="text-sm text-text-muted">{intro}</p>
      </div>
      <div className="flex gap-1">
        {[1, 2, 3, 4, 5].map((n) => (
          <button
            key={n}
            type="button"
            onClick={() => setRating(n)}
            aria-label={`${n} star${n === 1 ? '' : 's'}`}
            aria-pressed={n <= rating}
            className={`p-1 ${n <= rating ? 'text-star' : 'text-text-faint'}`}
          >
            <StarIcon size={30} />
          </button>
        ))}
      </div>

      <div className="field">
        <span className="font-medium text-text">{lookImageUrl ? 'Was this the look?' : 'Did you get what you asked for?'}</span>
        <div className="flex items-center gap-3">
          {lookImageUrl ? (
            // eslint-disable-next-line @next/next/no-img-element
            <img src={lookImageUrl} alt="The look you asked for" className="h-16 w-16 shrink-0 rounded-2xl object-cover" />
          ) : null}
          <div role="radiogroup" aria-label={lookImageUrl ? 'Was this the look?' : 'Did you get what you asked for?'} className="segmented flex-1">
            {LOOK_MATCH.map((o) => (
              <button key={o.key} type="button" role="radio" aria-checked={lookMatch === o.key} onClick={() => setLookMatch(o.key)}>
                {o.label}
              </button>
            ))}
          </div>
        </div>
      </div>

      <input
        placeholder="Tell others about your experience (optional)"
        aria-label="Comment (optional)"
        className="input w-full"
        value={comment}
        onChange={(e) => setComment(e.target.value)}
      />
      {error ? <p className="text-sm text-danger">{error}</p> : null}
      <div className="flex gap-2">
        <button onClick={() => submit.mutate()} disabled={submit.isPending} className="btn btn-primary flex-1">
          {submit.isPending ? 'Submitting…' : 'Submit review'}
        </button>
        {extraAction}
      </div>
    </Card>
  );
}
