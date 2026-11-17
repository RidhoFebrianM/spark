-- Business trips (dinas, client request 2026-11-17): one employee files a single request for the whole group,
-- e.g. UBP Kepri <-> PLTU Tanjung Balai Karimun. Members are SPARK accounts (they see the trip and get notified)
-- or typed names for people without an account. super_admin approves like room/car bookings; lead time,
-- max advance, approval_required and pending expiry come from booking_policies.

create sequence public.official_trip_code_seq;

create table public.official_trips (
  id uuid primary key default gen_random_uuid(),
  booking_code text not null unique,
  organizer_id uuid not null references public.profiles (id),
  purpose text not null check (length(trim(purpose)) > 0),
  destination text not null check (length(trim(destination)) > 0),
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
  check (status <> 'rejected' or length(trim(coalesce(rejection_reason, ''))) > 0)
);
create index official_trips_organizer_idx on public.official_trips (organizer_id);
create index official_trips_start_idx on public.official_trips (start_at);

create table public.official_trip_members (
  id uuid primary key default gen_random_uuid(),
  trip_id uuid not null references public.official_trips (id) on delete cascade,
  profile_id uuid references public.profiles (id),
  full_name text not null check (length(trim(full_name)) > 0),
  position text,
  sort_order int not null,
  unique (trip_id, profile_id)
);
create index official_trip_members_profile_idx on public.official_trip_members (profile_id);

create trigger official_trips_touch before update on public.official_trips
  for each row execute function private.touch_updated_at();

-- security definer: lets the trips policy look at members without RLS recursion.
create function private.is_trip_member(p_trip_id uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.official_trip_members
                 where trip_id = p_trip_id and profile_id = (select auth.uid()));
$$;

create function private.notify_trip_members(t public.official_trips, p_title text, p_body text, p_type text)
returns void language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, title, body, type)
  select m.profile_id, p_title, p_body, p_type
  from public.official_trip_members m join public.profiles p on p.id = m.profile_id
  where m.trip_id = t.id and m.profile_id <> t.organizer_id and p.is_active;
$$;

create function private.expire_pending_official_trips() returns void
language plpgsql security definer set search_path = '' as $$
declare
  t public.official_trips;
begin
  for t in update public.official_trips
           set status = 'cancelled', cancelled_at = now(),
               cancellation_reason = 'Kedaluwarsa: pengajuan tidak diproses sebelum batas waktu.'
           where status = 'pending_approval' and expires_at <= now()
           returning * loop
    perform private.audit('official_trip.expired', 'official_trip', t.id::text);
    perform private.notify(t.organizer_id, 'Pengajuan dinas kedaluwarsa',
      format('Pengajuan dinas %s kedaluwarsa karena belum diproses.', t.booking_code), 'trip_expired', null);
  end loop;
end $$;

-- p_members: [{"profile_id": uuid|null, "full_name": text, "position": text|null}, ...] in display order.
-- For accounts the name is taken from the profile, so a client can't mislabel a member.
create function public.create_official_trip(
  p_purpose text,
  p_destination text,
  p_start_at timestamptz,
  p_end_at timestamptz,
  p_members jsonb,
  p_notes text default null)
returns public.official_trips
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  pol public.booking_policies;
  t public.official_trips;
  m jsonb;
  v_pid uuid;
  v_name text;
  i int := 0;
begin
  select * into pol from public.booking_policies;
  if length(trim(coalesce(p_purpose, ''))) = 0 then
    raise exception 'VALIDATION: Keperluan dinas wajib diisi.' using errcode = '22023';
  elsif length(trim(coalesce(p_destination, ''))) = 0 then
    raise exception 'VALIDATION: Tujuan dinas wajib diisi.' using errcode = '22023';
  elsif p_start_at is null or p_end_at is null or p_end_at <= p_start_at then
    raise exception 'INVALID_TIME: Waktu kembali harus setelah waktu berangkat.' using errcode = '22023';
  elsif p_start_at < now() + make_interval(mins => pol.min_lead_minutes) then
    raise exception 'TOO_SOON: Pengajuan minimal % menit sebelum berangkat.', pol.min_lead_minutes using errcode = '22023';
  elsif p_start_at > now() + make_interval(days => pol.max_advance_days) then
    raise exception 'TOO_FAR: Pengajuan maksimal % hari ke depan.', pol.max_advance_days using errcode = '22023';
  elsif jsonb_typeof(p_members) is distinct from 'array' or jsonb_array_length(p_members) = 0 then
    raise exception 'VALIDATION: Tambahkan minimal satu anggota dinas.' using errcode = '22023';
  elsif jsonb_array_length(p_members) > 50 then
    raise exception 'VALIDATION: Maksimal 50 anggota per pengajuan.' using errcode = '22023';
  end if;

  perform private.expire_pending_official_trips();

  insert into public.official_trips (
    booking_code, organizer_id, purpose, destination, start_at, end_at, status, expires_at, notes)
  values (
    'DNS-' || to_char(now() at time zone pol.timezone, 'YYYYMMDD') || '-'
      || lpad(nextval('public.official_trip_code_seq')::text, 5, '0'),
    v_uid, trim(p_purpose), trim(p_destination), p_start_at, p_end_at,
    case when pol.approval_required then 'pending_approval' else 'confirmed' end::public.booking_status,
    case when pol.approval_required
         then least(now() + make_interval(hours => pol.pending_expiry_hours), p_start_at) end,
    nullif(trim(p_notes), ''))
  returning * into t;

  for m in select * from jsonb_array_elements(p_members) loop
    i := i + 1;
    v_pid := nullif(m ->> 'profile_id', '')::uuid;
    if v_pid is not null then
      select full_name into v_name from public.profiles where id = v_pid and is_active;
      if not found then
        raise exception 'VALIDATION: Anggota ke-% tidak ditemukan atau akunnya nonaktif.', i using errcode = '22023';
      end if;
    else
      v_name := trim(coalesce(m ->> 'full_name', ''));
      if v_name = '' then
        raise exception 'VALIDATION: Nama anggota ke-% wajib diisi.', i using errcode = '22023';
      end if;
    end if;
    begin
      insert into public.official_trip_members (trip_id, profile_id, full_name, position, sort_order)
      values (t.id, v_pid, v_name, nullif(trim(m ->> 'position'), ''), i);
    exception when unique_violation then
      raise exception 'VALIDATION: % tercantum lebih dari sekali.', v_name using errcode = '22023';
    end;
  end loop;

  perform private.audit('official_trip.created', 'official_trip', t.id::text,
    jsonb_build_object('status', t.status, 'members', i, 'start_at', t.start_at, 'end_at', t.end_at));
  perform private.notify(v_uid,
    case when t.status = 'confirmed' then 'Pengajuan dinas terkonfirmasi' else 'Pengajuan dinas berhasil dikirim' end,
    format('Pengajuan dinas %s ke %s telah diterima.', t.booking_code, t.destination), 'trip_submitted', null);
  perform private.notify_trip_members(t, 'Anda didaftarkan dinas',
    format('Anda tercantum dalam pengajuan dinas %s ke %s.', t.booking_code, t.destination), 'trip_member');
  if t.status = 'pending_approval' then
    insert into public.notifications (user_id, title, body, type)
    select ur.user_id, 'Pengajuan dinas baru', format('Pengajuan dinas %s menunggu persetujuan.', t.booking_code),
           'trip_pending'
    from public.user_roles ur join public.profiles p on p.id = ur.user_id
    where ur.role = 'super_admin' and p.is_active and ur.user_id <> v_uid;
  end if;
  return t;
end $$;

create function public.approve_official_trip(p_trip_id uuid) returns public.official_trips
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  t public.official_trips;
begin
  if not private.has_role('approver') then
    raise exception 'FORBIDDEN: Anda tidak berwenang menyetujui pengajuan.' using errcode = '42501';
  end if;
  perform private.expire_pending_official_trips();
  select * into t from public.official_trips where id = p_trip_id for update;
  if not found then
    raise exception 'NOT_FOUND: Pengajuan dinas tidak ditemukan.' using errcode = 'P0002';
  elsif t.status <> 'pending_approval' then
    raise exception 'INVALID_STATUS: Hanya pengajuan yang menunggu persetujuan yang dapat disetujui.' using errcode = '22023';
  end if;
  update public.official_trips set status = 'confirmed', approved_by = v_uid, approved_at = now(), expires_at = null
  where id = t.id returning * into t;
  perform private.audit('official_trip.approved', 'official_trip', t.id::text);
  perform private.notify(t.organizer_id, 'Pengajuan dinas disetujui',
    format('Pengajuan dinas %s telah disetujui.', t.booking_code), 'trip_approved', null);
  perform private.notify_trip_members(t, 'Dinas disetujui',
    format('Dinas %s ke %s telah disetujui.', t.booking_code, t.destination), 'trip_approved');
  return t;
end $$;

create function public.reject_official_trip(p_trip_id uuid, p_reason text) returns public.official_trips
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  t public.official_trips;
begin
  if not private.has_role('approver') then
    raise exception 'FORBIDDEN: Anda tidak berwenang menolak pengajuan.' using errcode = '42501';
  elsif length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'VALIDATION: Alasan penolakan wajib diisi.' using errcode = '22023';
  end if;
  select * into t from public.official_trips where id = p_trip_id for update;
  if not found then
    raise exception 'NOT_FOUND: Pengajuan dinas tidak ditemukan.' using errcode = 'P0002';
  elsif t.status <> 'pending_approval' then
    raise exception 'INVALID_STATUS: Hanya pengajuan yang menunggu persetujuan yang dapat ditolak.' using errcode = '22023';
  end if;
  update public.official_trips
  set status = 'rejected', rejection_reason = trim(p_reason), approved_by = v_uid, approved_at = now(), expires_at = null
  where id = t.id returning * into t;
  perform private.audit('official_trip.rejected', 'official_trip', t.id::text, jsonb_build_object('reason', trim(p_reason)));
  perform private.notify(t.organizer_id, 'Pengajuan dinas ditolak',
    format('Pengajuan dinas %s ditolak. Alasan: %s', t.booking_code, trim(p_reason)), 'trip_rejected', null);
  return t;
end $$;

create function public.cancel_official_trip(p_trip_id uuid, p_reason text default null)
returns public.official_trips
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_admin boolean := private.has_role('approver');
  t public.official_trips;
begin
  select * into t from public.official_trips where id = p_trip_id for update;
  if not found or (t.organizer_id <> v_uid and not v_admin) then
    raise exception 'NOT_FOUND: Pengajuan dinas tidak ditemukan.' using errcode = 'P0002';
  elsif t.status not in ('pending_approval', 'confirmed') then
    raise exception 'INVALID_STATUS: Pengajuan dengan status ini tidak dapat dibatalkan.' using errcode = '22023';
  elsif t.organizer_id <> v_uid and length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'VALIDATION: Alasan wajib diisi saat membatalkan pengajuan milik orang lain.' using errcode = '22023';
  elsif not v_admin and t.start_at <= now() then
    raise exception 'TOO_LATE: Dinas sudah berjalan. Hubungi admin.' using errcode = '22023';
  end if;
  update public.official_trips
  set status = 'cancelled', cancelled_by = v_uid, cancelled_at = now(),
      cancellation_reason = nullif(trim(p_reason), ''), expires_at = null
  where id = t.id returning * into t;
  perform private.audit('official_trip.cancelled', 'official_trip', t.id::text,
    jsonb_build_object('reason', t.cancellation_reason));
  if t.organizer_id <> v_uid then
    perform private.notify(t.organizer_id, 'Pengajuan dinas dibatalkan',
      format('Pengajuan dinas %s dibatalkan oleh admin. Alasan: %s', t.booking_code, t.cancellation_reason),
      'trip_cancelled', null);
  end if;
  perform private.notify_trip_members(t, 'Dinas dibatalkan',
    format('Dinas %s ke %s dibatalkan.', t.booking_code, t.destination), 'trip_cancelled');
  return t;
end $$;

alter table public.official_trips enable row level security;
alter table public.official_trip_members enable row level security;
-- Read-only for clients; every write goes through the RPCs above.
create policy official_trips_read on public.official_trips for select to authenticated using (
  organizer_id = (select auth.uid()) or private.is_trip_member(id) or private.has_role('approver'));
create policy official_trip_members_read on public.official_trip_members for select to authenticated using (
  exists (select 1 from public.official_trips t where t.id = trip_id));
revoke insert, update, delete on public.official_trips, public.official_trip_members from authenticated, anon;

revoke execute on function
  private.expire_pending_official_trips(),
  private.notify_trip_members(public.official_trips, text, text, text)
  from public;
grant execute on function private.is_trip_member(uuid) to authenticated;
revoke execute on function
  public.create_official_trip(text, text, timestamptz, timestamptz, jsonb, text),
  public.approve_official_trip(uuid),
  public.reject_official_trip(uuid, text),
  public.cancel_official_trip(uuid, text)
  from public, anon;
grant execute on function
  public.create_official_trip(text, text, timestamptz, timestamptz, jsonb, text),
  public.approve_official_trip(uuid),
  public.reject_official_trip(uuid, text),
  public.cancel_official_trip(uuid, text)
  to authenticated;
