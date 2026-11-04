-- Admin confirms one requested item (layout, multimedia, catering, transport) as ready:
-- 'in_progress' (Diproses) -> 'ready' (Siap). p_item_id is ignored for 'layout' (it lives on the booking row).
create function public.confirm_prep_item(p_booking_id uuid, p_kind text, p_item_id uuid default null)
returns void language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  b public.bookings;
begin
  if not private.has_role('facility_admin') then
    raise exception 'FORBIDDEN: Anda tidak berwenang mengonfirmasi persiapan.' using errcode = '42501';
  end if;
  select * into b from public.bookings where id = p_booking_id for update;
  if not found then
    raise exception 'NOT_FOUND: Pemesanan tidak ditemukan.' using errcode = 'P0002';
  elsif b.status <> 'confirmed' then
    raise exception 'INVALID_STATUS: Hanya pemesanan terkonfirmasi yang persiapannya dapat dikonfirmasi.' using errcode = '22023';
  end if;

  case p_kind
    when 'layout' then
      update public.bookings set layout_status = 'ready' where id = b.id and layout_status = 'in_progress';
    when 'facility' then
      update public.booking_facilities set fulfillment_status = 'ready'
      where id = p_item_id and booking_id = b.id and fulfillment_status = 'in_progress';
    when 'catering' then
      update public.booking_catering set status = 'ready'
      where id = p_item_id and booking_id = b.id and status = 'in_progress';
    when 'transport' then
      update public.booking_transport set status = 'ready'
      where id = p_item_id and booking_id = b.id and status = 'in_progress';
    else
      raise exception 'VALIDATION: Jenis item tidak dikenal.' using errcode = '22023';
  end case;
  if not found then
    raise exception 'INVALID_STATUS: Item tidak ditemukan atau sudah tidak berstatus diproses.' using errcode = '22023';
  end if;

  perform private.audit('booking.prep_confirmed', 'booking', b.id::text,
    jsonb_build_object('kind', p_kind, 'item_id', p_item_id, 'by', v_uid));
end $$;
