-- Dinas pickup (client request 2026-11-18): where the group is picked up before leaving; null = no pickup needed.
-- The pickup time is the trip's start_at.
alter table public.official_trips add column pickup_location text;

-- New trailing parameter changes the signature, so the old overload must go (PostgREST can't pick between them).
drop function public.create_official_trip(text, text, timestamptz, timestamptz, jsonb, text);

-- p_members: [{"profile_id": uuid|null, "full_name": text, "position": text|null}, ...] in display order.
-- For accounts the name is taken from the profile, so a client can't mislabel a member.
create function public.create_official_trip(
  p_purpose text,
  p_destination text,
  p_start_at timestamptz,
  p_end_at timestamptz,
  p_members jsonb,
  p_notes text default null,
  p_pickup_location text default null)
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
    booking_code, organizer_id, purpose, destination, start_at, end_at, status, expires_at, notes, pickup_location)
  values (
    'DNS-' || to_char(now() at time zone pol.timezone, 'YYYYMMDD') || '-'
      || lpad(nextval('public.official_trip_code_seq')::text, 5, '0'),
    v_uid, trim(p_purpose), trim(p_destination), p_start_at, p_end_at,
    case when pol.approval_required then 'pending_approval' else 'confirmed' end::public.booking_status,
    case when pol.approval_required
         then least(now() + make_interval(hours => pol.pending_expiry_hours), p_start_at) end,
    nullif(trim(p_notes), ''), nullif(trim(p_pickup_location), ''))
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

revoke execute on function public.create_official_trip(text, text, timestamptz, timestamptz, jsonb, text, text) from public, anon;
grant execute on function public.create_official_trip(text, text, timestamptz, timestamptz, jsonb, text, text) to authenticated;
