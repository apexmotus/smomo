-- Phase B: optional needs on a request, how far a request reached, and "Was this the look?".
--
-- Merge after 20261209000200_fix_make_offer_categories (PR #8): this file replaces make_offer
-- with a version that takes p_needs_met and carries that fix.

-- ───────────── 1. Needs ─────────────
-- A client may ask for any of these. They describe what the client wants from the appointment,
-- never a condition the client has. The labels live in packages/shared (REQUEST_NEEDS).

alter table public.booking_requests
  add column if not exists needs text[] not null default '{}'
    constraint booking_requests_needs_known
    check (needs <@ array['fragrance_free', 'sensitive_skin', 'patch_test', 'gentle', 'latex_free']),
  add column if not exists needs_note text
    constraint booking_requests_needs_note_len check (char_length(needs_note) <= 300);

comment on column public.booking_requests.needs is 'Optional needs the client asked for (keys, see REQUEST_NEEDS in packages/shared).';
comment on column public.booking_requests.needs_note is 'Optional free text about the needs, e.g. a brand that works for them.';

alter table public.request_offers
  add column if not exists needs_met text[] not null default '{}';

comment on column public.request_offers.needs_met is 'Which of the request''s needs the pro says this offer meets. Always a subset of booking_requests.needs (make_offer checks).';

-- create_request: same body as the baseline, plus the two needs arguments. The old signature is
-- dropped, not overloaded, so rpc() calls by argument name stay unambiguous; a caller that does
-- not send the new arguments still resolves to this function through their defaults.
drop function if exists public.create_request(public.service_category, public.booking_mode, double precision, double precision, text, text, text, timestamp with time zone, numeric, numeric, text, uuid, boolean, integer);

create function public.create_request(
  p_category public.service_category,
  p_booking_mode public.booking_mode,
  p_lat double precision default null,
  p_lng double precision default null,
  p_description text default null,
  p_address text default null,
  p_city text default null,
  p_scheduled_at timestamp with time zone default null,
  p_budget_min numeric default null,
  p_budget_max numeric default null,
  p_image_url text default null,
  p_target uuid default null,
  p_consent boolean default false,
  p_expires_minutes integer default 30,
  p_needs text[] default '{}',
  p_needs_note text default null
) returns uuid
  language plpgsql security definer
  set search_path to 'public', 'extensions'
as $$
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
    status, expires_at, client_consented_to_portfolio, needs, needs_note
  ) values (
    auth.uid(), p_target, p_category, p_description, p_booking_mode,
    v_point, p_lat, p_lng, p_address, nullif(btrim(p_city), ''),
    p_scheduled_at, p_budget_min, p_budget_max, p_image_url,
    'open', v_expires, p_consent,
    -- Each need once, whatever order or repeats the caller sent. Unknown keys fail the column check.
    coalesce((select array_agg(distinct n order by n) from unnest(p_needs) as n), '{}'),
    nullif(btrim(coalesce(p_needs_note, '')), '')
  ) returning id into new_id;
  return new_id;
end;
$$;

alter function public.create_request(public.service_category, public.booking_mode, double precision, double precision, text, text, text, timestamp with time zone, numeric, numeric, text, uuid, boolean, integer, text[], text) owner to postgres;
revoke all on function public.create_request(public.service_category, public.booking_mode, double precision, double precision, text, text, text, timestamp with time zone, numeric, numeric, text, uuid, boolean, integer, text[], text) from public;
grant all on function public.create_request(public.service_category, public.booking_mode, double precision, double precision, text, text, text, timestamp with time zone, numeric, numeric, text, uuid, boolean, integer, text[], text) to authenticated;
grant all on function public.create_request(public.service_category, public.booking_mode, double precision, double precision, text, text, text, timestamp with time zone, numeric, numeric, text, uuid, boolean, integer, text[], text) to service_role;

-- make_offer: the pro says which needs the offer meets. Carries the categories fix from
-- 20261209000200 (practitioner_categories, not the dropped column).
drop function if exists public.make_offer(uuid, numeric, text);

create function public.make_offer(
  p_request_id uuid,
  p_price numeric,
  p_message text default null,
  p_needs_met text[] default '{}'
) returns uuid
  language plpgsql security definer
  set search_path to 'public'
as $$
declare
  caller uuid := auth.uid();
  me record;
  req record;
  sub_ok boolean;
  offer_id uuid;
  v_met text[];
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
  if not exists (select 1 from public.practitioner_categories pc
                  where pc.practitioner_id = caller and pc.category = req.category) then
    raise exception 'category not offered';
  end if;

  v_met := coalesce((select array_agg(distinct n order by n) from unnest(p_needs_met) as n), '{}');
  if not (v_met <@ req.needs) then
    raise exception 'an offer can only meet needs the client asked for';
  end if;

  insert into public.request_offers (request_id, practitioner_id, offered_price_zar, message, status, needs_met)
  values (p_request_id, caller, p_price, p_message, 'pending', v_met)
  on conflict (request_id, practitioner_id)
  do update set offered_price_zar = excluded.offered_price_zar,
               message = excluded.message,
               needs_met = excluded.needs_met,
               status = 'pending',
               created_at = now()
  returning id into offer_id;
  return offer_id;
end;
$$;

alter function public.make_offer(uuid, numeric, text, text[]) owner to postgres;
revoke all on function public.make_offer(uuid, numeric, text, text[]) from public;
grant all on function public.make_offer(uuid, numeric, text, text[]) to authenticated;
grant all on function public.make_offer(uuid, numeric, text, text[]) to service_role;

-- ───────────── 2. Who can see a request ─────────────
-- One rule, used by the pro's feed and by the client's "sent to N pros" count, so the two can
-- never disagree. The conditions are the baseline feed's, unchanged; the pro-level gates
-- (verified, online, subscription) stay with each caller.
create function public.pro_sees_request(
  me public.practitioner_profiles,
  br public.booking_requests,
  p_studio_radius_km numeric
) returns boolean
  language sql stable
  set search_path to 'public', 'extensions'
as $$
  select br.status = 'open'
    and br.expires_at > now()
    and br.client_id <> me.id
    and (br.target_practitioner_id is null or br.target_practitioner_id = me.id)
    and exists (select 1 from public.practitioner_categories pc
                 where pc.practitioner_id = me.id and pc.category = br.category)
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
    );
$$;

alter function public.pro_sees_request(public.practitioner_profiles, public.booking_requests, numeric) owner to postgres;
-- Internal: only the SECURITY DEFINER functions below call it.
revoke all on function public.pro_sees_request(public.practitioner_profiles, public.booking_requests, numeric) from public, anon, authenticated;

-- The feed gains needs and needs_note. A new result column means a new return type, so the
-- function is dropped and recreated; the rows it returns are decided exactly as before.
drop function if exists public.feed_requests_for_practitioner(numeric);

create function public.feed_requests_for_practitioner(p_studio_radius_km numeric default 50)
returns table (
  request_id uuid, client_id uuid, client_name text, client_rating numeric,
  category public.service_category, description text, booking_mode public.booking_mode,
  city text, scheduled_at timestamp with time zone, budget_min numeric, budget_max numeric,
  image_url text, expires_at timestamp with time zone, distance_km numeric, has_offered boolean,
  created_at timestamp with time zone, needs text[], needs_note text
)
  language plpgsql stable security definer
  set search_path to 'public', 'extensions'
as $$
declare
  caller uuid := auth.uid();
  me     public.practitioner_profiles;
  sub_ok boolean;
begin
  select * into me from public.practitioner_profiles where id = caller;
  if me.id is null then return; end if;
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
    br.created_at,
    br.needs, br.needs_note
  from public.booking_requests br
  join public.profiles pr on pr.id = br.client_id
  where public.pro_sees_request(me, br, p_studio_radius_km)
  order by br.created_at desc;
end;
$$;

alter function public.feed_requests_for_practitioner(numeric) owner to postgres;
revoke all on function public.feed_requests_for_practitioner(numeric) from public;
grant all on function public.feed_requests_for_practitioner(numeric) to authenticated;
grant all on function public.feed_requests_for_practitioner(numeric) to service_role;

-- How many pros can see a request right now: verified, online, subscribed, and passing the same
-- rule as the feed. For the request's own client (and admins), on the request page.
create function public.request_reach(p_request_id uuid)
returns integer
  language plpgsql stable security definer
  set search_path to 'public', 'extensions'
as $$
declare
  br public.booking_requests;
begin
  select * into br from public.booking_requests where id = p_request_id;
  if br.id is null or (br.client_id <> auth.uid() and not public.is_admin()) then
    raise exception 'request not found' using errcode = 'P0001';
  end if;
  return (
    select count(*)::integer
    from public.practitioner_profiles pp
    join public.subscriptions s on s.practitioner_id = pp.id and s.status in ('trialing', 'active')
    where pp.verification_status = 'verified'
      and pp.is_online
      and public.pro_sees_request(pp, br, 50)
  );
end;
$$;

alter function public.request_reach(uuid) owner to postgres;
revoke all on function public.request_reach(uuid) from public;
grant execute on function public.request_reach(uuid) to authenticated;
grant execute on function public.request_reach(uuid) to service_role;

-- ───────────── 3. "Was this the look?" ─────────────
alter table public.reviews
  add column if not exists look_match text
    constraint reviews_look_match_values check (look_match in ('yes', 'close', 'no'))
    constraint reviews_look_match_c2p_only check (look_match is null or direction = 'c2p');

comment on column public.reviews.look_match is 'Client''s answer to "Was this the look?" (yes, close, no). Client-to-pro reviews only.';
