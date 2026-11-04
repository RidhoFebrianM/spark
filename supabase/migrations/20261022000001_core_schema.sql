-- SPARK core schema: master data, bookings, DB-enforced conflict prevention, RLS, booking RPCs.
-- Conflict rule (PRD 4.6): every holding booking / closure writes rows into booking_slots;
-- an exclusion constraint makes overlapping rows on the same resource impossible, even under concurrency.

create extension if not exists btree_gist;
create schema if not exists private;

-- ---------------------------------------------------------------- types
create type public.app_role as enum
  ('employee', 'approver', 'facility_admin', 'catering_admin', 'transport_admin', 'super_admin');
create type public.booking_status as enum
  ('draft', 'pending_approval', 'confirmed', 'rejected', 'cancelled', 'completed', 'no_show');
create type public.meeting_mode as enum ('offline', 'hybrid');
create type public.participant_type as enum ('internal', 'external', 'mixed');
create type public.layout_type as enum ('round_table', 'u_shape', 'workshop', 'seminar');
create type public.prep_status as enum
  ('not_requested', 'pending', 'in_progress', 'ready', 'completed', 'cancelled');
create type public.facility_type as enum
  ('pointer', 'microphone', 'speaker', 'conference_camera', 'projector', 'tv');
create type public.catering_type as enum ('snack', 'lunch', 'snack_lunch');
create type public.attendance_status as enum ('planned', 'present', 'absent');

-- ---------------------------------------------------------------- tables
create table public.departments (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  is_active boolean not null default true
);

create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  employee_code text unique,
  full_name text not null,
  department_id uuid references public.departments (id),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table public.user_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  role public.app_role not null,
  created_at timestamptz not null default now(),
  unique (user_id, role)
);

-- Single-row, admin-editable booking policy (PRD 4.5: never hard-code policy in the app).
create table public.booking_policies (
  id boolean primary key default true check (id),
  timezone text not null default 'Asia/Jakarta',
  approval_required boolean not null default true,
  min_lead_minutes int not null default 30 check (min_lead_minutes >= 0),
  max_advance_days int not null default 60 check (max_advance_days > 0),
  min_duration_minutes int not null default 30 check (min_duration_minutes > 0),
  max_duration_minutes int not null default 480 check (max_duration_minutes >= min_duration_minutes),
  pending_expiry_hours int not null default 24 check (pending_expiry_hours > 0),
  cancel_min_minutes_before int not null default 0 check (cancel_min_minutes_before >= 0),
  reschedule_min_minutes_before int not null default 60 check (reschedule_min_minutes_before >= 0),
  updated_at timestamptz not null default now()
);
insert into public.booking_policies default values;

create table public.rooms (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  code text not null unique,
  description text,
  -- One level only: a "full" room may have "partition" children (UBP Full -> UBP A / UBP B).
  parent_resource_id uuid references public.rooms (id),
  configuration_type text not null default 'standalone'
    check (configuration_type in ('standalone', 'full', 'partition')),
  -- On a parent: may its children be booked at the same time? (PRD open question 2, default no)
  allow_concurrent_children boolean not null default false,
  min_capacity int not null default 1 check (min_capacity >= 1),
  max_capacity int not null check (max_capacity >= min_capacity),
  location text,
  is_active boolean not null default true,
  open_time time not null default '07:00',
  close_time time not null default '17:00',
  setup_buffer_minutes int not null default 0 check (setup_buffer_minutes >= 0),
  cleanup_buffer_minutes int not null default 0 check (cleanup_buffer_minutes >= 0),
  allowed_layouts public.layout_type[] not null default '{}',
  admin_notes text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (close_time > open_time),
  check (parent_resource_id <> id)
);

create table public.room_features (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id) on delete cascade,
  feature_type public.facility_type not null,
  quantity int not null default 1 check (quantity > 0),
  is_fixed boolean not null default true,
  notes text,
  unique (room_id, feature_type)
);

create table public.room_closures (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.rooms (id),
  start_at timestamptz not null,
  end_at timestamptz not null,
  reason text not null check (length(trim(reason)) > 0),
  created_by uuid references public.profiles (id) default auth.uid(),
  created_at timestamptz not null default now(),
  check (end_at > start_at)
);

create sequence public.booking_code_seq;

create table public.bookings (
  id uuid primary key default gen_random_uuid(),
  booking_code text not null unique,
  organizer_id uuid not null references public.profiles (id),
  department_id uuid references public.departments (id),
  room_id uuid not null references public.rooms (id),
  title text not null check (length(trim(title)) > 0),
  agenda text,
  responsible_person text,
  reference text,
  meeting_mode public.meeting_mode not null default 'offline',
  participant_type public.participant_type not null default 'internal',
  participant_count int not null check (participant_count > 0),
  start_at timestamptz not null,
  end_at timestamptz not null,
  -- Blocked window incl. room buffers: setup_start_at = start - setup, setup_end_at = end + cleanup.
  setup_start_at timestamptz not null,
  setup_end_at timestamptz not null,
  layout_type public.layout_type,
  layout_notes text,
  layout_status public.prep_status not null default 'not_requested',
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
  check (setup_start_at <= start_at and setup_end_at >= end_at),
  check (status <> 'rejected' or length(trim(coalesce(rejection_reason, ''))) > 0)
);
create index bookings_room_start_idx on public.bookings (room_id, start_at);
create index bookings_start_idx on public.bookings (start_at);
create index bookings_end_idx on public.bookings (end_at);
create index bookings_status_idx on public.bookings (status);
create index bookings_organizer_idx on public.bookings (organizer_id);
create index bookings_pending_expiry_idx on public.bookings (expires_at) where status = 'pending_approval';

-- Resource occupancy. Never written by clients; maintained by triggers below.
create table public.booking_slots (
  id bigint generated always as identity primary key,
  resource_id uuid not null references public.rooms (id),
  period tstzrange not null,
  booking_id uuid references public.bookings (id) on delete cascade,
  closure_id uuid references public.room_closures (id) on delete cascade,
  check (num_nonnulls(booking_id, closure_id) = 1),
  constraint booking_slots_no_overlap exclude using gist (resource_id with =, period with &&)
);
create index booking_slots_booking_idx on public.booking_slots (booking_id);
create index booking_slots_closure_idx on public.booking_slots (closure_id);

create table public.booking_facilities (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings (id) on delete cascade,
  facility_type public.facility_type not null,
  quantity int not null check (quantity > 0),
  notes text,
  fulfillment_status public.prep_status not null default 'pending',
  unique (booking_id, facility_type)
);

create table public.booking_catering (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null unique references public.bookings (id) on delete cascade,
  catering_type public.catering_type not null,
  quantity int not null check (quantity > 0),
  serving_at timestamptz not null,
  notes text,
  status public.prep_status not null default 'pending'
);

create table public.booking_transport (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings (id) on delete cascade,
  guest_name text not null check (length(trim(guest_name)) > 0),
  guest_count int not null default 1 check (guest_count > 0),
  pickup_at timestamptz not null,
  pickup_location text not null check (length(trim(pickup_location)) > 0),
  destination text,
  contact_details text,
  notes text,
  status public.prep_status not null default 'pending'
);
create index booking_transport_booking_idx on public.booking_transport (booking_id);

create table public.booking_attendees (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings (id) on delete cascade,
  participant_name text,
  participant_identifier text,
  attendance_status public.attendance_status not null default 'planned',
  checked_in_at timestamptz,
  checked_in_by uuid references public.profiles (id)
);
create index booking_attendees_booking_idx on public.booking_attendees (booking_id);

create table public.booking_approvals (
  id uuid primary key default gen_random_uuid(),
  booking_id uuid not null references public.bookings (id) on delete cascade,
  approver_id uuid not null references public.profiles (id),
  decision text not null check (decision in ('approved', 'rejected')),
  reason text,
  created_at timestamptz not null default now()
);
create index booking_approvals_booking_idx on public.booking_approvals (booking_id);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  title text not null,
  body text not null,
  type text not null,
  related_booking_id uuid references public.bookings (id) on delete set null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);

create table public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid,
  action text not null,
  entity_type text not null,
  entity_id text,
  metadata jsonb not null default '{}',
  created_at timestamptz not null default now()
);
create index audit_logs_entity_idx on public.audit_logs (entity_type, entity_id);

-- ---------------------------------------------------------------- helpers
create function private.has_role(p_role public.app_role) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.user_roles ur join public.profiles p on p.id = ur.user_id
    where ur.user_id = (select auth.uid()) and p.is_active and ur.role in (p_role, 'super_admin'));
$$;

create function private.require_user() returns uuid
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null or not exists (select 1 from public.profiles where id = v_uid and is_active) then
    raise exception 'FORBIDDEN: Sesi tidak valid atau akun tidak aktif.' using errcode = '42501';
  end if;
  return v_uid;
end $$;

create function private.audit(p_action text, p_entity_type text, p_entity_id text, p_metadata jsonb default '{}')
returns void language sql security definer set search_path = '' as $$
  insert into public.audit_logs (actor_id, action, entity_type, entity_id, metadata)
  values (auth.uid(), p_action, p_entity_type, p_entity_id, coalesce(p_metadata, '{}'));
$$;

create function private.notify(p_user uuid, p_title text, p_body text, p_type text, p_booking uuid)
returns void language sql security definer set search_path = '' as $$
  insert into public.notifications (user_id, title, body, type, related_booking_id)
  values (p_user, p_title, p_body, p_type, p_booking);
$$;

create function private.touch_updated_at() returns trigger language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;
create trigger profiles_touch before update on public.profiles for each row execute function private.touch_updated_at();
create trigger rooms_touch before update on public.rooms for each row execute function private.touch_updated_at();
create trigger bookings_touch before update on public.bookings for each row execute function private.touch_updated_at();
create trigger policies_touch before update on public.booking_policies for each row execute function private.touch_updated_at();

-- New auth user -> profile + employee role. Public sign-up must stay disabled (PRD 4.1).
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, full_name)
  values (new.id, coalesce(nullif(trim(new.raw_user_meta_data ->> 'full_name'), ''), new.email, 'Pengguna'));
  insert into public.user_roles (user_id, role) values (new.id, 'employee');
  return new;
end $$;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- Generic audit of master-data / configuration changes (PRD 10.14).
create function private.audit_row_change() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.audit(
    tg_table_name || '.' || lower(tg_op), tg_table_name,
    coalesce(to_jsonb(new) ->> 'id', to_jsonb(old) ->> 'id'),
    jsonb_build_object('old', to_jsonb(old), 'new', to_jsonb(new)));
  return coalesce(new, old);
end $$;
create trigger rooms_audit after insert or update or delete on public.rooms
  for each row execute function private.audit_row_change();
create trigger room_features_audit after insert or update or delete on public.room_features
  for each row execute function private.audit_row_change();
create trigger room_closures_audit after insert or update or delete on public.room_closures
  for each row execute function private.audit_row_change();
create trigger booking_policies_audit after update on public.booking_policies
  for each row execute function private.audit_row_change();
create trigger user_roles_audit after insert or update or delete on public.user_roles
  for each row execute function private.audit_row_change();

-- ---------------------------------------------------------------- resource hierarchy & slots
-- Resources a booking/closure on p_room_id occupies:
--   itself + its children (a Full booking blocks A and B)
--   + its parent, for bookings only, when the parent forbids concurrent children
--     (then A and B both occupy the parent row and therefore exclude each other).
-- A child booking never needs a parent row to block Full: Full occupies the child rows itself.
create function private.conflict_resources(p_room_id uuid, p_for_booking boolean)
returns setof uuid language sql stable set search_path = '' as $$
  select p_room_id
  union
  select c.id from public.rooms c where c.parent_resource_id = p_room_id
  union
  select p.id from public.rooms r join public.rooms p on p.id = r.parent_resource_id
  where r.id = p_room_id and p_for_booking and not p.allow_concurrent_children;
$$;

create function private.sync_booking_slots(p_booking_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  b public.bookings;
begin
  delete from public.booking_slots where booking_id = p_booking_id;
  select * into b from public.bookings where id = p_booking_id;
  if b.status in ('pending_approval', 'confirmed', 'completed', 'no_show') then
    insert into public.booking_slots (resource_id, period, booking_id)
    select r, tstzrange(b.setup_start_at, b.setup_end_at, '[)'), b.id
    from private.conflict_resources(b.room_id, true) r;
  end if;
end $$;

create function private.sync_closure_slots(p_closure_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.room_closures;
begin
  delete from public.booking_slots where closure_id = p_closure_id;
  select * into c from public.room_closures where id = p_closure_id;
  if found then
    insert into public.booking_slots (resource_id, period, closure_id)
    select r, tstzrange(c.start_at, c.end_at, '[)'), c.id
    from private.conflict_resources(c.room_id, false) r;
  end if;
end $$;

create function private.bookings_slots_trg() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.sync_booking_slots(new.id);
  return null;
end $$;
create trigger bookings_sync_slots
  after insert or update of status, room_id, setup_start_at, setup_end_at on public.bookings
  for each row execute function private.bookings_slots_trg();

create function private.closures_slots_trg() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform private.sync_closure_slots(new.id);
  return null;
exception when exclusion_violation then
  raise exception 'CONFLICT: Penutupan ruangan bertabrakan dengan pemesanan atau penutupan lain. Batalkan atau pindahkan pemesanan terlebih dahulu.'
    using errcode = '23P01';
end $$;
create trigger room_closures_sync_slots after insert or update on public.room_closures
  for each row execute function private.closures_slots_trg();

-- Hierarchy must stay one level deep (UBP Full -> A/B).
create function private.rooms_check_hierarchy() returns trigger language plpgsql as $$
begin
  if new.parent_resource_id is not null and (
       exists (select 1 from public.rooms where id = new.parent_resource_id and parent_resource_id is not null)
       or exists (select 1 from public.rooms where parent_resource_id = new.id)) then
    raise exception 'VALIDATION: Hierarki ruangan hanya boleh satu tingkat.' using errcode = '22023';
  end if;
  return new;
end $$;
create trigger rooms_check_hierarchy before insert or update of parent_resource_id on public.rooms
  for each row execute function private.rooms_check_hierarchy();

-- Changing the hierarchy re-derives occupancy for everything still upcoming; a resulting
-- overlap aborts the change instead of silently leaving inconsistent slots (PRD 8.2).
create function private.rooms_resync_slots() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_id uuid;
begin
  -- shortcut: resyncs every upcoming booking/closure, fine for a handful of rooms; scope to affected rooms if data grows.
  for v_id in select id from public.room_closures where end_at > now() loop
    perform private.sync_closure_slots(v_id);
  end loop;
  for v_id in select id from public.bookings
              where setup_end_at > now() and status in ('pending_approval', 'confirmed') loop
    perform private.sync_booking_slots(v_id);
  end loop;
  return null;
exception when exclusion_violation then
  raise exception 'CONFLICT: Perubahan konfigurasi ruangan ditolak karena menimbulkan jadwal bentrok pada pemesanan yang ada.'
    using errcode = '23P01';
end $$;
create trigger rooms_resync_slots
  after update of parent_resource_id, allow_concurrent_children on public.rooms
  for each row
  when (old.parent_resource_id is distinct from new.parent_resource_id
        or old.allow_concurrent_children is distinct from new.allow_concurrent_children)
  execute function private.rooms_resync_slots();

-- ---------------------------------------------------------------- booking validation
-- Returns 'CODE: message' describing why the window is not bookable, or null.
create function private.booking_window_issue(
  p_room public.rooms, p_start timestamptz, p_end timestamptz, p_participants int)
returns text language plpgsql stable set search_path = '' as $$
declare
  pol public.booking_policies;
begin
  select * into pol from public.booking_policies;
  if not p_room.is_active then
    return 'ROOM_INACTIVE: Ruangan sedang tidak aktif.';
  elsif p_start is null or p_end is null or p_end <= p_start then
    return 'INVALID_TIME: Jam selesai harus setelah jam mulai.';
  elsif p_end - p_start < make_interval(mins => pol.min_duration_minutes)
     or p_end - p_start > make_interval(mins => pol.max_duration_minutes) then
    return format('INVALID_DURATION: Durasi rapat harus antara %s dan %s menit.',
                  pol.min_duration_minutes, pol.max_duration_minutes);
  elsif p_start < now() + make_interval(mins => pol.min_lead_minutes) then
    return format('TOO_SOON: Pemesanan minimal %s menit sebelum rapat dimulai.', pol.min_lead_minutes);
  elsif p_start > now() + make_interval(days => pol.max_advance_days) then
    return format('TOO_FAR: Pemesanan maksimal %s hari ke depan.', pol.max_advance_days);
  elsif (p_start at time zone pol.timezone)::date <> (p_end at time zone pol.timezone)::date
     or (p_start at time zone pol.timezone)::time < p_room.open_time
     or (p_end at time zone pol.timezone)::time > p_room.close_time then
    return format('OUTSIDE_HOURS: Ruangan hanya dapat dipesan pukul %s–%s pada hari yang sama.',
                  to_char(p_room.open_time, 'HH24:MI'), to_char(p_room.close_time, 'HH24:MI'));
  elsif p_participants is null or p_participants < p_room.min_capacity or p_participants > p_room.max_capacity then
    return format('CAPACITY: Jumlah peserta harus antara %s dan %s orang untuk ruangan ini.',
                  p_room.min_capacity, p_room.max_capacity);
  end if;
  return null;
end $$;

create function private.validate_booking(
  p_room public.rooms, p_start timestamptz, p_end timestamptz, p_participants int, p_layout public.layout_type)
returns void language plpgsql stable set search_path = '' as $$
declare
  v_issue text := private.booking_window_issue(p_room, p_start, p_end, p_participants);
begin
  if v_issue is not null then
    raise exception '%', v_issue using errcode = '22023';
  end if;
  if p_layout is not null and not (p_layout = any (p_room.allowed_layouts)) then
    raise exception 'LAYOUT_NOT_ALLOWED: Pengaturan tempat yang dipilih tidak tersedia di ruangan ini.'
      using errcode = '22023';
  end if;
end $$;

-- Requested multimedia must exist in the room's (fixed) facility list in sufficient quantity.
-- shortcut: no movable-inventory pool yet (PRD open question 7); add an inventory table once confirmed.
create function private.validate_booking_facilities(p_booking_id uuid) returns void
language plpgsql stable set search_path = '' as $$
declare
  v_missing text;
begin
  select string_agg(bf.facility_type::text, ', ') into v_missing
  from public.booking_facilities bf
  join public.bookings b on b.id = bf.booking_id
  left join public.room_features rf on rf.room_id = b.room_id and rf.feature_type = bf.facility_type
  where bf.booking_id = p_booking_id and bf.fulfillment_status <> 'cancelled'
    and (rf.id is null or rf.quantity < bf.quantity);
  if v_missing is not null then
    raise exception 'FACILITY_UNAVAILABLE: Fasilitas tidak tersedia atau jumlahnya tidak mencukupi di ruangan ini: %', v_missing
      using errcode = '22023';
  end if;
end $$;

-- Pending requests hold their slot until expires_at, then are released (PRD 4.6 recommendation).
create function private.expire_pending_bookings() returns void
language plpgsql security definer set search_path = '' as $$
declare
  b public.bookings;
begin
  for b in update public.bookings
           set status = 'cancelled', cancelled_at = now(),
               cancellation_reason = 'Kedaluwarsa: pengajuan tidak diproses sebelum batas waktu.'
           where status = 'pending_approval' and expires_at <= now()
           returning * loop
    perform private.audit('booking.expired', 'booking', b.id::text);
    perform private.notify(b.organizer_id, 'Pengajuan kedaluwarsa',
      format('Pengajuan %s kedaluwarsa karena belum diproses.', b.booking_code), 'booking_expired', b.id);
  end loop;
end $$;

-- ---------------------------------------------------------------- RPCs (the only write path for bookings)
create function public.create_booking(
  p_room_id uuid,
  p_title text,
  p_start_at timestamptz,
  p_end_at timestamptz,
  p_participant_count int,
  p_agenda text default null,
  p_meeting_mode public.meeting_mode default 'offline',
  p_participant_type public.participant_type default 'internal',
  p_department_id uuid default null,
  p_responsible_person text default null,
  p_reference text default null,
  p_notes text default null,
  p_layout_type public.layout_type default null,
  p_layout_notes text default null,
  p_facilities jsonb default '[]',
  p_catering jsonb default null,
  p_transport jsonb default '[]')
returns public.bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  pol public.booking_policies;
  r public.rooms;
  b public.bookings;
  v_dept uuid;
begin
  select * into pol from public.booking_policies;
  select * into r from public.rooms where id = p_room_id;
  if not found then
    raise exception 'NOT_FOUND: Ruangan tidak ditemukan.' using errcode = 'P0002';
  end if;
  if length(trim(coalesce(p_title, ''))) = 0 then
    raise exception 'VALIDATION: Judul rapat wajib diisi.' using errcode = '22023';
  end if;
  perform private.validate_booking(r, p_start_at, p_end_at, p_participant_count, p_layout_type);

  v_dept := coalesce(p_department_id, (select department_id from public.profiles where id = v_uid));
  if v_dept is not null and not exists (select 1 from public.departments where id = v_dept and is_active) then
    raise exception 'VALIDATION: Unit kerja tidak valid.' using errcode = '22023';
  end if;

  perform private.expire_pending_bookings();

  begin
    insert into public.bookings (
      booking_code, organizer_id, department_id, room_id, title, agenda, responsible_person, reference,
      meeting_mode, participant_type, participant_count, start_at, end_at, setup_start_at, setup_end_at,
      layout_type, layout_notes, layout_status, status, expires_at, notes)
    values (
      'SPK-' || to_char(now() at time zone pol.timezone, 'YYYYMMDD') || '-'
        || lpad(nextval('public.booking_code_seq')::text, 5, '0'),
      v_uid, v_dept, r.id, trim(p_title), p_agenda, p_responsible_person, p_reference,
      p_meeting_mode, p_participant_type, p_participant_count, p_start_at, p_end_at,
      p_start_at - make_interval(mins => r.setup_buffer_minutes),
      p_end_at + make_interval(mins => r.cleanup_buffer_minutes),
      p_layout_type, p_layout_notes,
      case when p_layout_type is null then 'not_requested' else 'pending' end::public.prep_status,
      case when pol.approval_required then 'pending_approval' else 'confirmed' end::public.booking_status,
      case when pol.approval_required
           then least(now() + make_interval(hours => pol.pending_expiry_hours), p_start_at) end,
      p_notes)
    returning * into b;
  exception when exclusion_violation then
    raise exception 'CONFLICT: Ruangan sudah dipesan, menunggu persetujuan, atau sedang maintenance pada waktu tersebut.'
      using errcode = '23P01';
  end;

  insert into public.booking_facilities (booking_id, facility_type, quantity, notes)
  select b.id, x.facility_type, x.quantity, x.notes
  from jsonb_to_recordset(coalesce(p_facilities, '[]')) as x(facility_type public.facility_type, quantity int, notes text);
  perform private.validate_booking_facilities(b.id);

  if p_catering is not null then
    insert into public.booking_catering (booking_id, catering_type, quantity, serving_at, notes)
    select b.id, x.catering_type, coalesce(x.quantity, p_participant_count), coalesce(x.serving_at, p_start_at), x.notes
    from jsonb_to_record(p_catering) as x(catering_type public.catering_type, quantity int, serving_at timestamptz, notes text);
    if exists (select 1 from public.booking_catering where booking_id = b.id
               and (serving_at < p_start_at - interval '1 hour' or serving_at > p_end_at)) then
      raise exception 'VALIDATION: Waktu penyajian konsumsi harus berada di sekitar waktu rapat.' using errcode = '22023';
    end if;
  end if;

  insert into public.booking_transport
    (booking_id, guest_name, guest_count, pickup_at, pickup_location, destination, contact_details, notes)
  select b.id, x.guest_name, coalesce(x.guest_count, 1), x.pickup_at, x.pickup_location,
         coalesce(x.destination, r.location), x.contact_details, x.notes
  from jsonb_to_recordset(coalesce(p_transport, '[]'))
    as x(guest_name text, guest_count int, pickup_at timestamptz, pickup_location text,
         destination text, contact_details text, notes text);

  perform private.audit('booking.created', 'booking', b.id::text,
    jsonb_build_object('status', b.status, 'room_id', b.room_id, 'start_at', b.start_at, 'end_at', b.end_at));
  perform private.notify(v_uid,
    case when b.status = 'confirmed' then 'Pemesanan terkonfirmasi' else 'Pengajuan berhasil dikirim' end,
    format('Pemesanan %s untuk %s telah diterima.', b.booking_code, r.name), 'booking_submitted', b.id);
  return b;
end $$;

create function public.approve_booking(p_booking_id uuid) returns public.bookings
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

  update public.bookings set status = 'confirmed', approved_by = v_uid, approved_at = now(), expires_at = null
  where id = b.id returning * into b;
  insert into public.booking_approvals (booking_id, approver_id, decision) values (b.id, v_uid, 'approved');
  perform private.audit('booking.approved', 'booking', b.id::text);
  perform private.notify(b.organizer_id, 'Pemesanan disetujui',
    format('Pemesanan %s telah disetujui.', b.booking_code), 'booking_approved', b.id);
  return b;
end $$;

create function public.reject_booking(p_booking_id uuid, p_reason text) returns public.bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  b public.bookings;
begin
  if not private.has_role('approver') then
    raise exception 'FORBIDDEN: Anda tidak berwenang menolak pengajuan.' using errcode = '42501';
  end if;
  if length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'VALIDATION: Alasan penolakan wajib diisi.' using errcode = '22023';
  end if;
  select * into b from public.bookings where id = p_booking_id for update;
  if not found then
    raise exception 'NOT_FOUND: Pemesanan tidak ditemukan.' using errcode = 'P0002';
  elsif b.status <> 'pending_approval' then
    raise exception 'INVALID_STATUS: Hanya pengajuan yang menunggu persetujuan yang dapat ditolak.' using errcode = '22023';
  end if;

  update public.bookings set status = 'rejected', rejection_reason = trim(p_reason), expires_at = null
  where id = b.id returning * into b;
  update public.booking_facilities set fulfillment_status = 'cancelled' where booking_id = b.id;
  update public.booking_catering set status = 'cancelled' where booking_id = b.id;
  update public.booking_transport set status = 'cancelled' where booking_id = b.id;
  insert into public.booking_approvals (booking_id, approver_id, decision, reason)
  values (b.id, v_uid, 'rejected', trim(p_reason));
  perform private.audit('booking.rejected', 'booking', b.id::text, jsonb_build_object('reason', trim(p_reason)));
  perform private.notify(b.organizer_id, 'Pemesanan ditolak',
    format('Pemesanan %s ditolak. Alasan: %s', b.booking_code, trim(p_reason)), 'booking_rejected', b.id);
  return b;
end $$;

create function public.cancel_booking(p_booking_id uuid, p_reason text default null) returns public.bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_admin boolean := private.has_role('facility_admin');
  pol public.booking_policies;
  b public.bookings;
begin
  select * into pol from public.booking_policies;
  select * into b from public.bookings where id = p_booking_id for update;
  if not found or (b.organizer_id <> v_uid and not v_admin) then
    raise exception 'NOT_FOUND: Pemesanan tidak ditemukan.' using errcode = 'P0002';
  elsif b.status not in ('pending_approval', 'confirmed') then
    raise exception 'INVALID_STATUS: Pemesanan dengan status ini tidak dapat dibatalkan.' using errcode = '22023';
  elsif b.organizer_id <> v_uid and length(trim(coalesce(p_reason, ''))) = 0 then
    raise exception 'VALIDATION: Alasan wajib diisi saat membatalkan pemesanan milik orang lain.' using errcode = '22023';
  elsif not v_admin and b.start_at < now() + make_interval(mins => pol.cancel_min_minutes_before) then
    raise exception 'TOO_LATE: Batas waktu pembatalan sudah lewat. Hubungi admin fasilitas.' using errcode = '22023';
  end if;

  update public.bookings
  set status = 'cancelled', cancelled_by = v_uid, cancelled_at = now(),
      cancellation_reason = nullif(trim(p_reason), ''), expires_at = null,
      layout_status = case when layout_status = 'not_requested' then layout_status else 'cancelled' end
  where id = b.id returning * into b;
  update public.booking_facilities set fulfillment_status = 'cancelled' where booking_id = b.id;
  update public.booking_catering set status = 'cancelled' where booking_id = b.id;
  update public.booking_transport set status = 'cancelled' where booking_id = b.id;
  perform private.audit('booking.cancelled', 'booking', b.id::text, jsonb_build_object('reason', b.cancellation_reason));
  if b.organizer_id <> v_uid then
    perform private.notify(b.organizer_id, 'Pemesanan dibatalkan',
      format('Pemesanan %s dibatalkan oleh admin. Alasan: %s', b.booking_code, b.cancellation_reason),
      'booking_cancelled', b.id);
  end if;
  return b;
end $$;

-- Reschedule keeps the current status (assumption A-07, see docs/IMPLEMENTATION_PLAN.md).
create function public.reschedule_booking(
  p_booking_id uuid, p_start_at timestamptz, p_end_at timestamptz, p_room_id uuid default null)
returns public.bookings
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_admin boolean := private.has_role('facility_admin');
  pol public.booking_policies;
  b public.bookings;
  old_b public.bookings;
  r public.rooms;
begin
  select * into pol from public.booking_policies;
  select * into b from public.bookings where id = p_booking_id for update;
  if not found or (b.organizer_id <> v_uid and not v_admin) then
    raise exception 'NOT_FOUND: Pemesanan tidak ditemukan.' using errcode = 'P0002';
  elsif b.status not in ('pending_approval', 'confirmed') then
    raise exception 'INVALID_STATUS: Pemesanan dengan status ini tidak dapat diubah.' using errcode = '22023';
  elsif not v_admin and b.start_at < now() + make_interval(mins => pol.reschedule_min_minutes_before) then
    raise exception 'TOO_LATE: Batas waktu perubahan jadwal sudah lewat. Hubungi admin fasilitas.' using errcode = '22023';
  end if;
  old_b := b;

  select * into r from public.rooms where id = coalesce(p_room_id, b.room_id);
  if not found then
    raise exception 'NOT_FOUND: Ruangan tidak ditemukan.' using errcode = 'P0002';
  end if;
  perform private.validate_booking(r, p_start_at, p_end_at, b.participant_count, b.layout_type);
  perform private.expire_pending_bookings();

  begin
    update public.bookings
    set room_id = r.id, start_at = p_start_at, end_at = p_end_at,
        setup_start_at = p_start_at - make_interval(mins => r.setup_buffer_minutes),
        setup_end_at = p_end_at + make_interval(mins => r.cleanup_buffer_minutes)
    where id = b.id returning * into b;
  exception when exclusion_violation then
    raise exception 'CONFLICT: Jadwal baru bertabrakan dengan pemesanan lain atau maintenance.' using errcode = '23P01';
  end;
  perform private.validate_booking_facilities(b.id);
  update public.booking_catering set serving_at = p_start_at
  where booking_id = b.id and (serving_at < p_start_at - interval '1 hour' or serving_at > p_end_at);

  perform private.audit('booking.rescheduled', 'booking', b.id::text, jsonb_build_object(
    'old', jsonb_build_object('room_id', old_b.room_id, 'start_at', old_b.start_at, 'end_at', old_b.end_at),
    'new', jsonb_build_object('room_id', b.room_id, 'start_at', b.start_at, 'end_at', b.end_at)));
  perform private.notify(b.organizer_id, 'Jadwal rapat diubah',
    format('Jadwal pemesanan %s telah diubah.', b.booking_code), 'booking_rescheduled', b.id);
  return b;
end $$;

-- Availability for every room over a window, without exposing other users' booking details (PRD 4.3, AC-01).
create function public.room_availability(
  p_start_at timestamptz, p_end_at timestamptz, p_participant_count int default null)
returns table (
  room_id uuid, room_name text, room_code text, parent_resource_id uuid,
  min_capacity int, max_capacity int, status text, reason text)
language plpgsql stable security definer set search_path = '' as $$
begin
  perform private.require_user();
  if p_start_at is null or p_end_at is null or p_end_at <= p_start_at then
    raise exception 'INVALID_TIME: Jam selesai harus setelah jam mulai.' using errcode = '22023';
  end if;
  return query
  select r.id, r.name, r.code, r.parent_resource_id, r.min_capacity, r.max_capacity,
    case when o.closed then 'maintenance'
         when o.booked then 'booked'
         when o.pending then 'pending'
         when v.issue is not null then 'unavailable'
         else 'available' end,
    case when o.closed then 'Ruangan sedang maintenance/ditutup.'
         when o.booked then 'Sudah dipesan pada waktu tersebut.'
         when o.pending then 'Ada pengajuan yang menunggu persetujuan pada waktu tersebut.'
         else regexp_replace(v.issue, '^[A-Z_]+: ', '') end
  from public.rooms r
  cross join lateral (
    select private.booking_window_issue(r, p_start_at, p_end_at, coalesce(p_participant_count, r.min_capacity)) as issue
  ) v
  cross join lateral (
    select coalesce(bool_or(s.closure_id is not null), false) as closed,
           coalesce(bool_or(b.status in ('confirmed', 'completed', 'no_show')), false) as booked,
           coalesce(bool_or(b.status = 'pending_approval' and b.expires_at > now()), false) as pending
    from public.booking_slots s
    left join public.bookings b on b.id = s.booking_id
    where s.resource_id in (select private.conflict_resources(r.id, true))
      and s.period && tstzrange(p_start_at - make_interval(mins => r.setup_buffer_minutes),
                                p_end_at + make_interval(mins => r.cleanup_buffer_minutes), '[)')
  ) o
  order by r.name;
end $$;

-- ---------------------------------------------------------------- RLS
alter table public.departments enable row level security;
alter table public.profiles enable row level security;
alter table public.user_roles enable row level security;
alter table public.booking_policies enable row level security;
alter table public.rooms enable row level security;
alter table public.room_features enable row level security;
alter table public.room_closures enable row level security;
alter table public.bookings enable row level security;
alter table public.booking_slots enable row level security;
alter table public.booking_facilities enable row level security;
alter table public.booking_catering enable row level security;
alter table public.booking_transport enable row level security;
alter table public.booking_attendees enable row level security;
alter table public.booking_approvals enable row level security;
alter table public.notifications enable row level security;
alter table public.audit_logs enable row level security;

-- Master data: readable by any signed-in user, writable by the responsible admin.
create policy departments_read on public.departments for select to authenticated using (true);
create policy departments_write on public.departments for all to authenticated
  using (private.has_role('super_admin')) with check (private.has_role('super_admin'));
create policy policies_read on public.booking_policies for select to authenticated using (true);
create policy policies_write on public.booking_policies for update to authenticated
  using (private.has_role('super_admin')) with check (private.has_role('super_admin'));
create policy rooms_read on public.rooms for select to authenticated using (true);
create policy rooms_write on public.rooms for all to authenticated
  using (private.has_role('facility_admin')) with check (private.has_role('facility_admin'));
create policy room_features_read on public.room_features for select to authenticated using (true);
create policy room_features_write on public.room_features for all to authenticated
  using (private.has_role('facility_admin')) with check (private.has_role('facility_admin'));
create policy room_closures_read on public.room_closures for select to authenticated using (true);
create policy room_closures_write on public.room_closures for all to authenticated
  using (private.has_role('facility_admin')) with check (private.has_role('facility_admin'));

create policy profiles_read on public.profiles for select to authenticated using (true);
create policy profiles_admin on public.profiles for update to authenticated
  using (private.has_role('super_admin')) with check (private.has_role('super_admin'));
create policy user_roles_read on public.user_roles for select to authenticated
  using (user_id = (select auth.uid()) or private.has_role('super_admin'));
create policy user_roles_write on public.user_roles for all to authenticated
  using (private.has_role('super_admin')) with check (private.has_role('super_admin'));

-- Bookings: read-only for clients; every write goes through the RPCs above.
create policy bookings_read on public.bookings for select to authenticated using (
  organizer_id = (select auth.uid())
  or private.has_role('approver') or private.has_role('facility_admin')
  or private.has_role('catering_admin') or private.has_role('transport_admin'));
create policy booking_facilities_read on public.booking_facilities for select to authenticated using (
  private.has_role('approver') or private.has_role('facility_admin')
  or exists (select 1 from public.bookings b where b.id = booking_id and b.organizer_id = (select auth.uid())));
create policy booking_catering_read on public.booking_catering for select to authenticated using (
  private.has_role('approver') or private.has_role('facility_admin') or private.has_role('catering_admin')
  or exists (select 1 from public.bookings b where b.id = booking_id and b.organizer_id = (select auth.uid())));
-- Guest personal data: organizer, transport and facility admins only (PRD 4.4 tahap 7, 11).
create policy booking_transport_read on public.booking_transport for select to authenticated using (
  private.has_role('facility_admin') or private.has_role('transport_admin')
  or exists (select 1 from public.bookings b where b.id = booking_id and b.organizer_id = (select auth.uid())));
create policy booking_attendees_read on public.booking_attendees for select to authenticated using (
  private.has_role('facility_admin')
  or exists (select 1 from public.bookings b where b.id = booking_id and b.organizer_id = (select auth.uid())));
create policy booking_approvals_read on public.booking_approvals for select to authenticated using (
  private.has_role('approver') or private.has_role('facility_admin')
  or exists (select 1 from public.bookings b where b.id = booking_id and b.organizer_id = (select auth.uid())));

create policy notifications_read on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
create policy notifications_mark_read on public.notifications for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
revoke update on public.notifications from authenticated;
grant update (read_at) on public.notifications to authenticated;

create policy audit_logs_read on public.audit_logs for select to authenticated
  using (private.has_role('super_admin'));
-- booking_slots: RLS on, no policies => no client access.

-- ---------------------------------------------------------------- grants
revoke all on schema private from public;
revoke all on all functions in schema private from public;
grant usage on schema private to authenticated;
grant execute on function private.has_role(public.app_role) to authenticated;

revoke execute on function
  public.create_booking(uuid, text, timestamptz, timestamptz, int, text, public.meeting_mode,
    public.participant_type, uuid, text, text, text, public.layout_type, text, jsonb, jsonb, jsonb),
  public.approve_booking(uuid),
  public.reject_booking(uuid, text),
  public.cancel_booking(uuid, text),
  public.reschedule_booking(uuid, timestamptz, timestamptz, uuid),
  public.room_availability(timestamptz, timestamptz, int)
  from public, anon;
grant execute on function
  public.create_booking(uuid, text, timestamptz, timestamptz, int, text, public.meeting_mode,
    public.participant_type, uuid, text, text, text, public.layout_type, text, jsonb, jsonb, jsonb),
  public.approve_booking(uuid),
  public.reject_booking(uuid, text),
  public.cancel_booking(uuid, text),
  public.reschedule_booking(uuid, timestamptz, timestamptz, uuid),
  public.room_availability(timestamptz, timestamptz, int)
  to authenticated;
