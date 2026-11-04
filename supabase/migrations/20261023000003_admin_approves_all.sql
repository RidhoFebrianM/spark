-- Two-role operation (client decision 2026-10-23): employees book, super_admin manages everything.
-- The enum keeps the finer roles (has_role already lets super_admin act as any of them); the app
-- only creates `employee` and `super_admin` accounts.

-- One approval covers the room and every requested item: requested items move from
-- 'pending' to 'in_progress' (accepted, being prepared).
create or replace function public.approve_booking(p_booking_id uuid) returns public.bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  b public.bookings;
begin
  if not private.has_role('approver') then
    raise exception 'FORBIDDEN: Anda tidak berwenang menyetujui pengajuan.' using errcode = '42501';
  end if;
  perform private.expire_pending_bookings();
  select * into b from public.bookings where id = p_booking_id for update;
  if not found then
    raise exception 'NOT_FOUND: Pemesanan tidak ditemukan.' using errcode = 'P0002';
  elsif b.status <> 'pending_approval' then
    raise exception 'INVALID_STATUS: Hanya pengajuan yang menunggu persetujuan yang dapat disetujui.' using errcode = '22023';
  end if;

  update public.bookings
  set status = 'confirmed', approved_by = v_uid, approved_at = now(), expires_at = null,
      layout_status = case when layout_status = 'pending' then 'in_progress' else layout_status end
  where id = b.id returning * into b;
  update public.booking_facilities set fulfillment_status = 'in_progress'
  where booking_id = b.id and fulfillment_status = 'pending';
  update public.booking_catering set status = 'in_progress' where booking_id = b.id and status = 'pending';
  update public.booking_transport set status = 'in_progress' where booking_id = b.id and status = 'pending';

  insert into public.booking_approvals (booking_id, approver_id, decision) values (b.id, v_uid, 'approved');
  perform private.audit('booking.approved', 'booking', b.id::text);
  perform private.notify(b.organizer_id, 'Pemesanan disetujui',
    format('Pemesanan %s beserta semua permintaannya telah disetujui.', b.booking_code), 'booking_approved', b.id);
  return b;
end $$;

-- Admins learn about new requests without polling the inbox.
create function private.notify_admins_pending() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.notifications (user_id, title, body, type, related_booking_id)
  select ur.user_id, 'Pengajuan baru', format('Pemesanan %s menunggu persetujuan.', new.booking_code),
         'booking_pending', new.id
  from public.user_roles ur join public.profiles p on p.id = ur.user_id
  where ur.role = 'super_admin' and p.is_active and ur.user_id <> new.organizer_id;
  return null;
end $$;
create trigger bookings_notify_admins after insert on public.bookings
  for each row when (new.status = 'pending_approval') execute function private.notify_admins_pending();
