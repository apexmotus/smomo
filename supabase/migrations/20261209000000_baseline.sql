-- Baseline: the full SMOMO schema as it stood in production (ltnjiihfgvwtzrmtkclh) on
-- 2026-12-09, from `supabase db dump` (schema only, no data) plus the pieces that live
-- outside the dumped schemas (see the end of this file).
--
-- It replaces the earlier migration files, which only worked on top of an original schema
-- that was never committed (they are kept in supabase/migrations_archive/ for history).
-- Production already has all of this, so it is marked as applied there rather than run.
-- New databases (demo, dev) start from here.




SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;


CREATE EXTENSION IF NOT EXISTS "pg_cron" WITH SCHEMA "pg_catalog";






COMMENT ON SCHEMA "public" IS 'standard public schema';



CREATE EXTENSION IF NOT EXISTS "pg_stat_statements" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "pgcrypto" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "postgis" WITH SCHEMA "extensions";






CREATE EXTENSION IF NOT EXISTS "supabase_vault" WITH SCHEMA "vault";






CREATE EXTENSION IF NOT EXISTS "uuid-ossp" WITH SCHEMA "extensions";






CREATE TYPE "public"."booking_mode" AS ENUM (
    'studio',
    'mobile'
);


ALTER TYPE "public"."booking_mode" OWNER TO "postgres";


CREATE TYPE "public"."booking_status" AS ENUM (
    'confirmed',
    'in_progress',
    'completed',
    'cancelled'
);


ALTER TYPE "public"."booking_status" OWNER TO "postgres";


CREATE TYPE "public"."id_type" AS ENUM (
    'sa_id',
    'passport'
);


ALTER TYPE "public"."id_type" OWNER TO "postgres";


CREATE TYPE "public"."offer_status" AS ENUM (
    'pending',
    'accepted',
    'rejected',
    'withdrawn'
);


ALTER TYPE "public"."offer_status" OWNER TO "postgres";


CREATE TYPE "public"."payment_status" AS ENUM (
    'pending',
    'verified',
    'rejected',
    'disputed'
);


ALTER TYPE "public"."payment_status" OWNER TO "postgres";


CREATE TYPE "public"."payment_type" AS ENUM (
    'deposit',
    'balance',
    'full'
);


ALTER TYPE "public"."payment_type" OWNER TO "postgres";


CREATE TYPE "public"."report_status" AS ENUM (
    'open',
    'reviewing',
    'resolved',
    'dismissed'
);


ALTER TYPE "public"."report_status" OWNER TO "postgres";


CREATE TYPE "public"."request_status" AS ENUM (
    'open',
    'matched',
    'expired',
    'cancelled'
);


ALTER TYPE "public"."request_status" OWNER TO "postgres";


CREATE TYPE "public"."review_direction" AS ENUM (
    'c2p',
    'p2c'
);


ALTER TYPE "public"."review_direction" OWNER TO "postgres";


CREATE TYPE "public"."service_category" AS ENUM (
    'beautician',
    'hairdresser',
    'makeup_artist',
    'nail_technician',
    'tattoo_artist'
);


ALTER TYPE "public"."service_category" OWNER TO "postgres";


CREATE TYPE "public"."service_mode" AS ENUM (
    'studio',
    'mobile',
    'both'
);


ALTER TYPE "public"."service_mode" OWNER TO "postgres";


CREATE TYPE "public"."social_platform" AS ENUM (
    'instagram',
    'facebook',
    'tiktok',
    'x'
);


ALTER TYPE "public"."social_platform" OWNER TO "postgres";


CREATE TYPE "public"."subscription_status" AS ENUM (
    'trialing',
    'active',
    'past_due',
    'canceled'
);


ALTER TYPE "public"."subscription_status" OWNER TO "postgres";


CREATE TYPE "public"."verification_status" AS ENUM (
    'unverified',
    'pending',
    'verified',
    'rejected'
);


ALTER TYPE "public"."verification_status" OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."accept_offer"("p_offer_id" "uuid") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller uuid := auth.uid();
  off record; req record; pp record; new_booking uuid; v_deposit numeric := null;
begin
  select * into off from public.request_offers where id = p_offer_id for update;
  if off is null then raise exception 'offer not found'; end if;
  select * into req from public.booking_requests where id = off.request_id for update;
  if req is null then raise exception 'request not found'; end if;
  if req.client_id <> caller then raise exception 'only the client can accept'; end if;
  if req.status <> 'open' then raise exception 'request no longer open'; end if;

  select * into pp from public.practitioner_profiles where id = off.practitioner_id;
  if pp.requires_deposit and coalesce(pp.deposit_percentage,0) > 0 then
    v_deposit := round(off.offered_price_zar * pp.deposit_percentage / 100.0, 2);
  end if;

  insert into public.bookings (
    request_id, offer_id, client_id, practitioner_id, category, booking_mode,
    location, lat, lng, address, scheduled_at, final_price_zar, deposit_amount_zar, status,
    client_consented_to_portfolio
  ) values (
    req.id, off.id, req.client_id, off.practitioner_id, req.category, req.booking_mode,
    req.location, req.lat, req.lng, req.address, req.scheduled_at, off.offered_price_zar, v_deposit,
    'confirmed', req.client_consented_to_portfolio
  ) returning id into new_booking;

  if v_deposit is not null and v_deposit > 0 then
    insert into public.payments (booking_id, payer_id, payee_id, payment_type, amount_zar)
    values (new_booking, req.client_id, off.practitioner_id, 'deposit', v_deposit);
    insert into public.payments (booking_id, payer_id, payee_id, payment_type, amount_zar)
    values (new_booking, req.client_id, off.practitioner_id, 'balance', off.offered_price_zar - v_deposit);
  else
    insert into public.payments (booking_id, payer_id, payee_id, payment_type, amount_zar)
    values (new_booking, req.client_id, off.practitioner_id, 'full', off.offered_price_zar);
  end if;

  update public.request_offers set status = 'accepted' where id = off.id;
  update public.request_offers set status = 'rejected'
    where request_id = req.id and id <> off.id and status = 'pending';
  update public.booking_requests set status = 'matched' where id = req.id;
  return new_booking;
end;
$$;


ALTER FUNCTION "public"."accept_offer"("p_offer_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."booking_counterparty_contact"("p_booking_id" "uuid") RETURNS TABLE("user_id" "uuid", "full_name" "text", "avatar_url" "text", "phone" "text")
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller uuid := auth.uid();
  b      record;
  other  uuid;
begin
  select client_id, practitioner_id into b
    from public.bookings where id = p_booking_id;
  if b is null then return; end if;

  if caller = b.client_id then
    other := b.practitioner_id;
  elsif caller = b.practitioner_id then
    other := b.client_id;
  elsif public.is_admin() then
    other := b.practitioner_id;
  else
    return; -- not a party: no rows
  end if;

  return query
  select p.id, p.full_name, p.avatar_url, pc.phone
    from public.profiles p
    left join public.profile_contact pc on pc.user_id = p.id
   where p.id = other;
end;
$$;


ALTER FUNCTION "public"."booking_counterparty_contact"("p_booking_id" "uuid") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."booking_status_guard"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if new.status is distinct from old.status then

    -- ---- who may make this transition (unchanged) ----
    if new.status in ('in_progress','completed') then
      if auth.uid() <> old.practitioner_id and not public.is_admin() then
        raise exception 'only the practitioner can start/complete a booking';
      end if;
    elsif new.status = 'cancelled' then
      if auth.uid() not in (old.client_id, old.practitioner_id) and not public.is_admin() then
        raise exception 'only a party can cancel';
      end if;
    end if;

    -- ---- which transitions are legal (new) ----
    -- confirmed   -> in_progress | completed | cancelled
    -- in_progress -> completed | cancelled
    -- completed   -> (terminal)
    -- cancelled   -> (terminal)
    if not public.is_admin() then
      if old.status in ('completed','cancelled') then
        raise exception 'booking is already % and cannot change state', old.status;
      end if;
      if old.status = 'in_progress' and new.status = 'confirmed' then
        raise exception 'a booking in progress cannot return to confirmed';
      end if;
    end if;

    -- ---- audit stamps (unchanged) ----
    if new.status = 'cancelled' then
      new.cancelled_at := now();
      new.cancelled_by := auth.uid();
    end if;
    if new.status = 'in_progress' then new.in_progress_at := now(); end if;
    if new.status = 'completed'   then new.completed_at   := now(); end if;
  end if;

  return new;
end;
$$;


ALTER FUNCTION "public"."booking_status_guard"() OWNER TO "postgres";


COMMENT ON FUNCTION "public"."booking_status_guard"() IS 'Enforces who may change a booking status, which transitions are legal, and stamps the audit timestamps.';



CREATE OR REPLACE FUNCTION "public"."bump_jobs_done"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if new.status = 'completed' and old.status is distinct from 'completed' then
    update public.practitioner_profiles
       set jobs_done = jobs_done + 1
     where id = new.practitioner_id;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."bump_jobs_done"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."complete_booking"("p_booking_id" "uuid", "p_rating" integer, "p_proof_image_url" "text", "p_comment" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller uuid := auth.uid();
  b      record;
begin
  if caller is null then raise exception 'not authenticated'; end if;

  select client_id, practitioner_id, status
    into b
    from public.bookings
   where id = p_booking_id
     for update;

  if b is null then raise exception 'booking not found'; end if;

  if caller <> b.practitioner_id and not public.is_admin() then
    raise exception 'only the practitioner can complete this booking';
  end if;

  if b.status = 'completed' then
    raise exception 'this booking is already completed';
  end if;
  if b.status = 'cancelled' then
    raise exception 'a cancelled booking cannot be completed';
  end if;

  -- booking_status_guard() stamps completed_at and re-checks the actor.
  update public.bookings
     set status = 'completed'
   where id = p_booking_id;

  -- reviews_enforce_parties() derives reviewee_id from (booking, direction);
  -- the value passed here is the booking's own client either way.
  insert into public.reviews (
    booking_id, reviewer_id, reviewee_id, direction, rating, comment, proof_image_url
  ) values (
    p_booking_id, caller, b.client_id, 'p2c', p_rating, p_comment, p_proof_image_url
  );
end;
$$;


ALTER FUNCTION "public"."complete_booking"("p_booking_id" "uuid", "p_rating" integer, "p_proof_image_url" "text", "p_comment" "text") OWNER TO "postgres";


COMMENT ON FUNCTION "public"."complete_booking"("p_booking_id" "uuid", "p_rating" integer, "p_proof_image_url" "text", "p_comment" "text") IS 'Completes a booking and records the practitioner-to-client review atomically.';



CREATE OR REPLACE FUNCTION "public"."create_request"("p_category" "public"."service_category", "p_booking_mode" "public"."booking_mode", "p_lat" double precision DEFAULT NULL::double precision, "p_lng" double precision DEFAULT NULL::double precision, "p_description" "text" DEFAULT NULL::"text", "p_address" "text" DEFAULT NULL::"text", "p_city" "text" DEFAULT NULL::"text", "p_scheduled_at" timestamp with time zone DEFAULT NULL::timestamp with time zone, "p_budget_min" numeric DEFAULT NULL::numeric, "p_budget_max" numeric DEFAULT NULL::numeric, "p_image_url" "text" DEFAULT NULL::"text", "p_target" "uuid" DEFAULT NULL::"uuid", "p_consent" boolean DEFAULT false, "p_expires_minutes" integer DEFAULT 30) RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare new_id uuid; v_expires timestamptz; v_point extensions.geography;
begin
  if (p_lat is null or p_lng is null) and coalesce(btrim(p_city), '') = '' then
    raise exception 'a request needs either coordinates or a city'
      using errcode = 'P0001';
  end if;

  -- Null unless we were given both halves of a coordinate. st_makepoint is strict, so this
  -- guard is about intent, not about avoiding an error.
  v_point := case
    when p_lat is not null and p_lng is not null
      then extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography
  end;

  v_expires := case
    when p_scheduled_at is not null then p_scheduled_at
    else now() + make_interval(mins => greatest(p_expires_minutes, 5))
  end;

  insert into public.booking_requests (
    client_id, target_practitioner_id, category, description, booking_mode,
    location, lat, lng, address, city, scheduled_at, budget_min, budget_max, image_url,
    status, expires_at, client_consented_to_portfolio
  ) values (
    auth.uid(), p_target, p_category, p_description, p_booking_mode,
    v_point, p_lat, p_lng, p_address, nullif(btrim(p_city), ''),
    p_scheduled_at, p_budget_min, p_budget_max, p_image_url,
    'open', v_expires, p_consent
  ) returning id into new_id;
  return new_id;
end;
$$;


ALTER FUNCTION "public"."create_request"("p_category" "public"."service_category", "p_booking_mode" "public"."booking_mode", "p_lat" double precision, "p_lng" double precision, "p_description" "text", "p_address" "text", "p_city" "text", "p_scheduled_at" timestamp with time zone, "p_budget_min" numeric, "p_budget_max" numeric, "p_image_url" "text", "p_target" "uuid", "p_consent" boolean, "p_expires_minutes" integer) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."feed_requests_for_practitioner"("p_studio_radius_km" numeric DEFAULT 50) RETURNS TABLE("request_id" "uuid", "client_id" "uuid", "client_name" "text", "client_rating" numeric, "category" "public"."service_category", "description" "text", "booking_mode" "public"."booking_mode", "city" "text", "scheduled_at" timestamp with time zone, "budget_min" numeric, "budget_max" numeric, "image_url" "text", "expires_at" timestamp with time zone, "distance_km" numeric, "has_offered" boolean, "created_at" timestamp with time zone)
    LANGUAGE "plpgsql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
declare
  caller uuid := auth.uid();
  me     record;
  sub_ok boolean;
begin
  select * into me from public.practitioner_profiles where id = caller;
  if me is null then return; end if;

  select (status in ('trialing','active')) into sub_ok
    from public.subscriptions where practitioner_id = caller;
  if not coalesce(sub_ok, false) or me.verification_status <> 'verified' or not me.is_online then
    return;
  end if;

  return query
  select
    br.id, br.client_id, pr.full_name, pr.client_rating,
    br.category, br.description, br.booking_mode,
    br.city,                      -- the town only; the street address waits for a booking
    br.scheduled_at,
    br.budget_min, br.budget_max, br.image_url, br.expires_at,
    case
      when br.location is not null and me.base_location is not null
        then round((extensions.st_distance(br.location, me.base_location) / 1000)::numeric, 2)
    end as distance_km,
    exists (select 1 from public.request_offers ro
              where ro.request_id = br.id and ro.practitioner_id = caller
                and ro.status <> 'withdrawn') as has_offered,
    br.created_at
  from public.booking_requests br
  join public.profiles pr on pr.id = br.client_id
  where br.status = 'open'
    and br.expires_at > now()
    and br.client_id <> caller
    and (br.target_practitioner_id is null or br.target_practitioner_id = caller)
    and exists (select 1 from public.practitioner_categories pc
                 where pc.practitioner_id = caller and pc.category = br.category)
    and (
      -- Located on both sides: the original radius rules, untouched.
      ( br.location is not null and me.base_location is not null
        and (
          ( br.booking_mode = 'mobile' and me.service_mode in ('mobile','both')
            and extensions.st_distance(br.location, me.base_location) / 1000 <= me.travel_radius_km )
          or
          ( br.booking_mode = 'studio' and me.service_mode in ('studio','both')
            and extensions.st_distance(br.location, me.base_location) / 1000 <= p_studio_radius_km )
        ) )
      or
      -- Either side unlocated: same city, mode still has to be compatible.
      ( (br.location is null or me.base_location is null)
        and nullif(lower(btrim(coalesce(br.city, ''))), '') is not null
        and lower(btrim(br.city)) = lower(btrim(coalesce(me.city, '')))
        and ( ( br.booking_mode = 'mobile' and me.service_mode in ('mobile','both') )
           or ( br.booking_mode = 'studio' and me.service_mode in ('studio','both') ) ) )
    )
  order by br.created_at desc;
end;
$$;


ALTER FUNCTION "public"."feed_requests_for_practitioner"("p_studio_radius_km" numeric) OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."handle_new_user"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, new.raw_user_meta_data->>'full_name')
  on conflict (id) do nothing;

  -- Phone now lives in profile_contact. Only write a row when there is something to
  -- store: most signups are email/password and carry no phone.
  -- Bare `on conflict do nothing` (no target) on purpose — it absorbs a conflict on the
  -- user_id primary key AND on the phone unique index. A phone already registered to
  -- someone else must never abort account creation.
  if nullif(btrim(coalesce(new.phone, '')), '') is not null then
    insert into public.profile_contact (user_id, phone)
    values (new.id, btrim(new.phone))
    on conflict do nothing;
  end if;

  return new;
end;
$$;


ALTER FUNCTION "public"."handle_new_user"() OWNER TO "postgres";


COMMENT ON FUNCTION "public"."handle_new_user"() IS 'Seeds public.profiles (and profile_contact when the signup carries a phone) for each new auth.users row. Contact fields live in profile_contact since migration 04.';



CREATE OR REPLACE FUNCTION "public"."is_admin"() RETURNS boolean
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
  select coalesce((select is_admin from public.profiles where id = auth.uid()), false);
$$;


ALTER FUNCTION "public"."is_admin"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."make_offer"("p_request_id" "uuid", "p_price" numeric, "p_message" "text" DEFAULT NULL::"text") RETURNS "uuid"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller uuid := auth.uid();
  me record;
  req record;
  sub_ok boolean;
  offer_id uuid;
begin
  select * into me from public.practitioner_profiles where id = caller;
  if me is null then raise exception 'not a practitioner'; end if;
  if me.verification_status <> 'verified' then raise exception 'practitioner not verified'; end if;

  select (status in ('trialing','active')) into sub_ok
    from public.subscriptions where practitioner_id = caller;
  if not coalesce(sub_ok, false) then raise exception 'no active subscription'; end if;

  select * into req from public.booking_requests where id = p_request_id for update;
  if req is null then raise exception 'request not found'; end if;
  if req.status <> 'open' or req.expires_at <= now() then raise exception 'request not open'; end if;
  if req.client_id = caller then raise exception 'cannot bid on your own request'; end if;
  if req.target_practitioner_id is not null and req.target_practitioner_id <> caller then
    raise exception 'request is directed to another practitioner';
  end if;
  if not (req.category = any(me.categories)) then raise exception 'category not offered'; end if;

  insert into public.request_offers (request_id, practitioner_id, offered_price_zar, message, status)
  values (p_request_id, caller, p_price, p_message, 'pending')
  on conflict (request_id, practitioner_id)
  do update set offered_price_zar = excluded.offered_price_zar,
               message = excluded.message,
               status = 'pending',
               created_at = now()
  returning id into offer_id;

  return offer_id;
end;
$$;


ALTER FUNCTION "public"."make_offer"("p_request_id" "uuid", "p_price" numeric, "p_message" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."mark_payment_paid"("p_payment_id" "uuid", "p_reference" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare pay record;
begin
  select * into pay from public.payments where id = p_payment_id for update;
  if pay is null then raise exception 'payment not found'; end if;
  if pay.payer_id <> auth.uid() then raise exception 'only the payer can mark paid'; end if;
  update public.payments
     set payshap_reference = p_reference, marked_paid_at = now(),
         status = case when status = 'rejected' then 'pending' else status end
   where id = p_payment_id;
end;
$$;


ALTER FUNCTION "public"."mark_payment_paid"("p_payment_id" "uuid", "p_reference" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."online_requires_subscription"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare ok boolean;
begin
  if new.is_online and not old.is_online then
    select (status in ('trialing','active')) into ok
      from public.subscriptions where practitioner_id = new.id;
    if not coalesce(ok, false) then
      raise exception 'active subscription required to go online';
    end if;
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."online_requires_subscription"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."portfolio_from_proof"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  b record;
begin
  if new.direction = 'p2c' and new.proof_image_url is not null then
    select category, client_consented_to_portfolio into b
      from public.bookings where id = new.booking_id;
    insert into public.portfolio_items
      (practitioner_id, image_url, category, booking_id, source, is_public)
    values
      (new.reviewer_id, new.proof_image_url, b.category, new.booking_id, 'proof',
       coalesce(b.client_consented_to_portfolio, false));
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."portfolio_from_proof"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."process_identity_verification"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $_$
declare
  res jsonb;
begin
  if new.id_type = 'sa_id' then
    res := public.validate_sa_id(new.id_number);
    if (res->>'valid')::boolean then
      new.verification_status := 'verified';
      new.verified_at := now();
      new.id_dob := (res->>'dob')::date;
      new.id_gender := res->>'gender';
      new.id_citizenship := res->>'citizenship';
    else
      new.verification_status := 'rejected';
      new.verified_at := null;
    end if;
  else
    -- passport: basic format check only (6-12 alphanumerics) -> pending admin override
    if new.id_number ~ '^[A-Za-z0-9]{6,12}$' then
      new.verification_status := 'pending';
    else
      new.verification_status := 'rejected';
    end if;
  end if;
  return new;
end;
$_$;


ALTER FUNCTION "public"."process_identity_verification"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."profiles_derive_full_name"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  -- first/last are the source of truth once either is set. If neither is set,
  -- whatever full_name was supplied is kept (progressive signup writes it
  -- before the name fields exist).
  if coalesce(btrim(new.first_name), '') <> '' or coalesce(btrim(new.last_name), '') <> '' then
    new.full_name := nullif(btrim(coalesce(btrim(new.first_name), '') || ' ' ||
                                  coalesce(btrim(new.last_name), '')), '');
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."profiles_derive_full_name"() OWNER TO "postgres";


COMMENT ON FUNCTION "public"."profiles_derive_full_name"() IS 'Keeps profiles.full_name derived from first_name/last_name so the two cannot disagree.';



CREATE OR REPLACE FUNCTION "public"."recompute_ratings"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  target uuid := coalesce(new.reviewee_id, old.reviewee_id);
  dir public.review_direction := coalesce(new.direction, old.direction);
begin
  if dir = 'c2p' then
    update public.practitioner_profiles p
       set rating = sub.avg_rating, rating_count = sub.cnt
      from (select avg(rating)::numeric(3,2) avg_rating, count(*) cnt
              from public.reviews where reviewee_id = target and direction = 'c2p') sub
     where p.id = target;
  else
    update public.profiles pr
       set client_rating = sub.avg_rating, client_rating_count = sub.cnt
      from (select avg(rating)::numeric(3,2) avg_rating, count(*) cnt
              from public.reviews where reviewee_id = target and direction = 'p2c') sub
     where pr.id = target;
  end if;
  return null;
end;
$$;


ALTER FUNCTION "public"."recompute_ratings"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."resolve_dispute"("p_payment_id" "uuid", "p_resolve_as" "public"."payment_status") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = 'P0001';
  end if;

  update public.payments
     set status      = p_resolve_as,
         verified_at = now(),
         verified_by = auth.uid()
   where id = p_payment_id;

  if not found then
    raise exception 'payment not found' using errcode = 'P0002';
  end if;
end;
$$;


ALTER FUNCTION "public"."resolve_dispute"("p_payment_id" "uuid", "p_resolve_as" "public"."payment_status") OWNER TO "postgres";


COMMENT ON FUNCTION "public"."resolve_dispute"("p_payment_id" "uuid", "p_resolve_as" "public"."payment_status") IS 'Admin-only: settle a disputed payment. Raises P0001 for non-admins, P0002 if the payment does not exist.';



CREATE OR REPLACE FUNCTION "public"."resolve_report"("p_report_id" "uuid", "p_status" "public"."report_status", "p_resolution" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  if not public.is_admin() then
    raise exception 'admin only' using errcode = 'P0001';
  end if;

  update public.reports
     set status      = p_status,
         resolution  = p_resolution,
         resolved_by = auth.uid()
   where id = p_report_id;

  if not found then
    raise exception 'report not found' using errcode = 'P0002';
  end if;
end;
$$;


ALTER FUNCTION "public"."resolve_report"("p_report_id" "uuid", "p_status" "public"."report_status", "p_resolution" "text") OWNER TO "postgres";


COMMENT ON FUNCTION "public"."resolve_report"("p_report_id" "uuid", "p_status" "public"."report_status", "p_resolution" "text") IS 'Admin-only: close a report and record who actioned it. Raises P0001 for non-admins, P0002 if the report does not exist.';



CREATE OR REPLACE FUNCTION "public"."reviews_enforce_parties"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  b record;
begin
  select client_id, practitioner_id, status
    into b
    from public.bookings
   where id = new.booking_id;

  if b is null then
    raise exception 'review references an unknown booking';
  end if;

  if b.status <> 'completed' then
    raise exception 'only a completed booking can be reviewed (booking is %)', b.status;
  end if;

  if new.direction = 'c2p' then
    if new.reviewer_id <> b.client_id then
      raise exception 'only the client of this booking can leave a client-to-practitioner review';
    end if;
    new.reviewee_id := b.practitioner_id;
  else
    if new.reviewer_id <> b.practitioner_id then
      raise exception 'only the practitioner of this booking can leave a practitioner-to-client review';
    end if;
    new.reviewee_id := b.client_id;
  end if;

  return new;
end;
$$;


ALTER FUNCTION "public"."reviews_enforce_parties"() OWNER TO "postgres";


COMMENT ON FUNCTION "public"."reviews_enforce_parties"() IS 'Derives reviews.reviewee_id from (booking_id, direction) and rejects a reviewer who is not that party.';



CREATE OR REPLACE FUNCTION "public"."save_business_profile"("p_business_name" "text", "p_categories" "public"."service_category"[], "p_service_mode" "public"."service_mode", "p_travel_radius_km" numeric, "p_requires_deposit" boolean, "p_bio" "text" DEFAULT NULL::"text", "p_years_experience" integer DEFAULT NULL::integer, "p_deposit_percentage" integer DEFAULT NULL::integer, "p_instagram" "text" DEFAULT NULL::"text", "p_facebook" "text" DEFAULT NULL::"text", "p_tiktok" "text" DEFAULT NULL::"text", "p_x_handle" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller       uuid := auth.uid();
  wants_dep    boolean;
  dep_pct      integer;
begin
  if caller is null then
    raise exception 'not authenticated';
  end if;
  if coalesce(array_length(p_categories, 1), 0) = 0 then
    raise exception 'at least one category is required';
  end if;

  -- requires_deposit is derivable from the percentage; keep them coherent so
  -- the practitioner_profiles_deposit_coherent CHECK always holds.
  dep_pct   := nullif(coalesce(p_deposit_percentage, 0), 0);
  wants_dep := coalesce(p_requires_deposit, false) and dep_pct is not null;
  if not wants_dep then dep_pct := null; end if;

  insert into public.practitioner_profiles (
    id, business_name, bio, years_experience, service_mode,
    travel_radius_km, requires_deposit, deposit_percentage
  ) values (
    caller, p_business_name, p_bio, p_years_experience, p_service_mode,
    p_travel_radius_km, wants_dep, dep_pct
  )
  on conflict (id) do update set
    business_name      = excluded.business_name,
    bio                = excluded.bio,
    years_experience   = excluded.years_experience,
    service_mode       = excluded.service_mode,
    travel_radius_km   = excluded.travel_radius_km,
    requires_deposit   = excluded.requires_deposit,
    deposit_percentage = excluded.deposit_percentage;

  update public.profiles set is_practitioner = true where id = caller;

  -- categories: replace the set
  delete from public.practitioner_categories
   where practitioner_id = caller
     and not (category = any (p_categories));

  insert into public.practitioner_categories (practitioner_id, category)
  select caller, c from unnest(p_categories) as c
  on conflict do nothing;

  -- socials: clear the blanked platforms, then upsert the supplied ones.
  -- Two plain statements: no temp table (this is SECURITY DEFINER, and an
  -- implicitly-searched pg_temp is best avoided here) and no data-modifying CTE.
  delete from public.practitioner_socials ps
   where ps.practitioner_id = caller
     and (
          (ps.platform = 'instagram' and coalesce(btrim(p_instagram), '') = '')
       or (ps.platform = 'facebook'  and coalesce(btrim(p_facebook),  '') = '')
       or (ps.platform = 'tiktok'    and coalesce(btrim(p_tiktok),    '') = '')
       or (ps.platform = 'x'         and coalesce(btrim(p_x_handle),  '') = '')
     );

  insert into public.practitioner_socials (practitioner_id, platform, handle)
  select caller, v.platform, btrim(v.handle)
    from (values
      ('instagram'::public.social_platform, p_instagram),
      ('facebook'::public.social_platform,  p_facebook),
      ('tiktok'::public.social_platform,    p_tiktok),
      ('x'::public.social_platform,         p_x_handle)
    ) as v(platform, handle)
   where coalesce(btrim(v.handle), '') <> ''
  on conflict (practitioner_id, platform) do update set handle = excluded.handle;
end;
$$;


ALTER FUNCTION "public"."save_business_profile"("p_business_name" "text", "p_categories" "public"."service_category"[], "p_service_mode" "public"."service_mode", "p_travel_radius_km" numeric, "p_requires_deposit" boolean, "p_bio" "text", "p_years_experience" integer, "p_deposit_percentage" integer, "p_instagram" "text", "p_facebook" "text", "p_tiktok" "text", "p_x_handle" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."search_providers"("p_lat" double precision DEFAULT NULL::double precision, "p_lng" double precision DEFAULT NULL::double precision, "p_category" "public"."service_category" DEFAULT NULL::"public"."service_category", "p_mode" "public"."booking_mode" DEFAULT NULL::"public"."booking_mode", "p_max_km" numeric DEFAULT 50, "p_city" "text" DEFAULT NULL::"text") RETURNS TABLE("id" "uuid", "business_name" "text", "avatar_url" "text", "categories" "public"."service_category"[], "service_mode" "public"."service_mode", "rating" numeric, "rating_count" integer, "jobs_done" integer, "verification_status" "public"."verification_status", "is_online" boolean, "min_price" numeric, "distance_km" numeric, "lat" double precision, "lng" double precision)
    LANGUAGE "sql" STABLE SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
  with me as (
    select case
             when p_lat is not null and p_lng is not null
               then extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography
           end as g,
           nullif(lower(btrim(coalesce(p_city, ''))), '') as city_key
  )
  select
    pp.id, pp.business_name, pr.avatar_url,
    coalesce((select array_agg(pc.category order by pc.category)
                from public.practitioner_categories pc
               where pc.practitioner_id = pp.id),
             '{}'::public.service_category[]) as categories,
    pp.service_mode,
    pp.rating, pp.rating_count, pp.jobs_done, pp.verification_status, pp.is_online,
    (select min(indicative_price_zar) from public.services s
       where s.practitioner_id = pp.id and s.is_active
         and (p_category is null or s.category = p_category)) as min_price,
    case
      when me.g is not null and pp.base_location is not null
        then round((extensions.st_distance(pp.base_location, me.g) / 1000)::numeric, 2)
    end as distance_km,
    pp.base_lat as lat, pp.base_lng as lng
  from public.practitioner_profiles pp
  join public.profiles pr on pr.id = pp.id
  cross join me
  where pp.is_online
    and (p_category is null or exists (
          select 1 from public.practitioner_categories pc
           where pc.practitioner_id = pp.id and pc.category = p_category))
    and (
      -- Located on both sides: the original distance rules, untouched.
      ( me.g is not null and pp.base_location is not null
        and (
          ( (p_mode = 'mobile' or p_mode is null) and pp.service_mode in ('mobile','both')
            and extensions.st_distance(pp.base_location, me.g) / 1000 <= pp.travel_radius_km )
          or
          ( (p_mode = 'studio' or p_mode is null) and pp.service_mode in ('studio','both')
            and extensions.st_distance(pp.base_location, me.g) / 1000 <= p_max_km )
        ) )
      or
      -- Either side unlocated: same city, and the mode still has to be compatible.
      ( (me.g is null or pp.base_location is null)
        and me.city_key is not null
        and lower(btrim(pp.city)) = me.city_key
        and ( p_mode is null
              or pp.service_mode = 'both'
              or pp.service_mode::text = p_mode::text ) )
    )
  -- Located matches first and nearest-first among them; city matches after, best-rated first.
  order by distance_km asc nulls last, pp.rating desc nulls last, pp.jobs_done desc;
$$;


ALTER FUNCTION "public"."search_providers"("p_lat" double precision, "p_lng" double precision, "p_category" "public"."service_category", "p_mode" "public"."booking_mode", "p_max_km" numeric, "p_city" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_practitioner_location"("p_lat" double precision DEFAULT NULL::double precision, "p_lng" double precision DEFAULT NULL::double precision, "p_address" "text" DEFAULT NULL::"text", "p_city" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public', 'extensions'
    AS $$
begin
  update public.practitioner_profiles
     set base_location = case
           when p_lat is not null and p_lng is not null
             then extensions.st_setsrid(extensions.st_makepoint(p_lng, p_lat), 4326)::extensions.geography
         end,
         base_lat     = p_lat,
         base_lng     = p_lng,
         base_address = coalesce(p_address, base_address),
         city         = coalesce(nullif(btrim(p_city), ''), city)
   where id = auth.uid();
  if not found then raise exception 'no practitioner profile for current user'; end if;
end;
$$;


ALTER FUNCTION "public"."set_practitioner_location"("p_lat" double precision, "p_lng" double precision, "p_address" "text", "p_city" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_practitioner_payout"("p_payshap_proxy" "text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller uuid := auth.uid();
begin
  if caller is null then raise exception 'not authenticated'; end if;
  if coalesce(btrim(p_payshap_proxy), '') = '' then
    raise exception 'a PayShap proxy is required';
  end if;

  insert into public.practitioner_payout (practitioner_id, payshap_proxy)
  values (caller, btrim(p_payshap_proxy))
  on conflict (practitioner_id) do update set
    payshap_proxy = excluded.payshap_proxy,
    updated_at    = now();
end;
$$;


ALTER FUNCTION "public"."set_practitioner_payout"("p_payshap_proxy" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_practitioner_slug"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO 'public'
    AS $$
begin
  if (new.slug is null or new.slug = '') and new.business_name is not null then
    new.slug := public.slugify(new.business_name) || '-' || substr(new.id::text, 1, 4);
  end if;
  return new;
end;
$$;


ALTER FUNCTION "public"."set_practitioner_slug"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_practitioner_verification"("p_practitioner_id" "uuid", "p_status" "public"."verification_status", "p_note" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller  uuid := auth.uid();
  current public.verification_status;
begin
  if caller is null or not public.is_admin() then
    raise exception 'admin only' using errcode = 'P0001';
  end if;

  select verification_status into current
    from public.practitioner_profiles
   where id = p_practitioner_id
   for update;

  if current is null then
    raise exception 'practitioner not found' using errcode = 'P0002';
  end if;

  -- A rejection has to say why: it is the one outcome the person has to act on, and the
  -- console shows this note back to them.
  if p_status = 'rejected' and coalesce(btrim(p_note), '') = '' then
    raise exception 'a rejection needs a reason' using errcode = 'P0001';
  end if;

  -- Re-deciding the same status is a no-op rather than a second log entry, so a
  -- double-clicked button does not read as two decisions.
  if current = p_status then
    return;
  end if;

  -- `verified_at` already exists on the table and was never maintained by anything.
  -- Stamp it when the status becomes 'verified' and clear it otherwise, so it always
  -- answers "when was this account admitted" rather than being half-populated.
  update public.practitioner_profiles
     set verification_status = p_status,
         verified_at = case when p_status = 'verified' then now() else null end
   where id = p_practitioner_id;

  insert into public.practitioner_verification_events
    (practitioner_id, from_status, to_status, note, decided_by)
  values
    (p_practitioner_id, current, p_status, nullif(btrim(p_note), ''), caller);
end;
$$;


ALTER FUNCTION "public"."set_practitioner_verification"("p_practitioner_id" "uuid", "p_status" "public"."verification_status", "p_note" "text") OWNER TO "postgres";


COMMENT ON FUNCTION "public"."set_practitioner_verification"("p_practitioner_id" "uuid", "p_status" "public"."verification_status", "p_note" "text") IS 'Admin-only: set a practitioner''s verification status and log the decision. P0001 for non-admins or a rejection with no reason, P0002 if the practitioner does not exist.';



CREATE OR REPLACE FUNCTION "public"."set_profile_contact"("p_phone" "text" DEFAULT NULL::"text", "p_whatsapp_number" "text" DEFAULT NULL::"text", "p_home_address" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare
  caller uuid := auth.uid();
begin
  if caller is null then raise exception 'not authenticated'; end if;

  insert into public.profile_contact (user_id, phone, whatsapp_number, home_address)
  values (
    caller,
    nullif(btrim(coalesce(p_phone, '')), ''),
    nullif(btrim(coalesce(p_whatsapp_number, '')), ''),
    nullif(btrim(coalesce(p_home_address, '')), '')
  )
  on conflict (user_id) do update set
    phone           = coalesce(excluded.phone,           public.profile_contact.phone),
    whatsapp_number = excluded.whatsapp_number,
    home_address    = excluded.home_address,
    updated_at      = now();
end;
$$;


ALTER FUNCTION "public"."set_profile_contact"("p_phone" "text", "p_whatsapp_number" "text", "p_home_address" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."set_updated_at"() RETURNS "trigger"
    LANGUAGE "plpgsql"
    SET "search_path" TO ''
    AS $$
begin
  new.updated_at = now();
  return new;
end;
$$;


ALTER FUNCTION "public"."set_updated_at"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."slugify"("txt" "text") RETURNS "text"
    LANGUAGE "sql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
  select trim(both '-' from regexp_replace(lower(coalesce(txt, '')), '[^a-z0-9]+', '-', 'g'));
$$;


ALTER FUNCTION "public"."slugify"("txt" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."sync_verification_to_profile"() RETURNS "trigger"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
begin
  update public.practitioner_profiles
     set verification_status = new.verification_status,
         verified_at = new.verified_at
   where id = new.user_id;
  return new;
end;
$$;


ALTER FUNCTION "public"."sync_verification_to_profile"() OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."validate_sa_id"("p_id" "text") RETURNS "jsonb"
    LANGUAGE "plpgsql" IMMUTABLE
    SET "search_path" TO ''
    AS $$
declare
  digits text; s int := 0; d int; i int; dbl boolean := false;
  yy int; mm int; dd int; century int; born date; seq int; gender text; citizen text;
begin
  digits := regexp_replace(coalesce(p_id,''), '\D', '', 'g');
  if length(digits) <> 13 then
    return jsonb_build_object('valid', false, 'reason', 'must be 13 digits');
  end if;
  for i in reverse 13..1 loop
    d := substr(digits, i, 1)::int;
    if dbl then d := d * 2; if d > 9 then d := d - 9; end if; end if;
    s := s + d; dbl := not dbl;
  end loop;
  if s % 10 <> 0 then
    return jsonb_build_object('valid', false, 'reason', 'checksum failed');
  end if;
  yy := substr(digits,1,2)::int; mm := substr(digits,3,2)::int; dd := substr(digits,5,2)::int;
  century := case when yy <= extract(year from current_date)::int % 100 then 2000 else 1900 end;
  begin
    born := make_date(century + yy, mm, dd);
  exception when others then
    return jsonb_build_object('valid', false, 'reason', 'invalid date of birth');
  end;
  seq := substr(digits,7,4)::int;
  gender := case when seq >= 5000 then 'male' else 'female' end;
  citizen := case substr(digits,11,1) when '0' then 'citizen' when '1' then 'permanent_resident' else 'unknown' end;
  return jsonb_build_object('valid', true, 'dob', born, 'gender', gender, 'citizenship', citizen);
end;
$$;


ALTER FUNCTION "public"."validate_sa_id"("p_id" "text") OWNER TO "postgres";


CREATE OR REPLACE FUNCTION "public"."verify_payment"("p_payment_id" "uuid", "p_verified" boolean, "p_dispute_reason" "text" DEFAULT NULL::"text") RETURNS "void"
    LANGUAGE "plpgsql" SECURITY DEFINER
    SET "search_path" TO 'public'
    AS $$
declare pay record;
begin
  select * into pay from public.payments where id = p_payment_id for update;
  if pay is null then raise exception 'payment not found'; end if;
  if pay.payee_id <> auth.uid() then raise exception 'only the payee can verify'; end if;
  if p_verified then
    update public.payments set status = 'verified', verified_at = now(), verified_by = auth.uid()
     where id = p_payment_id;
  else
    update public.payments set status = 'disputed', dispute_reason = p_dispute_reason
     where id = p_payment_id;
  end if;
end;
$$;


ALTER FUNCTION "public"."verify_payment"("p_payment_id" "uuid", "p_verified" boolean, "p_dispute_reason" "text") OWNER TO "postgres";

SET default_tablespace = '';

SET default_table_access_method = "heap";


CREATE TABLE IF NOT EXISTS "public"."booking_requests" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "client_id" "uuid" NOT NULL,
    "target_practitioner_id" "uuid",
    "category" "public"."service_category" NOT NULL,
    "description" "text",
    "booking_mode" "public"."booking_mode" NOT NULL,
    "location" "extensions"."geography"(Point,4326),
    "address" "text",
    "scheduled_at" timestamp with time zone,
    "status" "public"."request_status" DEFAULT 'open'::"public"."request_status" NOT NULL,
    "expires_at" timestamp with time zone NOT NULL,
    "client_consented_to_portfolio" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "lat" double precision,
    "lng" double precision,
    "image_url" "text",
    "budget_min" numeric(10,2),
    "budget_max" numeric(10,2),
    "city" "text"
);


ALTER TABLE "public"."booking_requests" OWNER TO "postgres";


COMMENT ON COLUMN "public"."booking_requests"."city" IS 'City/town as typed by the client. Carries matching when `location` is null (geolocation parked).';



CREATE TABLE IF NOT EXISTS "public"."bookings" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "request_id" "uuid",
    "offer_id" "uuid",
    "client_id" "uuid" NOT NULL,
    "practitioner_id" "uuid" NOT NULL,
    "category" "public"."service_category" NOT NULL,
    "booking_mode" "public"."booking_mode" NOT NULL,
    "location" "extensions"."geography"(Point,4326),
    "address" "text",
    "scheduled_at" timestamp with time zone,
    "final_price_zar" numeric(10,2) NOT NULL,
    "deposit_amount_zar" numeric(10,2),
    "status" "public"."booking_status" DEFAULT 'confirmed'::"public"."booking_status" NOT NULL,
    "in_progress_at" timestamp with time zone,
    "completed_at" timestamp with time zone,
    "cancelled_at" timestamp with time zone,
    "cancelled_by" "uuid",
    "cancel_reason" "text",
    "client_consented_to_portfolio" boolean DEFAULT false NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "lat" double precision,
    "lng" double precision
);


ALTER TABLE "public"."bookings" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."device_push_tokens" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "user_id" "uuid" NOT NULL,
    "expo_push_token" "text" NOT NULL,
    "platform" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."device_push_tokens" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."messages" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "booking_id" "uuid" NOT NULL,
    "sender_id" "uuid" NOT NULL,
    "body" "text" NOT NULL,
    "read_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."messages" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."payments" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "booking_id" "uuid" NOT NULL,
    "payer_id" "uuid" NOT NULL,
    "payee_id" "uuid" NOT NULL,
    "payment_type" "public"."payment_type" NOT NULL,
    "amount_zar" numeric(10,2) NOT NULL,
    "method" "text" DEFAULT 'payshap'::"text" NOT NULL,
    "payshap_reference" "text",
    "status" "public"."payment_status" DEFAULT 'pending'::"public"."payment_status" NOT NULL,
    "marked_paid_at" timestamp with time zone,
    "verified_at" timestamp with time zone,
    "verified_by" "uuid",
    "dispute_reason" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."payments" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."portfolio_items" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "practitioner_id" "uuid" NOT NULL,
    "image_url" "text" NOT NULL,
    "caption" "text",
    "category" "public"."service_category",
    "booking_id" "uuid",
    "source" "text" DEFAULT 'manual'::"text" NOT NULL,
    "is_public" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "portfolio_items_source_check" CHECK (("source" = ANY (ARRAY['manual'::"text", 'proof'::"text"])))
);


ALTER TABLE "public"."portfolio_items" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."practitioner_categories" (
    "practitioner_id" "uuid" NOT NULL,
    "category" "public"."service_category" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."practitioner_categories" OWNER TO "postgres";


COMMENT ON TABLE "public"."practitioner_categories" IS 'The crafts a provider offers. One row per (provider, category) — replaces practitioner_profiles.categories[].';



CREATE TABLE IF NOT EXISTS "public"."practitioner_profiles" (
    "id" "uuid" NOT NULL,
    "business_name" "text",
    "bio" "text",
    "years_experience" integer,
    "service_mode" "public"."service_mode" DEFAULT 'both'::"public"."service_mode" NOT NULL,
    "base_location" "extensions"."geography"(Point,4326),
    "base_address" "text",
    "travel_radius_km" numeric(6,2) DEFAULT 15 NOT NULL,
    "is_online" boolean DEFAULT false NOT NULL,
    "requires_deposit" boolean DEFAULT false NOT NULL,
    "deposit_percentage" integer,
    "verification_status" "public"."verification_status" DEFAULT 'unverified'::"public"."verification_status" NOT NULL,
    "verified_at" timestamp with time zone,
    "rating" numeric(3,2),
    "rating_count" integer DEFAULT 0 NOT NULL,
    "jobs_done" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "base_lat" double precision,
    "base_lng" double precision,
    "slug" "text",
    "city" "text",
    CONSTRAINT "practitioner_profiles_deposit_coherent" CHECK (((("requires_deposit" = false) AND ("deposit_percentage" IS NULL)) OR (("requires_deposit" = true) AND ("deposit_percentage" IS NOT NULL) AND (("deposit_percentage" >= 1) AND ("deposit_percentage" <= 100))))),
    CONSTRAINT "practitioner_profiles_deposit_percentage_check" CHECK ((("deposit_percentage" >= 0) AND ("deposit_percentage" <= 100)))
);


ALTER TABLE "public"."practitioner_profiles" OWNER TO "postgres";


COMMENT ON COLUMN "public"."practitioner_profiles"."city" IS 'City/town of the base, as typed. Carries matching when `base_location` is null.';



COMMENT ON CONSTRAINT "practitioner_profiles_deposit_coherent" ON "public"."practitioner_profiles" IS 'requires_deposit is derivable from deposit_percentage; this stops the two disagreeing.';



CREATE TABLE IF NOT EXISTS "public"."practitioner_socials" (
    "practitioner_id" "uuid" NOT NULL,
    "platform" "public"."social_platform" NOT NULL,
    "handle" "text" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "practitioner_socials_handle_check" CHECK ((("length"("btrim"("handle")) >= 1) AND ("length"("btrim"("handle")) <= 50)))
);


ALTER TABLE "public"."practitioner_socials" OWNER TO "postgres";


COMMENT ON TABLE "public"."practitioner_socials" IS 'A provider''s social handles, one row per platform — replaces the instagram/facebook/tiktok/x_handle columns. Adding a platform is now an enum value, not a column.';



CREATE TABLE IF NOT EXISTS "public"."profiles" (
    "id" "uuid" NOT NULL,
    "full_name" "text",
    "avatar_url" "text",
    "is_practitioner" boolean DEFAULT false NOT NULL,
    "is_admin" boolean DEFAULT false NOT NULL,
    "client_rating" numeric(3,2),
    "client_rating_count" integer DEFAULT 0 NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "first_name" "text",
    "last_name" "text"
);


ALTER TABLE "public"."profiles" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."services" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "practitioner_id" "uuid" NOT NULL,
    "category" "public"."service_category" NOT NULL,
    "title" "text" NOT NULL,
    "description" "text",
    "indicative_price_zar" numeric(10,2),
    "duration_minutes" integer,
    "is_active" boolean DEFAULT true NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."services" OWNER TO "postgres";


CREATE OR REPLACE VIEW "public"."practitioner_directory" WITH ("security_invoker"='on') AS
 SELECT "pp"."id",
    "pp"."slug",
    "pp"."business_name",
    "pp"."bio",
    "pp"."years_experience",
    "pp"."service_mode",
    "pp"."base_address",
    "pp"."base_lat",
    "pp"."base_lng",
    "pp"."travel_radius_km",
    "pp"."is_online",
    "pp"."requires_deposit",
    "pp"."deposit_percentage",
    "pp"."verification_status",
    "pp"."verified_at",
    "pp"."rating",
    "pp"."rating_count",
    "pp"."jobs_done",
    "pp"."created_at",
    "pp"."updated_at",
    "p"."full_name",
    "p"."avatar_url",
    COALESCE(( SELECT "array_agg"("pc"."category" ORDER BY "pc"."category") AS "array_agg"
           FROM "public"."practitioner_categories" "pc"
          WHERE ("pc"."practitioner_id" = "pp"."id")), '{}'::"public"."service_category"[]) AS "categories",
    COALESCE(( SELECT "jsonb_object_agg"("ps"."platform", "ps"."handle") AS "jsonb_object_agg"
           FROM "public"."practitioner_socials" "ps"
          WHERE ("ps"."practitioner_id" = "pp"."id")), '{}'::"jsonb") AS "socials",
    ( SELECT "min"("s"."indicative_price_zar") AS "min"
           FROM "public"."services" "s"
          WHERE (("s"."practitioner_id" = "pp"."id") AND "s"."is_active")) AS "min_price"
   FROM ("public"."practitioner_profiles" "pp"
     JOIN "public"."profiles" "p" ON (("p"."id" = "pp"."id")));


ALTER VIEW "public"."practitioner_directory" OWNER TO "postgres";


COMMENT ON VIEW "public"."practitioner_directory" IS 'Read model for provider listings and public profiles. Aggregates the 4NF category/social tables and exposes min_price. Excludes payout details by construction.';



CREATE TABLE IF NOT EXISTS "public"."practitioner_payout" (
    "practitioner_id" "uuid" NOT NULL,
    "payshap_proxy" "text",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."practitioner_payout" OWNER TO "postgres";


COMMENT ON TABLE "public"."practitioner_payout" IS 'Where a practitioner gets paid. Visible to the practitioner, an admin, and clients who have a booking with them.';



CREATE TABLE IF NOT EXISTS "public"."practitioner_verification_events" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "practitioner_id" "uuid" NOT NULL,
    "from_status" "public"."verification_status" NOT NULL,
    "to_status" "public"."verification_status" NOT NULL,
    "note" "text",
    "decided_by" "uuid" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."practitioner_verification_events" OWNER TO "postgres";


COMMENT ON TABLE "public"."practitioner_verification_events" IS 'Append-only record of every verification decision. Written by set_practitioner_verification().';



CREATE TABLE IF NOT EXISTS "public"."profile_contact" (
    "user_id" "uuid" NOT NULL,
    "phone" "text",
    "whatsapp_number" "text",
    "home_address" "text",
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."profile_contact" OWNER TO "postgres";


COMMENT ON TABLE "public"."profile_contact" IS 'Contact details for a user. Separate from profiles because profiles is publicly readable.';



CREATE TABLE IF NOT EXISTS "public"."reports" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "reporter_id" "uuid" NOT NULL,
    "reported_user_id" "uuid" NOT NULL,
    "booking_id" "uuid",
    "reason" "text" NOT NULL,
    "details" "text",
    "status" "public"."report_status" DEFAULT 'open'::"public"."report_status" NOT NULL,
    "resolved_by" "uuid",
    "resolution" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."reports" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."request_offers" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "request_id" "uuid" NOT NULL,
    "practitioner_id" "uuid" NOT NULL,
    "offered_price_zar" numeric(10,2) NOT NULL,
    "message" "text",
    "status" "public"."offer_status" DEFAULT 'pending'::"public"."offer_status" NOT NULL,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."request_offers" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."reviews" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "booking_id" "uuid" NOT NULL,
    "reviewer_id" "uuid" NOT NULL,
    "reviewee_id" "uuid" NOT NULL,
    "direction" "public"."review_direction" NOT NULL,
    "rating" integer NOT NULL,
    "comment" "text",
    "proof_image_url" "text",
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    CONSTRAINT "p2c_requires_proof" CHECK ((("direction" <> 'p2c'::"public"."review_direction") OR ("proof_image_url" IS NOT NULL))),
    CONSTRAINT "reviews_rating_check" CHECK ((("rating" >= 1) AND ("rating" <= 5)))
);


ALTER TABLE "public"."reviews" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."subscriptions" (
    "id" "uuid" DEFAULT "gen_random_uuid"() NOT NULL,
    "practitioner_id" "uuid" NOT NULL,
    "plan" "text" DEFAULT 'launch_trial'::"text" NOT NULL,
    "status" "public"."subscription_status" DEFAULT 'trialing'::"public"."subscription_status" NOT NULL,
    "trial_ends_at" timestamp with time zone,
    "current_period_end" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL
);


ALTER TABLE "public"."subscriptions" OWNER TO "postgres";


CREATE TABLE IF NOT EXISTS "public"."user_identity" (
    "user_id" "uuid" NOT NULL,
    "id_type" "public"."id_type" NOT NULL,
    "id_number" "text" NOT NULL,
    "id_dob" "date",
    "id_gender" "text",
    "id_citizenship" "text",
    "verification_status" "public"."verification_status" DEFAULT 'unverified'::"public"."verification_status" NOT NULL,
    "verified_at" timestamp with time zone,
    "created_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "updated_at" timestamp with time zone DEFAULT "now"() NOT NULL,
    "id_country" "text"
);


ALTER TABLE "public"."user_identity" OWNER TO "postgres";


ALTER TABLE ONLY "public"."booking_requests"
    ADD CONSTRAINT "booking_requests_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."bookings"
    ADD CONSTRAINT "bookings_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."device_push_tokens"
    ADD CONSTRAINT "device_push_tokens_expo_push_token_key" UNIQUE ("expo_push_token");



ALTER TABLE ONLY "public"."device_push_tokens"
    ADD CONSTRAINT "device_push_tokens_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."messages"
    ADD CONSTRAINT "messages_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."payments"
    ADD CONSTRAINT "payments_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."portfolio_items"
    ADD CONSTRAINT "portfolio_items_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."practitioner_categories"
    ADD CONSTRAINT "practitioner_categories_pkey" PRIMARY KEY ("practitioner_id", "category");



ALTER TABLE ONLY "public"."user_identity"
    ADD CONSTRAINT "practitioner_identity_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."practitioner_payout"
    ADD CONSTRAINT "practitioner_payout_pkey" PRIMARY KEY ("practitioner_id");



ALTER TABLE ONLY "public"."practitioner_profiles"
    ADD CONSTRAINT "practitioner_profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."practitioner_profiles"
    ADD CONSTRAINT "practitioner_profiles_slug_key" UNIQUE ("slug");



ALTER TABLE ONLY "public"."practitioner_socials"
    ADD CONSTRAINT "practitioner_socials_pkey" PRIMARY KEY ("practitioner_id", "platform");



ALTER TABLE ONLY "public"."practitioner_verification_events"
    ADD CONSTRAINT "practitioner_verification_events_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."profile_contact"
    ADD CONSTRAINT "profile_contact_phone_key" UNIQUE ("phone");



ALTER TABLE ONLY "public"."profile_contact"
    ADD CONSTRAINT "profile_contact_pkey" PRIMARY KEY ("user_id");



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."reports"
    ADD CONSTRAINT "reports_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."request_offers"
    ADD CONSTRAINT "request_offers_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."request_offers"
    ADD CONSTRAINT "request_offers_request_id_practitioner_id_key" UNIQUE ("request_id", "practitioner_id");



ALTER TABLE ONLY "public"."reviews"
    ADD CONSTRAINT "reviews_booking_id_direction_key" UNIQUE ("booking_id", "direction");



ALTER TABLE ONLY "public"."reviews"
    ADD CONSTRAINT "reviews_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."services"
    ADD CONSTRAINT "services_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."subscriptions"
    ADD CONSTRAINT "subscriptions_pkey" PRIMARY KEY ("id");



ALTER TABLE ONLY "public"."subscriptions"
    ADD CONSTRAINT "subscriptions_practitioner_id_key" UNIQUE ("practitioner_id");



CREATE INDEX "bk_client_idx" ON "public"."bookings" USING "btree" ("client_id");



CREATE INDEX "bk_practitioner_idx" ON "public"."bookings" USING "btree" ("practitioner_id");



CREATE INDEX "bk_status_idx" ON "public"."bookings" USING "btree" ("status");



CREATE INDEX "booking_requests_city_idx" ON "public"."booking_requests" USING "btree" ("lower"("btrim"("city"))) WHERE ("city" IS NOT NULL);



CREATE INDEX "br_client_idx" ON "public"."booking_requests" USING "btree" ("client_id");



CREATE INDEX "br_location_idx" ON "public"."booking_requests" USING "gist" ("location");



CREATE INDEX "br_status_idx" ON "public"."booking_requests" USING "btree" ("status");



CREATE INDEX "br_target_idx" ON "public"."booking_requests" USING "btree" ("target_practitioner_id");



CREATE INDEX "dpt_user_idx" ON "public"."device_push_tokens" USING "btree" ("user_id");



CREATE INDEX "msg_booking_idx" ON "public"."messages" USING "btree" ("booking_id", "created_at");



CREATE INDEX "pay_booking_idx" ON "public"."payments" USING "btree" ("booking_id");



CREATE INDEX "pay_status_idx" ON "public"."payments" USING "btree" ("status");



CREATE INDEX "pcat_category_idx" ON "public"."practitioner_categories" USING "btree" ("category");



CREATE INDEX "portfolio_practitioner_idx" ON "public"."portfolio_items" USING "btree" ("practitioner_id");



CREATE INDEX "practitioner_profiles_city_idx" ON "public"."practitioner_profiles" USING "btree" ("lower"("btrim"("city"))) WHERE ("city" IS NOT NULL);



CREATE INDEX "practitioner_profiles_location_idx" ON "public"."practitioner_profiles" USING "gist" ("base_location");



CREATE INDEX "practitioner_profiles_online_idx" ON "public"."practitioner_profiles" USING "btree" ("is_online") WHERE "is_online";



CREATE INDEX "pve_practitioner_idx" ON "public"."practitioner_verification_events" USING "btree" ("practitioner_id", "created_at" DESC);



CREATE INDEX "rep_status_idx" ON "public"."reports" USING "btree" ("status");



CREATE INDEX "ro_practitioner_idx" ON "public"."request_offers" USING "btree" ("practitioner_id");



CREATE INDEX "ro_request_idx" ON "public"."request_offers" USING "btree" ("request_id");



CREATE INDEX "rv_booking_idx" ON "public"."reviews" USING "btree" ("booking_id");



CREATE INDEX "rv_reviewee_idx" ON "public"."reviews" USING "btree" ("reviewee_id");



CREATE INDEX "services_practitioner_idx" ON "public"."services" USING "btree" ("practitioner_id");



CREATE OR REPLACE TRIGGER "bookings_bump_jobs_done" AFTER UPDATE ON "public"."bookings" FOR EACH ROW EXECUTE FUNCTION "public"."bump_jobs_done"();



CREATE OR REPLACE TRIGGER "bookings_status_guard" BEFORE UPDATE ON "public"."bookings" FOR EACH ROW EXECUTE FUNCTION "public"."booking_status_guard"();



CREATE OR REPLACE TRIGGER "pp_online_requires_subscription" BEFORE UPDATE OF "is_online" ON "public"."practitioner_profiles" FOR EACH ROW EXECUTE FUNCTION "public"."online_requires_subscription"();



CREATE OR REPLACE TRIGGER "practitioner_identity_process" BEFORE INSERT OR UPDATE OF "id_type", "id_number" ON "public"."user_identity" FOR EACH ROW EXECUTE FUNCTION "public"."process_identity_verification"();



CREATE OR REPLACE TRIGGER "practitioner_identity_set_updated_at" BEFORE UPDATE ON "public"."user_identity" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "practitioner_identity_sync" AFTER INSERT OR UPDATE ON "public"."user_identity" FOR EACH ROW EXECUTE FUNCTION "public"."sync_verification_to_profile"();



CREATE OR REPLACE TRIGGER "practitioner_payout_set_updated_at" BEFORE UPDATE ON "public"."practitioner_payout" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "practitioner_profiles_set_updated_at" BEFORE UPDATE ON "public"."practitioner_profiles" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "practitioner_profiles_slug" BEFORE INSERT OR UPDATE OF "business_name" ON "public"."practitioner_profiles" FOR EACH ROW EXECUTE FUNCTION "public"."set_practitioner_slug"();



CREATE OR REPLACE TRIGGER "profile_contact_set_updated_at" BEFORE UPDATE ON "public"."profile_contact" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "profiles_derive_full_name" BEFORE INSERT OR UPDATE OF "first_name", "last_name", "full_name" ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."profiles_derive_full_name"();



CREATE OR REPLACE TRIGGER "profiles_set_updated_at" BEFORE UPDATE ON "public"."profiles" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



CREATE OR REPLACE TRIGGER "reviews_enforce_parties" BEFORE INSERT OR UPDATE OF "booking_id", "direction", "reviewer_id", "reviewee_id" ON "public"."reviews" FOR EACH ROW EXECUTE FUNCTION "public"."reviews_enforce_parties"();



CREATE OR REPLACE TRIGGER "reviews_portfolio_from_proof" AFTER INSERT ON "public"."reviews" FOR EACH ROW EXECUTE FUNCTION "public"."portfolio_from_proof"();



CREATE OR REPLACE TRIGGER "reviews_recompute_ratings" AFTER INSERT OR DELETE OR UPDATE ON "public"."reviews" FOR EACH ROW EXECUTE FUNCTION "public"."recompute_ratings"();



CREATE OR REPLACE TRIGGER "subscriptions_set_updated_at" BEFORE UPDATE ON "public"."subscriptions" FOR EACH ROW EXECUTE FUNCTION "public"."set_updated_at"();



ALTER TABLE ONLY "public"."booking_requests"
    ADD CONSTRAINT "booking_requests_client_id_fkey" FOREIGN KEY ("client_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."booking_requests"
    ADD CONSTRAINT "booking_requests_target_practitioner_id_fkey" FOREIGN KEY ("target_practitioner_id") REFERENCES "public"."profiles"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."bookings"
    ADD CONSTRAINT "bookings_cancelled_by_fkey" FOREIGN KEY ("cancelled_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."bookings"
    ADD CONSTRAINT "bookings_client_id_fkey" FOREIGN KEY ("client_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."bookings"
    ADD CONSTRAINT "bookings_offer_id_fkey" FOREIGN KEY ("offer_id") REFERENCES "public"."request_offers"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."bookings"
    ADD CONSTRAINT "bookings_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."bookings"
    ADD CONSTRAINT "bookings_request_id_fkey" FOREIGN KEY ("request_id") REFERENCES "public"."booking_requests"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."device_push_tokens"
    ADD CONSTRAINT "device_push_tokens_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."messages"
    ADD CONSTRAINT "messages_booking_id_fkey" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."messages"
    ADD CONSTRAINT "messages_sender_id_fkey" FOREIGN KEY ("sender_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."payments"
    ADD CONSTRAINT "payments_booking_id_fkey" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."payments"
    ADD CONSTRAINT "payments_payee_id_fkey" FOREIGN KEY ("payee_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."payments"
    ADD CONSTRAINT "payments_payer_id_fkey" FOREIGN KEY ("payer_id") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."payments"
    ADD CONSTRAINT "payments_verified_by_fkey" FOREIGN KEY ("verified_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."portfolio_items"
    ADD CONSTRAINT "portfolio_booking_fk" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."portfolio_items"
    ADD CONSTRAINT "portfolio_items_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."practitioner_categories"
    ADD CONSTRAINT "practitioner_categories_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."practitioner_profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."user_identity"
    ADD CONSTRAINT "practitioner_identity_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."practitioner_payout"
    ADD CONSTRAINT "practitioner_payout_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."practitioner_profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."practitioner_profiles"
    ADD CONSTRAINT "practitioner_profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."practitioner_socials"
    ADD CONSTRAINT "practitioner_socials_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."practitioner_profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."practitioner_verification_events"
    ADD CONSTRAINT "practitioner_verification_events_decided_by_fkey" FOREIGN KEY ("decided_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."practitioner_verification_events"
    ADD CONSTRAINT "practitioner_verification_events_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."practitioner_profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profile_contact"
    ADD CONSTRAINT "profile_contact_user_id_fkey" FOREIGN KEY ("user_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."profiles"
    ADD CONSTRAINT "profiles_id_fkey" FOREIGN KEY ("id") REFERENCES "auth"."users"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reports"
    ADD CONSTRAINT "reports_booking_id_fkey" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE SET NULL;



ALTER TABLE ONLY "public"."reports"
    ADD CONSTRAINT "reports_reported_user_id_fkey" FOREIGN KEY ("reported_user_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reports"
    ADD CONSTRAINT "reports_reporter_id_fkey" FOREIGN KEY ("reporter_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reports"
    ADD CONSTRAINT "reports_resolved_by_fkey" FOREIGN KEY ("resolved_by") REFERENCES "public"."profiles"("id");



ALTER TABLE ONLY "public"."request_offers"
    ADD CONSTRAINT "request_offers_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."request_offers"
    ADD CONSTRAINT "request_offers_request_id_fkey" FOREIGN KEY ("request_id") REFERENCES "public"."booking_requests"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reviews"
    ADD CONSTRAINT "reviews_booking_id_fkey" FOREIGN KEY ("booking_id") REFERENCES "public"."bookings"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reviews"
    ADD CONSTRAINT "reviews_reviewee_id_fkey" FOREIGN KEY ("reviewee_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."reviews"
    ADD CONSTRAINT "reviews_reviewer_id_fkey" FOREIGN KEY ("reviewer_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."services"
    ADD CONSTRAINT "services_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



ALTER TABLE ONLY "public"."subscriptions"
    ADD CONSTRAINT "subscriptions_practitioner_id_fkey" FOREIGN KEY ("practitioner_id") REFERENCES "public"."profiles"("id") ON DELETE CASCADE;



CREATE POLICY "bk_select_party" ON "public"."bookings" FOR SELECT USING ((("auth"."uid"() = "client_id") OR ("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



CREATE POLICY "bk_update_party" ON "public"."bookings" FOR UPDATE USING ((("auth"."uid"() = "client_id") OR ("auth"."uid"() = "practitioner_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "client_id") OR ("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



ALTER TABLE "public"."booking_requests" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."bookings" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "br_insert_own" ON "public"."booking_requests" FOR INSERT WITH CHECK (("auth"."uid"() = "client_id"));



CREATE POLICY "br_select_party" ON "public"."booking_requests" FOR SELECT USING ((("auth"."uid"() = "client_id") OR "public"."is_admin"()));



CREATE POLICY "br_update_own" ON "public"."booking_requests" FOR UPDATE USING ((("auth"."uid"() = "client_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "client_id") OR "public"."is_admin"()));



ALTER TABLE "public"."device_push_tokens" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "dpt_all_own" ON "public"."device_push_tokens" USING (("auth"."uid"() = "user_id")) WITH CHECK (("auth"."uid"() = "user_id"));



ALTER TABLE "public"."messages" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "msg_insert_party" ON "public"."messages" FOR INSERT WITH CHECK ((("auth"."uid"() = "sender_id") AND (EXISTS ( SELECT 1
   FROM "public"."bookings" "b"
  WHERE (("b"."id" = "messages"."booking_id") AND (("b"."client_id" = "auth"."uid"()) OR ("b"."practitioner_id" = "auth"."uid"())))))));



CREATE POLICY "msg_select_party" ON "public"."messages" FOR SELECT USING ((EXISTS ( SELECT 1
   FROM "public"."bookings" "b"
  WHERE (("b"."id" = "messages"."booking_id") AND (("b"."client_id" = "auth"."uid"()) OR ("b"."practitioner_id" = "auth"."uid"()))))));



CREATE POLICY "msg_update_read" ON "public"."messages" FOR UPDATE USING ((EXISTS ( SELECT 1
   FROM "public"."bookings" "b"
  WHERE (("b"."id" = "messages"."booking_id") AND (("b"."client_id" = "auth"."uid"()) OR ("b"."practitioner_id" = "auth"."uid"()))))));



CREATE POLICY "pay_select_party" ON "public"."payments" FOR SELECT USING ((("auth"."uid"() = "payer_id") OR ("auth"."uid"() = "payee_id") OR "public"."is_admin"()));



CREATE POLICY "pay_update_party" ON "public"."payments" FOR UPDATE USING ((("auth"."uid"() = "payer_id") OR ("auth"."uid"() = "payee_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "payer_id") OR ("auth"."uid"() = "payee_id") OR "public"."is_admin"()));



ALTER TABLE "public"."payments" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pc_insert_own" ON "public"."profile_contact" FOR INSERT WITH CHECK (("auth"."uid"() = "user_id"));



CREATE POLICY "pc_select_self_admin_or_counterparty" ON "public"."profile_contact" FOR SELECT USING ((("auth"."uid"() = "user_id") OR "public"."is_admin"() OR (EXISTS ( SELECT 1
   FROM "public"."bookings" "b"
  WHERE ((("b"."client_id" = "profile_contact"."user_id") AND ("b"."practitioner_id" = "auth"."uid"())) OR (("b"."practitioner_id" = "profile_contact"."user_id") AND ("b"."client_id" = "auth"."uid"())))))));



CREATE POLICY "pc_update_own" ON "public"."profile_contact" FOR UPDATE USING ((("auth"."uid"() = "user_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "user_id") OR "public"."is_admin"()));



CREATE POLICY "pcat_select_all" ON "public"."practitioner_categories" FOR SELECT USING (true);



CREATE POLICY "pcat_write_own" ON "public"."practitioner_categories" USING ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



CREATE POLICY "pf_delete_own" ON "public"."portfolio_items" FOR DELETE USING (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "pf_insert_own" ON "public"."portfolio_items" FOR INSERT WITH CHECK (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "pf_select_public_or_own" ON "public"."portfolio_items" FOR SELECT USING (("is_public" OR ("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



CREATE POLICY "pf_update_own" ON "public"."portfolio_items" FOR UPDATE USING (("auth"."uid"() = "practitioner_id")) WITH CHECK (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "pi_insert_own" ON "public"."user_identity" FOR INSERT WITH CHECK (("auth"."uid"() = "user_id"));



CREATE POLICY "pi_select_own_or_admin" ON "public"."user_identity" FOR SELECT USING ((("auth"."uid"() = "user_id") OR "public"."is_admin"()));



CREATE POLICY "pi_update_own_or_admin" ON "public"."user_identity" FOR UPDATE USING ((("auth"."uid"() = "user_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "user_id") OR "public"."is_admin"()));



ALTER TABLE "public"."portfolio_items" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "pp_insert_own" ON "public"."practitioner_profiles" FOR INSERT WITH CHECK (("auth"."uid"() = "id"));



CREATE POLICY "pp_select_all" ON "public"."practitioner_profiles" FOR SELECT USING (true);



CREATE POLICY "pp_update_own" ON "public"."practitioner_profiles" FOR UPDATE USING ((("auth"."uid"() = "id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "id") OR "public"."is_admin"()));



CREATE POLICY "ppo_insert_own" ON "public"."practitioner_payout" FOR INSERT WITH CHECK (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "ppo_select_self_admin_or_client" ON "public"."practitioner_payout" FOR SELECT USING ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"() OR (EXISTS ( SELECT 1
   FROM "public"."bookings" "b"
  WHERE (("b"."practitioner_id" = "practitioner_payout"."practitioner_id") AND ("b"."client_id" = "auth"."uid"()))))));



CREATE POLICY "ppo_update_own" ON "public"."practitioner_payout" FOR UPDATE USING ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



ALTER TABLE "public"."practitioner_categories" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."practitioner_payout" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."practitioner_profiles" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."practitioner_socials" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."practitioner_verification_events" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."profile_contact" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."profiles" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "profiles_insert_own" ON "public"."profiles" FOR INSERT WITH CHECK (("auth"."uid"() = "id"));



CREATE POLICY "profiles_select_all" ON "public"."profiles" FOR SELECT USING (true);



CREATE POLICY "profiles_update_own" ON "public"."profiles" FOR UPDATE USING (("auth"."uid"() = "id")) WITH CHECK (("auth"."uid"() = "id"));



CREATE POLICY "psoc_select_all" ON "public"."practitioner_socials" FOR SELECT USING (true);



CREATE POLICY "psoc_write_own" ON "public"."practitioner_socials" USING ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



CREATE POLICY "pve_select_staff_or_self" ON "public"."practitioner_verification_events" FOR SELECT USING (("public"."is_admin"() OR ("auth"."uid"() = "practitioner_id")));



CREATE POLICY "rep_insert_own" ON "public"."reports" FOR INSERT WITH CHECK (("auth"."uid"() = "reporter_id"));



CREATE POLICY "rep_select" ON "public"."reports" FOR SELECT USING ((("auth"."uid"() = "reporter_id") OR "public"."is_admin"()));



CREATE POLICY "rep_update_admin" ON "public"."reports" FOR UPDATE USING ("public"."is_admin"()) WITH CHECK ("public"."is_admin"());



ALTER TABLE "public"."reports" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."request_offers" ENABLE ROW LEVEL SECURITY;


ALTER TABLE "public"."reviews" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "ro_select_party" ON "public"."request_offers" FOR SELECT USING ((("auth"."uid"() = "practitioner_id") OR ("auth"."uid"() = ( SELECT "br"."client_id"
   FROM "public"."booking_requests" "br"
  WHERE ("br"."id" = "request_offers"."request_id"))) OR "public"."is_admin"()));



CREATE POLICY "ro_update_own" ON "public"."request_offers" FOR UPDATE USING (("auth"."uid"() = "practitioner_id")) WITH CHECK (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "rv_insert_own" ON "public"."reviews" FOR INSERT WITH CHECK (("auth"."uid"() = "reviewer_id"));



CREATE POLICY "rv_select" ON "public"."reviews" FOR SELECT USING ((("direction" = 'c2p'::"public"."review_direction") OR ("auth"."uid"() = "reviewer_id") OR ("auth"."uid"() = "reviewee_id") OR "public"."is_admin"() OR (EXISTS ( SELECT 1
   FROM "public"."bookings" "b"
  WHERE (("b"."client_id" = "reviews"."reviewee_id") AND ("b"."practitioner_id" = "auth"."uid"()))))));



ALTER TABLE "public"."services" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "sub_insert_own" ON "public"."subscriptions" FOR INSERT WITH CHECK (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "sub_select" ON "public"."subscriptions" FOR SELECT USING ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



CREATE POLICY "sub_update" ON "public"."subscriptions" FOR UPDATE USING ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"())) WITH CHECK ((("auth"."uid"() = "practitioner_id") OR "public"."is_admin"()));



ALTER TABLE "public"."subscriptions" ENABLE ROW LEVEL SECURITY;


CREATE POLICY "svc_delete_own" ON "public"."services" FOR DELETE USING (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "svc_insert_own" ON "public"."services" FOR INSERT WITH CHECK (("auth"."uid"() = "practitioner_id"));



CREATE POLICY "svc_select_all" ON "public"."services" FOR SELECT USING (true);



CREATE POLICY "svc_update_own" ON "public"."services" FOR UPDATE USING (("auth"."uid"() = "practitioner_id")) WITH CHECK (("auth"."uid"() = "practitioner_id"));



ALTER TABLE "public"."user_identity" ENABLE ROW LEVEL SECURITY;




ALTER PUBLICATION "supabase_realtime" OWNER TO "postgres";





-- A new Supabase project grants ALL on every new table, sequence and function in public
-- to anon and authenticated (default privileges). The dump below only re-adds what
-- production grants; it never takes those defaults away. Clear them first so the result
-- matches production exactly, column-level grants included.
REVOKE ALL ON ALL TABLES IN SCHEMA "public" FROM "anon", "authenticated";
REVOKE ALL ON ALL SEQUENCES IN SCHEMA "public" FROM "anon", "authenticated";
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA "public" FROM "anon", "authenticated";

GRANT USAGE ON SCHEMA "public" TO "postgres";
GRANT USAGE ON SCHEMA "public" TO "anon";
GRANT USAGE ON SCHEMA "public" TO "authenticated";
GRANT USAGE ON SCHEMA "public" TO "service_role";




































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































































REVOKE ALL ON FUNCTION "public"."accept_offer"("p_offer_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."accept_offer"("p_offer_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."accept_offer"("p_offer_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."booking_counterparty_contact"("p_booking_id" "uuid") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."booking_counterparty_contact"("p_booking_id" "uuid") TO "authenticated";
GRANT ALL ON FUNCTION "public"."booking_counterparty_contact"("p_booking_id" "uuid") TO "service_role";



REVOKE ALL ON FUNCTION "public"."booking_status_guard"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."booking_status_guard"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."bump_jobs_done"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."bump_jobs_done"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."complete_booking"("p_booking_id" "uuid", "p_rating" integer, "p_proof_image_url" "text", "p_comment" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."complete_booking"("p_booking_id" "uuid", "p_rating" integer, "p_proof_image_url" "text", "p_comment" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."complete_booking"("p_booking_id" "uuid", "p_rating" integer, "p_proof_image_url" "text", "p_comment" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."create_request"("p_category" "public"."service_category", "p_booking_mode" "public"."booking_mode", "p_lat" double precision, "p_lng" double precision, "p_description" "text", "p_address" "text", "p_city" "text", "p_scheduled_at" timestamp with time zone, "p_budget_min" numeric, "p_budget_max" numeric, "p_image_url" "text", "p_target" "uuid", "p_consent" boolean, "p_expires_minutes" integer) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."create_request"("p_category" "public"."service_category", "p_booking_mode" "public"."booking_mode", "p_lat" double precision, "p_lng" double precision, "p_description" "text", "p_address" "text", "p_city" "text", "p_scheduled_at" timestamp with time zone, "p_budget_min" numeric, "p_budget_max" numeric, "p_image_url" "text", "p_target" "uuid", "p_consent" boolean, "p_expires_minutes" integer) TO "authenticated";
GRANT ALL ON FUNCTION "public"."create_request"("p_category" "public"."service_category", "p_booking_mode" "public"."booking_mode", "p_lat" double precision, "p_lng" double precision, "p_description" "text", "p_address" "text", "p_city" "text", "p_scheduled_at" timestamp with time zone, "p_budget_min" numeric, "p_budget_max" numeric, "p_image_url" "text", "p_target" "uuid", "p_consent" boolean, "p_expires_minutes" integer) TO "service_role";



REVOKE ALL ON FUNCTION "public"."feed_requests_for_practitioner"("p_studio_radius_km" numeric) FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."feed_requests_for_practitioner"("p_studio_radius_km" numeric) TO "authenticated";
GRANT ALL ON FUNCTION "public"."feed_requests_for_practitioner"("p_studio_radius_km" numeric) TO "service_role";



REVOKE ALL ON FUNCTION "public"."handle_new_user"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."handle_new_user"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."is_admin"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."is_admin"() TO "authenticated";
GRANT ALL ON FUNCTION "public"."is_admin"() TO "service_role";
GRANT ALL ON FUNCTION "public"."is_admin"() TO "anon";



REVOKE ALL ON FUNCTION "public"."make_offer"("p_request_id" "uuid", "p_price" numeric, "p_message" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."make_offer"("p_request_id" "uuid", "p_price" numeric, "p_message" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."make_offer"("p_request_id" "uuid", "p_price" numeric, "p_message" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."mark_payment_paid"("p_payment_id" "uuid", "p_reference" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."mark_payment_paid"("p_payment_id" "uuid", "p_reference" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."mark_payment_paid"("p_payment_id" "uuid", "p_reference" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."online_requires_subscription"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."online_requires_subscription"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."portfolio_from_proof"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."portfolio_from_proof"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."process_identity_verification"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."process_identity_verification"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."profiles_derive_full_name"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."profiles_derive_full_name"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."recompute_ratings"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."recompute_ratings"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."resolve_dispute"("p_payment_id" "uuid", "p_resolve_as" "public"."payment_status") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."resolve_dispute"("p_payment_id" "uuid", "p_resolve_as" "public"."payment_status") TO "authenticated";
GRANT ALL ON FUNCTION "public"."resolve_dispute"("p_payment_id" "uuid", "p_resolve_as" "public"."payment_status") TO "service_role";



REVOKE ALL ON FUNCTION "public"."resolve_report"("p_report_id" "uuid", "p_status" "public"."report_status", "p_resolution" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."resolve_report"("p_report_id" "uuid", "p_status" "public"."report_status", "p_resolution" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."resolve_report"("p_report_id" "uuid", "p_status" "public"."report_status", "p_resolution" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."reviews_enforce_parties"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."reviews_enforce_parties"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."save_business_profile"("p_business_name" "text", "p_categories" "public"."service_category"[], "p_service_mode" "public"."service_mode", "p_travel_radius_km" numeric, "p_requires_deposit" boolean, "p_bio" "text", "p_years_experience" integer, "p_deposit_percentage" integer, "p_instagram" "text", "p_facebook" "text", "p_tiktok" "text", "p_x_handle" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."save_business_profile"("p_business_name" "text", "p_categories" "public"."service_category"[], "p_service_mode" "public"."service_mode", "p_travel_radius_km" numeric, "p_requires_deposit" boolean, "p_bio" "text", "p_years_experience" integer, "p_deposit_percentage" integer, "p_instagram" "text", "p_facebook" "text", "p_tiktok" "text", "p_x_handle" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."save_business_profile"("p_business_name" "text", "p_categories" "public"."service_category"[], "p_service_mode" "public"."service_mode", "p_travel_radius_km" numeric, "p_requires_deposit" boolean, "p_bio" "text", "p_years_experience" integer, "p_deposit_percentage" integer, "p_instagram" "text", "p_facebook" "text", "p_tiktok" "text", "p_x_handle" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."search_providers"("p_lat" double precision, "p_lng" double precision, "p_category" "public"."service_category", "p_mode" "public"."booking_mode", "p_max_km" numeric, "p_city" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."search_providers"("p_lat" double precision, "p_lng" double precision, "p_category" "public"."service_category", "p_mode" "public"."booking_mode", "p_max_km" numeric, "p_city" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."search_providers"("p_lat" double precision, "p_lng" double precision, "p_category" "public"."service_category", "p_mode" "public"."booking_mode", "p_max_km" numeric, "p_city" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."set_practitioner_location"("p_lat" double precision, "p_lng" double precision, "p_address" "text", "p_city" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_practitioner_location"("p_lat" double precision, "p_lng" double precision, "p_address" "text", "p_city" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."set_practitioner_location"("p_lat" double precision, "p_lng" double precision, "p_address" "text", "p_city" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."set_practitioner_payout"("p_payshap_proxy" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_practitioner_payout"("p_payshap_proxy" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."set_practitioner_payout"("p_payshap_proxy" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."set_practitioner_slug"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_practitioner_slug"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."set_practitioner_verification"("p_practitioner_id" "uuid", "p_status" "public"."verification_status", "p_note" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_practitioner_verification"("p_practitioner_id" "uuid", "p_status" "public"."verification_status", "p_note" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."set_practitioner_verification"("p_practitioner_id" "uuid", "p_status" "public"."verification_status", "p_note" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."set_profile_contact"("p_phone" "text", "p_whatsapp_number" "text", "p_home_address" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_profile_contact"("p_phone" "text", "p_whatsapp_number" "text", "p_home_address" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."set_profile_contact"("p_phone" "text", "p_whatsapp_number" "text", "p_home_address" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."set_updated_at"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."set_updated_at"() TO "service_role";



GRANT ALL ON FUNCTION "public"."slugify"("txt" "text") TO "anon";
GRANT ALL ON FUNCTION "public"."slugify"("txt" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."slugify"("txt" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."sync_verification_to_profile"() FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."sync_verification_to_profile"() TO "service_role";



REVOKE ALL ON FUNCTION "public"."validate_sa_id"("p_id" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."validate_sa_id"("p_id" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."validate_sa_id"("p_id" "text") TO "service_role";



REVOKE ALL ON FUNCTION "public"."verify_payment"("p_payment_id" "uuid", "p_verified" boolean, "p_dispute_reason" "text") FROM PUBLIC;
GRANT ALL ON FUNCTION "public"."verify_payment"("p_payment_id" "uuid", "p_verified" boolean, "p_dispute_reason" "text") TO "authenticated";
GRANT ALL ON FUNCTION "public"."verify_payment"("p_payment_id" "uuid", "p_verified" boolean, "p_dispute_reason" "text") TO "service_role";























































































GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."booking_requests" TO "anon";
GRANT ALL ON TABLE "public"."booking_requests" TO "authenticated";
GRANT ALL ON TABLE "public"."booking_requests" TO "service_role";



GRANT SELECT("city") ON TABLE "public"."booking_requests" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."bookings" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."bookings" TO "authenticated";
GRANT ALL ON TABLE "public"."bookings" TO "service_role";



GRANT UPDATE("status") ON TABLE "public"."bookings" TO "authenticated";



GRANT UPDATE("cancel_reason") ON TABLE "public"."bookings" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."device_push_tokens" TO "anon";
GRANT ALL ON TABLE "public"."device_push_tokens" TO "authenticated";
GRANT ALL ON TABLE "public"."device_push_tokens" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."messages" TO "anon";
GRANT ALL ON TABLE "public"."messages" TO "authenticated";
GRANT ALL ON TABLE "public"."messages" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."payments" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."payments" TO "authenticated";
GRANT ALL ON TABLE "public"."payments" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."portfolio_items" TO "anon";
GRANT ALL ON TABLE "public"."portfolio_items" TO "authenticated";
GRANT ALL ON TABLE "public"."portfolio_items" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."practitioner_categories" TO "anon";
GRANT ALL ON TABLE "public"."practitioner_categories" TO "authenticated";
GRANT ALL ON TABLE "public"."practitioner_categories" TO "service_role";



GRANT REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."practitioner_profiles" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."practitioner_profiles" TO "authenticated";
GRANT ALL ON TABLE "public"."practitioner_profiles" TO "service_role";



GRANT SELECT("id") ON TABLE "public"."practitioner_profiles" TO "anon";
GRANT INSERT("id") ON TABLE "public"."practitioner_profiles" TO "authenticated";



GRANT SELECT("business_name") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("bio") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("years_experience") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("service_mode") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("base_address") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("travel_radius_km") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("is_online") ON TABLE "public"."practitioner_profiles" TO "anon";
GRANT UPDATE("is_online") ON TABLE "public"."practitioner_profiles" TO "authenticated";



GRANT SELECT("requires_deposit") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("deposit_percentage") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("verification_status") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("verified_at") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("rating") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("rating_count") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("jobs_done") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("created_at") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("updated_at") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("base_lat") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("base_lng") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("slug") ON TABLE "public"."practitioner_profiles" TO "anon";



GRANT SELECT("city") ON TABLE "public"."practitioner_profiles" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."practitioner_socials" TO "anon";
GRANT ALL ON TABLE "public"."practitioner_socials" TO "authenticated";
GRANT ALL ON TABLE "public"."practitioner_socials" TO "service_role";



GRANT REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."profiles" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."profiles" TO "authenticated";
GRANT ALL ON TABLE "public"."profiles" TO "service_role";



GRANT SELECT("id") ON TABLE "public"."profiles" TO "anon";
GRANT INSERT("id") ON TABLE "public"."profiles" TO "authenticated";



GRANT SELECT("full_name") ON TABLE "public"."profiles" TO "anon";
GRANT INSERT("full_name"),UPDATE("full_name") ON TABLE "public"."profiles" TO "authenticated";



GRANT SELECT("avatar_url") ON TABLE "public"."profiles" TO "anon";
GRANT INSERT("avatar_url"),UPDATE("avatar_url") ON TABLE "public"."profiles" TO "authenticated";



GRANT SELECT("is_practitioner") ON TABLE "public"."profiles" TO "anon";
GRANT UPDATE("is_practitioner") ON TABLE "public"."profiles" TO "authenticated";



GRANT SELECT("client_rating") ON TABLE "public"."profiles" TO "anon";



GRANT SELECT("client_rating_count") ON TABLE "public"."profiles" TO "anon";



GRANT SELECT("created_at") ON TABLE "public"."profiles" TO "anon";



GRANT INSERT("first_name"),UPDATE("first_name") ON TABLE "public"."profiles" TO "authenticated";



GRANT INSERT("last_name"),UPDATE("last_name") ON TABLE "public"."profiles" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."services" TO "anon";
GRANT ALL ON TABLE "public"."services" TO "authenticated";
GRANT ALL ON TABLE "public"."services" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."practitioner_directory" TO "anon";
GRANT ALL ON TABLE "public"."practitioner_directory" TO "authenticated";
GRANT ALL ON TABLE "public"."practitioner_directory" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."practitioner_payout" TO "anon";
GRANT ALL ON TABLE "public"."practitioner_payout" TO "authenticated";
GRANT ALL ON TABLE "public"."practitioner_payout" TO "service_role";



GRANT ALL ON TABLE "public"."practitioner_verification_events" TO "authenticated";
GRANT ALL ON TABLE "public"."practitioner_verification_events" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."profile_contact" TO "anon";
GRANT ALL ON TABLE "public"."profile_contact" TO "authenticated";
GRANT ALL ON TABLE "public"."profile_contact" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."reports" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."reports" TO "authenticated";
GRANT ALL ON TABLE "public"."reports" TO "service_role";



GRANT INSERT("reporter_id") ON TABLE "public"."reports" TO "authenticated";



GRANT INSERT("reported_user_id") ON TABLE "public"."reports" TO "authenticated";



GRANT INSERT("booking_id") ON TABLE "public"."reports" TO "authenticated";



GRANT INSERT("reason") ON TABLE "public"."reports" TO "authenticated";



GRANT INSERT("details") ON TABLE "public"."reports" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."request_offers" TO "anon";
GRANT ALL ON TABLE "public"."request_offers" TO "authenticated";
GRANT ALL ON TABLE "public"."request_offers" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."reviews" TO "anon";
GRANT ALL ON TABLE "public"."reviews" TO "authenticated";
GRANT ALL ON TABLE "public"."reviews" TO "service_role";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."subscriptions" TO "anon";
GRANT SELECT,REFERENCES,TRIGGER,TRUNCATE,MAINTAIN ON TABLE "public"."subscriptions" TO "authenticated";
GRANT ALL ON TABLE "public"."subscriptions" TO "service_role";



GRANT INSERT("practitioner_id") ON TABLE "public"."subscriptions" TO "authenticated";



GRANT INSERT("plan") ON TABLE "public"."subscriptions" TO "authenticated";



GRANT INSERT("status") ON TABLE "public"."subscriptions" TO "authenticated";



GRANT INSERT("trial_ends_at") ON TABLE "public"."subscriptions" TO "authenticated";



GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLE "public"."user_identity" TO "anon";
GRANT ALL ON TABLE "public"."user_identity" TO "authenticated";
GRANT ALL ON TABLE "public"."user_identity" TO "service_role";









ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON SEQUENCES TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON FUNCTIONS TO "service_role";






ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "postgres";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT SELECT,REFERENCES,TRIGGER,MAINTAIN ON TABLES TO "anon";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "authenticated";
ALTER DEFAULT PRIVILEGES FOR ROLE "postgres" IN SCHEMA "public" GRANT ALL ON TABLES TO "service_role";


-- ---------------------------------------------------------------------------------------
-- Outside the public schema. `supabase db dump` skips Supabase-managed schemas, but the
-- app depends on these.
-- ---------------------------------------------------------------------------------------

-- Every signup gets a profile row.
CREATE OR REPLACE TRIGGER "on_auth_user_created" AFTER INSERT ON "auth"."users"
  FOR EACH ROW EXECUTE FUNCTION "public"."handle_new_user"();

-- Storage buckets. Uploads go under a folder named after the uploader's user id.
INSERT INTO "storage"."buckets" ("id", "name", "public") VALUES
  ('avatars', 'avatars', true),
  ('portfolio', 'portfolio', true),
  ('proof-private', 'proof-private', false),
  ('request-photos', 'request-photos', true)
ON CONFLICT ("id") DO NOTHING;

CREATE POLICY "avatars_read" ON "storage"."objects" FOR SELECT TO public
  USING (("bucket_id" = 'avatars'::"text"));
CREATE POLICY "avatars_insert_own" ON "storage"."objects" FOR INSERT TO public
  WITH CHECK ((("bucket_id" = 'avatars'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "avatars_update_own" ON "storage"."objects" FOR UPDATE TO public
  USING ((("bucket_id" = 'avatars'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "avatars_delete_own" ON "storage"."objects" FOR DELETE TO public
  USING ((("bucket_id" = 'avatars'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));

CREATE POLICY "portfolio_read" ON "storage"."objects" FOR SELECT TO public
  USING (("bucket_id" = 'portfolio'::"text"));
CREATE POLICY "portfolio_insert_own" ON "storage"."objects" FOR INSERT TO public
  WITH CHECK ((("bucket_id" = 'portfolio'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "portfolio_update_own" ON "storage"."objects" FOR UPDATE TO public
  USING ((("bucket_id" = 'portfolio'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "portfolio_delete_own" ON "storage"."objects" FOR DELETE TO public
  USING ((("bucket_id" = 'portfolio'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));

CREATE POLICY "proof_read_own" ON "storage"."objects" FOR SELECT TO public
  USING ((("bucket_id" = 'proof-private'::"text") AND ((("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text") OR "public"."is_admin"())));
CREATE POLICY "proof_insert_own" ON "storage"."objects" FOR INSERT TO public
  WITH CHECK ((("bucket_id" = 'proof-private'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "proof_update_own" ON "storage"."objects" FOR UPDATE TO public
  USING ((("bucket_id" = 'proof-private'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "proof_delete_own" ON "storage"."objects" FOR DELETE TO public
  USING ((("bucket_id" = 'proof-private'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));

CREATE POLICY "reqphotos_read" ON "storage"."objects" FOR SELECT TO public
  USING (("bucket_id" = 'request-photos'::"text"));
CREATE POLICY "reqphotos_insert_own" ON "storage"."objects" FOR INSERT TO public
  WITH CHECK ((("bucket_id" = 'request-photos'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "reqphotos_update_own" ON "storage"."objects" FOR UPDATE TO public
  USING ((("bucket_id" = 'request-photos'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));
CREATE POLICY "reqphotos_delete_own" ON "storage"."objects" FOR DELETE TO public
  USING ((("bucket_id" = 'request-photos'::"text") AND (("storage"."foldername"("name"))[1] = ("auth"."uid"())::"text")));

-- Open requests expire on their own.
SELECT "cron"."schedule"(
  'expire-open-requests',
  '*/5 * * * *',
  $$update public.booking_requests set status = 'expired' where status = 'open' and expires_at < now()$$
);
