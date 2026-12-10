import { z } from 'zod';

import { REQUEST_NEED_KEYS } from './needs';

/* ----------------------------- Enums ----------------------------- */
export const zServiceCategory = z.enum([
  'beautician',
  'hairdresser',
  'makeup_artist',
  'nail_technician',
  'tattoo_artist',
]);
export const zBookingMode = z.enum(['studio', 'mobile']);
export const zServiceMode = z.enum(['studio', 'mobile', 'both']);
export const zIdType = z.enum(['sa_id', 'passport']);
export const zRequestNeed = z.enum(REQUEST_NEED_KEYS);

/* ----------------------------- Discovery ----------------------------- */
/**
 * `lat`/`lng` are optional because geolocation can be parked (migration 16): with no
 * geocoder there is no point to search from, and `city` carries the match instead. One of
 * the two has to be there — coordinates or a city — or there is nothing to match on and
 * the RPC returns no rows.
 */
export const zSearchProvidersQuery = z
  .object({
    lat: z.coerce.number().nullable().optional(),
    lng: z.coerce.number().nullable().optional(),
    category: zServiceCategory.optional(),
    mode: zBookingMode.optional(),
    maxKm: z.coerce.number().positive().max(200).default(50),
    city: z.string().trim().max(120).nullable().optional(),
  })
  .refine((v) => (v.lat != null && v.lng != null) || !!v.city?.trim(), {
    path: ['city'],
    message: 'Searching needs either coordinates or a city',
  });
export type SearchProvidersQuery = z.infer<typeof zSearchProvidersQuery>;

/* ----------------------------- Requests ----------------------------- */
export const zCreateRequest = z
  .object({
    category: zServiceCategory,
    bookingMode: zBookingMode,
    // Nullable since migration 16: a request may have only a typed city. The DB refuses a
    // request that has neither, and the refine below says so before it gets that far.
    lat: z.number().nullable().optional(),
    lng: z.number().nullable().optional(),
    description: z.string().max(1000).optional(),
    address: z.string().max(300).optional(),
    /** City/town as typed. Carries matching when there are no coordinates. */
    city: z.string().trim().max(120).nullable().optional(),
    scheduledAt: z.string().datetime().nullable().optional(),
    budgetMin: z.number().nonnegative().nullable().optional(),
    budgetMax: z.number().nonnegative().nullable().optional(),
    imageUrl: z.string().url().nullable().optional(),
    targetPractitionerId: z.string().uuid().nullable().optional(),
    consent: z.boolean().default(false),
    expiresMinutes: z.number().int().positive().max(1440).default(30),
    /** Optional. What the client wants from the appointment, never a condition they have. */
    needs: z.array(zRequestNeed).max(REQUEST_NEED_KEYS.length).optional(),
    needsNote: z.string().trim().max(300).nullable().optional(),
  })
  .refine((v) => (v.lat != null && v.lng != null) || !!v.city?.trim(), {
    path: ['city'],
    message: 'Add the city so pros nearby can find this request',
  });
export type CreateRequestInput = z.infer<typeof zCreateRequest>;

/* ----------------------------- Offers ----------------------------- */
export const zMakeOffer = z.object({
  requestId: z.string().uuid(),
  price: z.number().positive(),
  message: z.string().max(500).optional(),
  /** Which of the request's needs this offer meets. The database checks they were asked for. */
  needsMet: z.array(zRequestNeed).max(REQUEST_NEED_KEYS.length).optional(),
});
export type MakeOfferInput = z.infer<typeof zMakeOffer>;

/* ----------------------------- Payments ----------------------------- */
export const zMarkPaid = z.object({
  paymentId: z.string().uuid(),
  reference: z.string().min(1).max(120),
});
export type MarkPaidInput = z.infer<typeof zMarkPaid>;

export const zVerifyPayment = z.object({
  paymentId: z.string().uuid(),
  verified: z.boolean(),
  disputeReason: z.string().max(500).optional(),
});
export type VerifyPaymentInput = z.infer<typeof zVerifyPayment>;

/* ----------------------------- Bookings ----------------------------- */
export const zCancelBooking = z.object({ reason: z.string().max(500).default('') });
export type CancelBookingInput = z.infer<typeof zCancelBooking>;

export const zCompleteBooking = z.object({
  clientId: z.string().uuid(),
  rating: z.number().int().min(1).max(5),
  comment: z.string().max(500).optional(),
  proofImageUrl: z.string().url(),
});
export type CompleteBookingInput = z.infer<typeof zCompleteBooking>;

/* ----------------------------- Reviews ----------------------------- */
export const zClientReview = z.object({
  bookingId: z.string().uuid(),
  practitionerId: z.string().uuid(),
  rating: z.number().int().min(1).max(5),
  comment: z.string().max(500).optional(),
  /** "Was this the look?" Optional. */
  lookMatch: z.enum(['yes', 'close', 'no']).optional(),
});
export type ClientReviewInput = z.infer<typeof zClientReview>;

/* ----------------------------- Profile / identity ----------------------------- */
export const zUpdateProfile = z.object({
  first_name: z.string().max(80).optional(),
  last_name: z.string().max(80).optional(),
  full_name: z.string().max(160).optional(),
  phone: z.string().max(20).optional(),
  whatsapp_number: z.string().max(20).nullable().optional(),
  home_address: z.string().max(300).nullable().optional(),
  avatar_url: z.string().url().nullable().optional(),
  /** ISO 3166-1 alpha-2, e.g. "ZA". */
  nationality: z.string().regex(/^[A-Z]{2}$/, 'Choose a nationality').optional(),
});
export type UpdateProfileInput = z.infer<typeof zUpdateProfile>;

export const zSubmitIdentity = z.object({
  idType: zIdType,
  idNumber: z.string().min(5).max(20),
  idCountry: z.string().max(60).nullable().optional(),
});
export type SubmitIdentityInput = z.infer<typeof zSubmitIdentity>;

/* ----------------------------- Practitioner ----------------------------- */
// A social handle: username only (no @, no URL, no spaces). Empty string → null.
const zHandle = z
  .string()
  .trim()
  .max(50)
  .transform((s) => s.replace(/^@+/, '').trim())
  .transform((s) => (s.length ? s : null))
  .nullable()
  .optional();

export const zSaveBusinessProfile = z
  .object({
  businessName: z.string().min(2).max(120),
  bio: z.string().max(1000).optional(),
  categories: z.array(zServiceCategory).min(1),
  yearsExperience: z.number().int().nonnegative().nullable().optional(),
  serviceMode: zServiceMode,
  travelRadiusKm: z.number().positive().max(200),
  requiresDeposit: z.boolean(),
  depositPercentage: z.number().int().min(0).max(100).nullable().optional(),
  instagram: zHandle,
  facebook: zHandle,
  tiktok: zHandle,
  xHandle: zHandle,
  })
  // requires_deposit is derivable from the percentage; the DB now enforces that
  // they agree (practitioner_profiles_deposit_coherent, migration 06).
  .refine((v) => !v.requiresDeposit || (v.depositPercentage ?? 0) >= 1, {
    path: ['depositPercentage'],
    message: 'Set a deposit percentage of at least 1, or turn deposits off',
  });
export type SaveBusinessProfileInput = z.infer<typeof zSaveBusinessProfile>;

/**
 * The provider's base. Coordinates are optional (migration 16) — with geolocation parked
 * the base is a typed address, and `city` is what clients in the same town match against.
 * Bounds are checked here because nothing else did (spec RC-3b).
 */
export const zSetLocation = z
  .object({
    lat: z.number().min(-90).max(90).nullable().optional(),
    lng: z.number().min(-180).max(180).nullable().optional(),
    address: z.string().max(300).nullable().optional(),
    city: z.string().trim().max(120).nullable().optional(),
  })
  .refine((v) => (v.lat != null && v.lng != null) || !!v.city?.trim(), {
    path: ['city'],
    message: 'Add the city so clients nearby can find you',
  });
export type SetLocationInput = z.infer<typeof zSetLocation>;

export const zSetPayshap = z.object({ payshapProxy: z.string().min(6).max(20) });

export const zSaveService = z.object({
  id: z.string().uuid().optional(),
  category: zServiceCategory,
  title: z.string().min(2).max(120),
  description: z.string().max(500).optional(),
  indicativePrice: z.number().nonnegative().nullable().optional(),
  durationMinutes: z.number().int().positive().nullable().optional(),
});
export type SaveServiceInput = z.infer<typeof zSaveService>;

export const zAddPortfolioItem = z.object({
  imageUrl: z.string().url(),
  caption: z.string().max(300).optional(),
  category: zServiceCategory.nullable().optional(),
});
export type AddPortfolioItemInput = z.infer<typeof zAddPortfolioItem>;

/* ----------------------------- Reports ----------------------------- */
export const zCreateReport = z.object({
  reportedUserId: z.string().uuid(),
  bookingId: z.string().uuid().nullable().optional(),
  reason: z.string().min(1).max(120),
  details: z.string().max(1000).optional(),
});
export type CreateReportInput = z.infer<typeof zCreateReport>;

/* ----------------------------- Admin ----------------------------- */
export const zReportStatus = z.enum(['open', 'reviewing', 'resolved', 'dismissed']);

export const zResolveReport = z.object({
  status: zReportStatus,
  resolution: z.string().max(1000).optional(),
});
export type ResolveReportInput = z.infer<typeof zResolveReport>;

export const zResolveDispute = z.object({
  resolveAs: z.enum(['verified', 'rejected']),
});
export type ResolveDisputeInput = z.infer<typeof zResolveDispute>;

/* ----------------------------- Pagination ----------------------------- */
export const zPagination = z.object({
  limit: z.coerce.number().int().positive().max(100).default(20),
  offset: z.coerce.number().int().nonnegative().default(0),
});
export type Pagination = z.infer<typeof zPagination>;
