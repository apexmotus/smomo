-- Close public access to a pro's base: base_address, base_lat, base_lng and base_location.
--
-- Before this, anyone holding the anon key (it ships in every browser bundle) could read every
-- pro's street address and exact coordinates from PostgREST, and every signed-in user could
-- read them plus the PostGIS point. Many pros work from home, so that is a home address.
--
-- Who still needs them, and how they get them now:
--   * the matching RPCs (search_providers, feed_requests_for_practitioner, set_practitioner_location,
--     verify_payment) are SECURITY DEFINER and keep reading the table as its owner;
--   * the pro themself and admins: practitioner_bases(), below;
--   * the public city pages ("pros in Johannesburg"): public_providers_in_city(), below, which
--     matches on the address inside the database and returns listing columns only.

-- 1. The read model drops the four columns. A view column cannot be dropped in place, so the
--    view is recreated with the same definition minus those columns, and its grants restored.
drop view public.practitioner_directory;

create view public.practitioner_directory with (security_invoker = on) as
 select pp.id,
    pp.slug,
    pp.business_name,
    pp.bio,
    pp.years_experience,
    pp.service_mode,
    pp.travel_radius_km,
    pp.is_online,
    pp.requires_deposit,
    pp.deposit_percentage,
    pp.verification_status,
    pp.verified_at,
    pp.rating,
    pp.rating_count,
    pp.jobs_done,
    pp.created_at,
    pp.updated_at,
    p.full_name,
    p.avatar_url,
    coalesce(( select array_agg(pc.category order by pc.category) as array_agg
           from public.practitioner_categories pc
          where pc.practitioner_id = pp.id), '{}'::public.service_category[]) as categories,
    coalesce(( select jsonb_object_agg(ps.platform, ps.handle) as jsonb_object_agg
           from public.practitioner_socials ps
          where ps.practitioner_id = pp.id), '{}'::jsonb) as socials,
    ( select min(s.indicative_price_zar) as min
           from public.services s
          where s.practitioner_id = pp.id and s.is_active) as min_price,
    pp.city
   from public.practitioner_profiles pp
     join public.profiles p on p.id = pp.id;

alter view public.practitioner_directory owner to postgres;
comment on view public.practitioner_directory is
  'Read model for provider listings and public profiles. Aggregates the 4NF category/social tables and exposes min_price. Excludes payout details and the base address/coordinates by construction.';
grant select, references, trigger, maintain on table public.practitioner_directory to anon;
grant all on table public.practitioner_directory to authenticated;
grant all on table public.practitioner_directory to service_role;

-- 2. The table itself. anon already has per-column grants, so revoking three of them is enough.
revoke select (base_address, base_lat, base_lng) on table public.practitioner_profiles from anon;

-- authenticated has a table-wide SELECT, which overrides any column revoke, so it is replaced
-- by a grant on every column except the four.
revoke select on table public.practitioner_profiles from authenticated;
grant select (
  id, business_name, bio, years_experience, service_mode, travel_radius_km, is_online,
  requires_deposit, deposit_percentage, verification_status, verified_at, rating, rating_count,
  jobs_done, created_at, updated_at, slug, city
) on table public.practitioner_profiles to authenticated;

-- 3. The base, for the people allowed to see it: the pro themself, and admins.
create function public.practitioner_bases(p_ids uuid[])
returns table (id uuid, base_address text, base_lat double precision, base_lng double precision)
  language sql stable security definer
  set search_path to ''
as $$
  select pp.id, pp.base_address, pp.base_lat, pp.base_lng
  from public.practitioner_profiles pp
  where pp.id = any (p_ids)
    and (pp.id = (select auth.uid()) or public.is_admin());
$$;

alter function public.practitioner_bases(uuid[]) owner to postgres;
revoke all on function public.practitioner_bases(uuid[]) from public;
grant execute on function public.practitioner_bases(uuid[]) to authenticated;
grant execute on function public.practitioner_bases(uuid[]) to service_role;

comment on function public.practitioner_bases(uuid[]) is
  'Base address and coordinates for the given pros, returning only the caller''s own row, or any row for an admin.';

-- 4. The public city pages. Same rule the API used to apply through the view (verified pros whose
--    base address mentions the city, best rated first), now applied here so the address itself
--    is never returned. `total` is the full match count, for paging.
create function public.public_providers_in_city(
  p_city text,
  p_category public.service_category default null,
  p_limit integer default 20,
  p_offset integer default 0
)
returns table (
  id uuid, slug text, business_name text, categories public.service_category[], rating numeric,
  rating_count integer, jobs_done integer, avatar_url text, min_price numeric, total bigint
)
  language sql stable security definer
  set search_path to ''
as $$
  select d.id, d.slug, d.business_name, d.categories, d.rating, d.rating_count, d.jobs_done,
         d.avatar_url, d.min_price, count(*) over () as total
  from public.practitioner_directory d
  join public.practitioner_profiles pp on pp.id = d.id
  where d.verification_status = 'verified'
    and (p_category is null or p_category = any (d.categories))
    -- Wildcards in the city are matched literally.
    and pp.base_address ilike '%' || replace(replace(replace(btrim(p_city), '\', '\\'), '%', '\%'), '_', '\_') || '%'
  order by d.rating desc nulls last
  limit least(greatest(p_limit, 1), 100) offset greatest(p_offset, 0);
$$;

alter function public.public_providers_in_city(text, public.service_category, integer, integer) owner to postgres;
revoke all on function public.public_providers_in_city(text, public.service_category, integer, integer) from public;
grant execute on function public.public_providers_in_city(text, public.service_category, integer, integer) to anon;
grant execute on function public.public_providers_in_city(text, public.service_category, integer, integer) to authenticated;
grant execute on function public.public_providers_in_city(text, public.service_category, integer, integer) to service_role;

-- 5. search_providers returned every online pro's exact base_lat/base_lng to any signed-in user
--    (Discover). Nothing in the apps reads them (only distance_km is shown), so they now come
--    back null. The columns stay, so callers and the return type are unchanged. The body is
--    the baseline's, word for word, apart from that one line.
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
    null::double precision as lat, null::double precision as lng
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
