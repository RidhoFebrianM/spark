-- QR attendance (client request 2026-10-25): every approved booking has one QR. Attendees (employees and
-- external guests, no account) scan it and fill name, position and company. The form is open from 15 minutes
-- before the meeting starts until 15 minutes after; only the organizer and admins see the list.

-- Unguessable per-booking code carried in the QR link (not the booking id). 128 random bits.
alter table public.bookings
  add column attendance_token text not null default replace(gen_random_uuid()::text, '-', '') unique;

alter table public.booking_attendees
  add column position text,
  add column company text;
create unique index booking_attendees_once_idx
  on public.booking_attendees (booking_id, lower(participant_name), lower(coalesce(company, '')));

-- What the attendance page shows before submitting. Callable without an account; reveals only the
-- meeting title, room and times, and only to someone holding the code.
create function public.attendance_info(p_token text)
returns table (title text, room_name text, start_at timestamptz, end_at timestamptz,
               opens_at timestamptz, closes_at timestamptz, state text)
language sql stable security definer set search_path = '' as $$
  select b.title, r.name, b.start_at, b.end_at,
         b.start_at - interval '15 minutes', b.start_at + interval '15 minutes',
         case when b.status <> 'confirmed' then 'unavailable'
              when now() < b.start_at - interval '15 minutes' then 'not_yet'
              when now() > b.start_at + interval '15 minutes' then 'closed'
              else 'open' end
  from public.bookings b join public.rooms r on r.id = b.room_id
  where b.attendance_token = p_token;
$$;

create function public.submit_attendance(p_token text, p_name text, p_position text, p_company text)
returns void language plpgsql security definer set search_path = '' as $$
declare
  b public.bookings;
  v_name text := btrim(coalesce(p_name, ''));
  v_position text := btrim(coalesce(p_position, ''));
  v_company text := btrim(coalesce(p_company, ''));
begin
  select * into b from public.bookings where attendance_token = p_token;
  if not found or b.status <> 'confirmed' then
    raise exception 'NOT_FOUND: Kode absensi tidak valid.' using errcode = 'P0002';
  elsif now() < b.start_at - interval '15 minutes' then
    raise exception 'NOT_YET: Absensi dibuka pukul %.',
      to_char((b.start_at - interval '15 minutes') at time zone (select timezone from public.booking_policies), 'HH24:MI')
      using errcode = '22023';
  elsif now() > b.start_at + interval '15 minutes' then
    raise exception 'CLOSED: Absensi sudah ditutup.' using errcode = '22023';
  elsif v_name = '' or v_position = '' or v_company = '' then
    raise exception 'VALIDATION: Nama, jabatan, dan perusahaan wajib diisi.' using errcode = '22023';
  elsif length(v_name) > 100 or length(v_position) > 100 or length(v_company) > 100 then
    raise exception 'VALIDATION: Isian maksimal 100 karakter.' using errcode = '22023';
  end if;
  -- shortcut: no per-device rate limit; a flat cap per meeting stops a leaked link from flooding the list.
  if (select count(*) from public.booking_attendees where booking_id = b.id) >= 500 then
    raise exception 'CLOSED: Daftar hadir rapat ini sudah penuh.' using errcode = '22023';
  end if;
  insert into public.booking_attendees
    (booking_id, participant_name, position, company, attendance_status, checked_in_at)
  values (b.id, v_name, v_position, v_company, 'present', now());
exception when unique_violation then
  raise exception 'DUPLICATE: Kehadiran atas nama ini sudah tercatat.' using errcode = '23505';
end $$;

revoke execute on function public.attendance_info(text), public.submit_attendance(text, text, text, text) from public;
grant execute on function public.attendance_info(text), public.submit_attendance(text, text, text, text)
  to anon, authenticated;
