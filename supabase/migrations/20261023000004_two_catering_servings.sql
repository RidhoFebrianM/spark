-- Catering can be served twice in one meeting (client request 2026-10-23: "Snack 1" and "Snack 2").
-- booking_catering goes from one row per booking to at most two, numbered by `sequence`.

alter table public.booking_catering drop constraint booking_catering_booking_id_key;
alter table public.booking_catering
  add column sequence smallint not null default 1 check (sequence between 1 and 2),
  add constraint booking_catering_booking_sequence_key unique (booking_id, sequence);

create or replace function public.create_booking(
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
    -- An array of up to two requests (e.g. Snack 1 + Snack 2); a single object is still accepted.
    if jsonb_typeof(p_catering) = 'array' and jsonb_array_length(p_catering) > 2 then
      raise exception 'VALIDATION: Konsumsi maksimal dua kali penyajian.' using errcode = '22023';
    end if;
    insert into public.booking_catering (booking_id, sequence, catering_type, quantity, serving_at, notes)
    select b.id, x.n::smallint, x.catering_type, coalesce(x.quantity, p_participant_count),
           coalesce(x.serving_at, p_start_at), x.notes
    from rows from (
      jsonb_to_recordset(case when jsonb_typeof(p_catering) = 'array' then p_catering else jsonb_build_array(p_catering) end)
        as (catering_type public.catering_type, quantity int, serving_at timestamptz, notes text)
    ) with ordinality as x(catering_type, quantity, serving_at, notes, n);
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
