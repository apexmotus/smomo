-- make_offer() checked `req.category = any(me.categories)`, but practitioner_profiles.categories
-- was dropped when categories moved to practitioner_categories (4NF, migration 08). PL/pgSQL
-- resolves record fields at run time, so the function still compiled and every call failed with
-- `record "me" has no field "categories"`: no pro could send an offer.
--
-- The body below is the baseline's, word for word, apart from that one check, which now reads
-- practitioner_categories the way feed_requests_for_practitioner already does.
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
  if not exists (select 1 from public.practitioner_categories pc
                  where pc.practitioner_id = caller and pc.category = req.category) then
    raise exception 'category not offered';
  end if;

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
