-- Nationality on Profile, and the pro's town on public profiles.
--
-- 1. profile_contact.nationality: chosen on Profile after the shorter sign-up. It lives with
--    the other private contact details (row-secured to the person, their counterparties and
--    admins), not on `profiles`, which is publicly readable. user_identity cannot hold it:
--    that row needs an ID number, and the ID number is now optional.
--
-- 2. set_profile_contact() takes p_nationality. The old three-argument function is dropped,
--    not overloaded: PostgREST resolves rpc() calls by argument names, and two candidates
--    that both accept the same three named arguments would make every existing call
--    ambiguous.
--
-- 3. practitioner_directory exposes `city`, and anon may read that one column, so the public
--    profile page can say where a pro works without printing their street address.
--    Not done here: anon still holds SELECT on base_address, base_lat and base_lng. Revoking
--    those needs every anon caller checked first, and is a separate change.

alter table public.profile_contact
  add column if not exists nationality text
  constraint profile_contact_nationality_iso check (nationality is null or nationality ~ '^[A-Z]{2}$');

comment on column public.profile_contact.nationality is
  'ISO 3166-1 alpha-2 code, e.g. ZA. Set on Profile. Decides whether Profile asks for an SA ID number or a passport number.';

drop function if exists public.set_profile_contact(text, text, text);

create function public.set_profile_contact(
  p_phone text default null,
  p_whatsapp_number text default null,
  p_home_address text default null,
  p_nationality text default null
) returns void
  language plpgsql security definer
  set search_path to 'public'
as $$
declare
  caller uuid := auth.uid();
  nat text := nullif(upper(btrim(coalesce(p_nationality, ''))), '');
begin
  if caller is null then raise exception 'not authenticated'; end if;
  if nat is not null and nat !~ '^[A-Z]{2}$' then
    raise exception 'nationality must be a two-letter country code' using errcode = '22023';
  end if;

  insert into public.profile_contact (user_id, phone, whatsapp_number, home_address, nationality)
  values (
    caller,
    nullif(btrim(coalesce(p_phone, '')), ''),
    nullif(btrim(coalesce(p_whatsapp_number, '')), ''),
    nullif(btrim(coalesce(p_home_address, '')), ''),
    nat
  )
  on conflict (user_id) do update set
    -- phone and nationality keep their value when not sent; the other two are replaced,
    -- exactly as before this migration.
    phone           = coalesce(excluded.phone,       public.profile_contact.phone),
    whatsapp_number = excluded.whatsapp_number,
    home_address    = excluded.home_address,
    nationality     = coalesce(excluded.nationality, public.profile_contact.nationality),
    updated_at      = now();
end;
$$;

alter function public.set_profile_contact(text, text, text, text) owner to postgres;
revoke all on function public.set_profile_contact(text, text, text, text) from public;
grant all on function public.set_profile_contact(text, text, text, text) to authenticated;
grant all on function public.set_profile_contact(text, text, text, text) to service_role;

-- New columns can only be added at the end of a view.
create or replace view public.practitioner_directory with (security_invoker = on) as
 select pp.id,
    pp.slug,
    pp.business_name,
    pp.bio,
    pp.years_experience,
    pp.service_mode,
    pp.base_address,
    pp.base_lat,
    pp.base_lng,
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

-- The view is security_invoker, so anon needs the column on the table as well.
grant select (city) on table public.practitioner_profiles to anon;
