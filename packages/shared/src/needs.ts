/**
 * Optional needs a client can ask for on a request. Each one says what the client wants from the
 * appointment, never a condition the client has: SMOMO caters to these, and asking is optional.
 *
 * The keys are also checked by the database (booking_requests_needs_known), so a new need is
 * added in both places.
 */
export const REQUEST_NEEDS = [
  { key: 'fragrance_free', label: 'Fragrance-free products' },
  { key: 'sensitive_skin', label: 'Products for sensitive skin' },
  { key: 'patch_test', label: 'A patch test first' },
  { key: 'gentle', label: 'A gentle hand' },
  { key: 'latex_free', label: 'Latex-free gloves' },
] as const;

export type RequestNeed = (typeof REQUEST_NEEDS)[number]['key'];

export const REQUEST_NEED_KEYS = REQUEST_NEEDS.map((n) => n.key) as [RequestNeed, ...RequestNeed[]];

const LABEL = new Map<string, string>(REQUEST_NEEDS.map((n) => [n.key, n.label]));

/** The label for a need key; unknown keys (from a newer app version) come back as-is. */
export function needLabel(key: string): string {
  return LABEL.get(key) ?? key;
}

/** "Meets all 3 of your needs", "Meets 1 of your 2 needs", or null when none were asked for. */
export function needsMetSummary(asked: readonly string[], met: readonly string[]): string | null {
  if (!asked.length) return null;
  const n = met.filter((m) => asked.includes(m)).length;
  if (n === asked.length) return asked.length === 1 ? 'Meets your need' : `Meets all ${asked.length} of your needs`;
  if (n === 0) return 'Didn’t say it meets your needs';
  return `Meets ${n} of your ${asked.length} needs`;
}

/** "Was this the look?" answers, stored on the client's review. */
export const LOOK_MATCH = [
  { key: 'yes', label: 'Yes' },
  { key: 'close', label: 'Close' },
  { key: 'no', label: 'No' },
] as const;
export type LookMatch = (typeof LOOK_MATCH)[number]['key'];
