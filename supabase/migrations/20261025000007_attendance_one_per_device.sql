-- One attendance per phone per meeting (client correction 2026-10-25): the attendance page sends a random
-- device id kept in the browser, and a second submission from that device for the same meeting is refused.
-- shortcut: a private window or cleared site data gets a new id; real device binding would need accounts.

alter table public.booking_attendees add column device_id text;
create unique index booking_attendees_device_idx on public.booking_attendees (booking_id, device_id);

-- Replaces the 4-argument version so no caller can skip the device id.
drop function public.submit_attendance(text, text, text, text);

create function public.submit_attendance(
  p_token text, p_device text, p_name text, p_position text, p_company text)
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
  elsif coalesce(p_device, '') !~ '^[A-Za-z0-9-]{16,64}$' then
    raise exception 'VALIDATION: Perangkat tidak dikenali. Muat ulang halaman lalu coba lagi.' using errcode = '22023';
  elsif v_name = '' or v_position = '' or v_company = '' then
    raise exception 'VALIDATION: Nama, jabatan, dan perusahaan wajib diisi.' using errcode = '22023';
  elsif length(v_name) > 100 or length(v_position) > 100 or length(v_company) > 100 then
    raise exception 'VALIDATION: Isian maksimal 100 karakter.' using errcode = '22023';
  elsif exists (select 1 from public.booking_attendees where booking_id = b.id and device_id = p_device) then
    raise exception 'DEVICE_USED: HP ini sudah dipakai untuk absen di rapat ini.' using errcode = '23505';
  end if;
  -- shortcut: no per-device rate limit; a flat cap per meeting stops a leaked link from flooding the list.
  if (select count(*) from public.booking_attendees where booking_id = b.id) >= 500 then
    raise exception 'CLOSED: Daftar hadir rapat ini sudah penuh.' using errcode = '22023';
  end if;
  insert into public.booking_attendees
    (booking_id, device_id, participant_name, position, company, attendance_status, checked_in_at)
  values (b.id, p_device, v_name, v_position, v_company, 'present', now());
exception when unique_violation then
  -- Two taps racing past the check above land here too.
  if exists (select 1 from public.booking_attendees where booking_id = b.id and device_id = p_device) then
    raise exception 'DEVICE_USED: HP ini sudah dipakai untuk absen di rapat ini.' using errcode = '23505';
  end if;
  raise exception 'DUPLICATE: Kehadiran atas nama ini sudah tercatat.' using errcode = '23505';
end $$;

revoke execute on function public.submit_attendance(text, text, text, text, text) from public;
grant execute on function public.submit_attendance(text, text, text, text, text) to anon, authenticated;
