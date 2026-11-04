-- Car booking (client request 2026-11-04): employees book an operational car for a trip, independent of
-- room bookings; super_admin manages the fleet and approves like room bookings. Lead time, max advance,
-- approval_required and pending expiry come from booking_policies; trips may span several days.

create table public.vehicles (
  id uuid primary key default gen_random_uuid(),
  name text not null check (length(trim(name)) > 0),
  plate_number text not null unique check (length(trim(plate_number)) > 0),
  seat_capacity int not null check (seat_capacity > 0),
  is_active boolean not null default true,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create sequence public.vehicle_booking_code_seq;

create table public.vehicle_bookings (
  id uuid primary key default gen_random_uuid(),
  booking_code text not null unique,
  organizer_id uuid not null references public.profiles (id),
  vehicle_id uuid not null references public.vehicles (id),
  purpose text not null check (length(trim(purpose)) > 0),
  destination text not null check (length(trim(destination)) > 0),
  passenger_count int not null check (passenger_count > 0),
  start_at timestamptz not null,
  end_at timestamptz not null,
  status public.booking_status not null,
  expires_at timestamptz,
  approved_by uuid references public.profiles (id),
  approved_at timestamptz,
  rejection_reason text,
  cancelled_by uuid references public.profiles (id),
  cancelled_at timestamptz,
  cancellation_reason text,
  notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (end_at > start_at),
  check (status <> 'rejected' or length(trim(coalesce(rejection_reason, ''))) > 0),
  -- A car can't be held twice at once, even under concurrent requests.
  constraint vehicle_bookings_no_overlap exclude using gist
    (vehicle_id with =, tstzrange(start_at, end_at, '[)') with &&)
    where (status in ('pending_approval', 'confirmed'))
);
create index vehicle_bookings_organizer_idx on public.vehicle_bookings (organizer_id);
create index vehicle_bookings_start_idx on public.vehicle_bookings (start_at);

create trigger vehicles_touch before update on public.vehicles
  for each row execute function private.touch_updated_at();
create trigger vehicle_bookings_touch before update on public.vehicle_bookings
  for each row execute function private.touch_updated_at();
create trigger vehicles_audit after insert or update or delete on public.vehicles
  for each row execute function private.audit_row_change();

create function private.expire_pending_vehicle_bookings() returns void
language plpgsql security definer set search_path = '' as $$
declare
  b public.vehicle_bookings;
begin
  for b in update public.vehicle_bookings
           set status = 'cancelled', cancelled_at = now(),
               cancellation_reason = 'Kedaluwarsa: pengajuan tidak diproses sebelum batas waktu.'
           where status = 'pending_approval' and expires_at <= now()
           returning * loop
    perform private.audit('vehicle_booking.expired', 'vehicle_booking', b.id::text);
    perform private.notify(b.organizer_id, 'Pengajuan mobil kedaluwarsa',
      format('Pengajuan mobil %s kedaluwarsa karena belum diproses.', b.booking_code), 'vehicle_expired', null);
  end loop;
end $$;

create function public.create_vehicle_booking(
  p_vehicle_id uuid,
  p_purpose text,
  p_destination text,
  p_start_at timestamptz,
  p_end_at timestamptz,
  p_passenger_count int,
  p_notes text default null)
returns public.vehicle_bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  pol public.booking_policies;
  v public.vehicles;
  b public.vehicle_bookings;
begin
  select * into pol from public.booking_policies;
  select * into v from public.vehicles where id = p_vehicle_id;
  if not found then
    raise exception 'NOT_FOUND: Mobil tidak ditemukan.' using errcode = 'P0002';
  elsif not v.is_active then
    raise exception 'VEHICLE_INACTIVE: Mobil sedang tidak aktif.' using errcode = '22023';
  elsif length(trim(coalesce(p_purpose, ''))) = 0 then
    raise exception 'VALIDATION: Keperluan wajib diisi.' using errcode = '22023';
  elsif length(trim(coalesce(p_destination, ''))) = 0 then
    raise exception 'VALIDATION: Tujuan wajib diisi.' using errcode = '22023';
  elsif p_start_at is null or p_end_at is null or p_end_at <= p_start_at then
    raise exception 'INVALID_TIME: Waktu kembali harus setelah waktu berangkat.' using errcode = '22023';
  elsif p_start_at < now() + make_interval(mins => pol.min_lead_minutes) then
    raise exception 'TOO_SOON: Pemesanan minimal % menit sebelum berangkat.', pol.min_lead_minutes using errcode = '22023';
  elsif p_start_at > now() + make_interval(days => pol.max_advance_days) then
    raise exception 'TOO_FAR: Pemesanan maksimal % hari ke depan.', pol.max_advance_days using errcode = '22023';
  elsif p_passenger_count is null or p_passenger_count < 1 or p_passenger_count > v.seat_capacity then
    raise exception 'CAPACITY: Jumlah penumpang harus antara 1 dan % orang untuk mobil ini.', v.seat_capacity
      using errcode = '22023';
  end if;

  perform private.expire_pending_vehicle_bookings();

  begin
    insert into public.vehicle_bookings (
      booking_code, organizer_id, vehicle_id, purpose, destination, passenger_count,
      start_at, end_at, status, expires_at, notes)
    values (
      'MBL-' || to_char(now() at time zone pol.timezone, 'YYYYMMDD') || '-'
        || lpad(nextval('public.vehicle_booking_code_seq')::text, 5, '0'),
      v_uid, v.id, trim(p_purpose), trim(p_destination), p_passenger_count, p_start_at, p_end_at,
      case when pol.approval_required then 'pending_approval' else 'confirmed' end::public.booking_status,
      case when pol.approval_required
           then least(now() + make_interval(hours => pol.pending_expiry_hours), p_start_at) end,
      nullif(trim(p_notes), ''))
    returning * into b;
  exception when exclusion_violation then
    raise exception 'CONFLICT: Mobil sudah dipesan atau menunggu persetujuan pada waktu tersebut.' using errcode = '23P01';
  end;

  perform private.audit('vehicle_booking.created', 'vehicle_booking', b.id::text,
    jsonb_build_object('status', b.status, 'vehicle_id', b.vehicle_id, 'start_at', b.start_at, 'end_at', b.end_at));
  perform private.notify(v_uid,
    case when b.status = 'confirmed' then 'Pemesanan mobil terkonfirmasi' else 'Pengajuan mobil berhasil dikirim' end,
    format('Pemesanan mobil %s (%s) telah diterima.', b.booking_code, v.name), 'vehicle_submitted', null);
  if b.status = 'pending_approval' then
    insert into public.notifications (user_id, title, body, type)
    select ur.user_id, 'Pengajuan mobil baru', format('Pemesanan mobil %s menunggu persetujuan.', b.booking_code),
           'vehicle_pending'
    from public.user_roles ur join public.profiles p on p.id = ur.user_id
    where ur.role = 'super_admin' and p.is_active and ur.user_id <> v_uid;
  end if;
  return b;
end $$;

create function public.approve_vehicle_booking(p_booking_id uuid) returns public.vehicle_bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  b public.vehicle_bookings;
begin
  if not private.has_role('approver') then
    raise exception 'FORBIDDEN: Anda tidak berwenang menyetujui pengajuan.' using errcode = '42501';
  end if;
  perform private.expire_pending_vehicle_bookings();
  select * into b from public.vehicle_bookings where id = p_booking_id for update;
  if not found then
    raise exception 'NOT_FOUND: Pemesanan mobil tidak ditemukan.' using errcode = 'P0002';
  elsif b.status <> 'pending_approval' then
    raise exception 'INVALID_STATUS: Hanya pengajuan yang menunggu persetujuan yang dapat disetujui.' using errcode = '22023';
  end if;
  update public.vehicle_bookings set status = 'confirmed', approved_by = v_uid, approved_at = now(), expires_at = null
  where id = b.id returning * into b;
  perform private.audit('vehicle_booking.approved', 'vehicle_booking', b.id::text);
  perform private.notify(b.organizer_id, 'Pemesanan mobil disetujui',
    format('Pemesanan mobil %s telah disetujui.', b.booking_code), 'vehicle_approved', null);
  return b;
end $$;

create function public.reject_vehicle_booking(p_booking_id uuid, p_reason text) returns public.vehicle_bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  b public.vehicle_bookings;
begin
  if not private.has_role('approver') then
    raise exception 'FORBIDDEN: Anda tidak berwenang menolak pengajuan.' using errcode = '42501';
  elsif length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'VALIDATION: Alasan penolakan wajib diisi.' using errcode = '22023';
  end if;
  select * into b from public.vehicle_bookings where id = p_booking_id for update;
  if not found then
    raise exception 'NOT_FOUND: Pemesanan mobil tidak ditemukan.' using errcode = 'P0002';
  elsif b.status <> 'pending_approval' then
    raise exception 'INVALID_STATUS: Hanya pengajuan yang menunggu persetujuan yang dapat ditolak.' using errcode = '22023';
  end if;
  update public.vehicle_bookings
  set status = 'rejected', rejection_reason = trim(p_reason), approved_by = v_uid, approved_at = now(), expires_at = null
  where id = b.id returning * into b;
  perform private.audit('vehicle_booking.rejected', 'vehicle_booking', b.id::text,
    jsonb_build_object('reason', trim(p_reason)));
  perform private.notify(b.organizer_id, 'Pemesanan mobil ditolak',
    format('Pemesanan mobil %s ditolak. Alasan: %s', b.booking_code, trim(p_reason)), 'vehicle_rejected', null);
  return b;
end $$;

create function public.cancel_vehicle_booking(p_booking_id uuid, p_reason text default null)
returns public.vehicle_bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_admin boolean := private.has_role('transport_admin');
  pol public.booking_policies;
  b public.vehicle_bookings;
begin
  select * into pol from public.booking_policies;
  select * into b from public.vehicle_bookings where id = p_booking_id for update;
  if not found or (b.organizer_id <> v_uid and not v_admin) then
    raise exception 'NOT_FOUND: Pemesanan mobil tidak ditemukan.' using errcode = 'P0002';
  elsif b.status not in ('pending_approval', 'confirmed') then
    raise exception 'INVALID_STATUS: Pemesanan dengan status ini tidak dapat dibatalkan.' using errcode = '22023';
  elsif b.organizer_id <> v_uid and length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'VALIDATION: Alasan wajib diisi saat membatalkan pemesanan milik orang lain.' using errcode = '22023';
  elsif not v_admin and b.start_at < now() + make_interval(mins => pol.cancel_min_minutes_before) then
    raise exception 'TOO_LATE: Batas waktu pembatalan sudah lewat. Hubungi admin.' using errcode = '22023';
  end if;
  update public.vehicle_bookings
  set status = 'cancelled', cancelled_by = v_uid, cancelled_at = now(),
      cancellation_reason = nullif(trim(p_reason), ''), expires_at = null
  where id = b.id returning * into b;
  perform private.audit('vehicle_booking.cancelled', 'vehicle_booking', b.id::text,
    jsonb_build_object('reason', b.cancellation_reason));
  if b.organizer_id <> v_uid then
    perform private.notify(b.organizer_id, 'Pemesanan mobil dibatalkan',
      format('Pemesanan mobil %s dibatalkan oleh admin. Alasan: %s', b.booking_code, b.cancellation_reason),
      'vehicle_cancelled', null);
  end if;
  return b;
end $$;

-- Which cars are free over a window, without exposing other users' trips.
create function public.vehicle_availability(p_start_at timestamptz, p_end_at timestamptz)
returns table (vehicle_id uuid, name text, plate_number text, seat_capacity int, status text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_user();
  if p_start_at is null or p_end_at is null or p_end_at <= p_start_at then
    raise exception 'INVALID_TIME: Waktu kembali harus setelah waktu berangkat.' using errcode = '22023';
  end if;
  return query
  select v.id, v.name, v.plate_number, v.seat_capacity,
    case when bool_or(b.status = 'confirmed') then 'booked'
         when bool_or(b.status = 'pending_approval') then 'pending'
         else 'available' end
  from public.vehicles v
  left join public.vehicle_bookings b
    on b.vehicle_id = v.id
   and (b.status = 'confirmed' or (b.status = 'pending_approval' and b.expires_at > now()))
   and tstzrange(b.start_at, b.end_at, '[)') && tstzrange(p_start_at, p_end_at, '[)')
  where v.is_active
  group by v.id
  order by v.name;
end $$;

alter table public.vehicles enable row level security;
alter table public.vehicle_bookings enable row level security;
create policy vehicles_read on public.vehicles for select to authenticated using (true);
create policy vehicles_write on public.vehicles for all to authenticated
  using (private.has_role('transport_admin')) with check (private.has_role('transport_admin'));
-- Read-only for clients; every write goes through the RPCs above.
create policy vehicle_bookings_read on public.vehicle_bookings for select to authenticated using (
  organizer_id = (select auth.uid()) or private.has_role('approver') or private.has_role('transport_admin'));
revoke insert, update, delete on public.vehicle_bookings from authenticated, anon;

revoke execute on function private.expire_pending_vehicle_bookings() from public;
revoke execute on function
  public.create_vehicle_booking(uuid, text, text, timestamptz, timestamptz, int, text),
  public.approve_vehicle_booking(uuid),
  public.reject_vehicle_booking(uuid, text),
  public.cancel_vehicle_booking(uuid, text),
  public.vehicle_availability(timestamptz, timestamptz)
  from public, anon;
grant execute on function
  public.create_vehicle_booking(uuid, text, text, timestamptz, timestamptz, int, text),
  public.approve_vehicle_booking(uuid),
  public.reject_vehicle_booking(uuid, text),
  public.cancel_vehicle_booking(uuid, text),
  public.vehicle_availability(timestamptz, timestamptz)
  to authenticated;
