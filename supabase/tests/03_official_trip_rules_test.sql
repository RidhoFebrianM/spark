-- Business trip (dinas) rules. Runs after 01_booking_rules_test.sql (reuses its test.* helpers and users).
\set ON_ERROR_STOP on
\set QUIET on

create function test.dinas(p_members jsonb, p_days int default 3) returns uuid language sql as $$
  select id from public.create_official_trip(
    p_purpose => 'Inspeksi unit', p_destination => 'PLTU Tanjung Balai Karimun',
    p_start_at => test.at(p_days, '07:00'), p_end_at => test.at(p_days + 2, '17:00'),
    -- Members without a phone get a valid one, so older cases test their own rule only.
    p_members => (select jsonb_agg(case when e ? 'phone' then e else e || '{"phone": "081234567890"}' end)
                  from jsonb_array_elements(p_members) e))
$$;

-- D01 one form for the whole group: members see it, get notified, approval flow, RLS
do $$
declare
  a uuid;
  t public.official_trips;
begin
  perform test.as_user('emp1');
  perform test.expect_error($q$select test.dinas('[]')$q$, '^VALIDATION');
  perform test.expect_error($q$select test.dinas('[{"full_name": " "}]')$q$, '^VALIDATION');
  perform test.expect_error(format('select test.dinas(%L)',
    jsonb_build_array(jsonb_build_object('profile_id', test.u('inactive')))), '^VALIDATION');
  perform test.expect_error(format('select test.dinas(%L)', jsonb_build_array(
    jsonb_build_object('profile_id', test.u('emp2')), jsonb_build_object('profile_id', test.u('emp2')))), '^VALIDATION');
  perform test.expect_error($q$select test.dinas('[{"full_name": "Budi"}]', -1)$q$, '^TOO_SOON');
  perform test.expect_error($q$select test.dinas('[{"full_name": "Budi"}]', 90)$q$, '^TOO_FAR');

  a := test.dinas(jsonb_build_array(
    jsonb_build_object('profile_id', test.u('emp1')),
    jsonb_build_object('profile_id', test.u('emp2'), 'full_name', 'Nama palsu'),
    jsonb_build_object('full_name', ' Budi PLTU ', 'position', 'Operator')));
  select * into t from public.official_trips where id = a;
  assert t.status = 'pending_approval', 'pending until approved';
  assert t.booking_code ~ '^DNS-\d{8}-\d{5}$', 'code format: ' || t.booking_code;
  assert (select array_agg(full_name order by sort_order) from public.official_trip_members where trip_id = a)
         = array['User emp1', 'User emp2', 'Budi PLTU'], 'account names come from profiles, order kept';

  -- A member sees the trip without filling anything; an outsider doesn't.
  perform test.as_user('emp2');
  assert (select count(*) from public.official_trips where id = a) = 1, 'member sees trip';
  assert (select count(*) from public.official_trip_members where trip_id = a) = 3, 'member sees group';
  perform test.expect_error(format('select public.cancel_official_trip(%L)', a), '^NOT_FOUND');
  perform test.expect_error(format('select public.approve_official_trip(%L)', a), '^FORBIDDEN');
  perform test.expect_error(format('insert into public.official_trip_members (trip_id, full_name, sort_order) values (%L, %L, 9)', a, 'x'),
                            'permission denied|row-level security');
  perform test.as_user('facility');
  assert (select count(*) from public.official_trips where id = a) = 0, 'outsider cannot read trip';
  assert (select count(*) from public.official_trip_members where trip_id = a) = 0, 'outsider cannot read members';

  perform test.as_postgres();
  assert exists (select 1 from public.notifications where user_id = test.u('emp2') and type = 'trip_member'),
    'member notified';
  assert not exists (select 1 from public.notifications where user_id = test.u('emp1') and type = 'trip_member'),
    'organizer not double-notified';
  assert exists (select 1 from public.notifications where user_id = test.u('super') and type = 'trip_pending'),
    'admin notified of new request';

  perform test.as_user('super');
  perform test.expect_error(format('select public.reject_official_trip(%L, %L)', a, ' '), '^VALIDATION');
  perform public.approve_official_trip(a);
  perform test.expect_error(format('select public.approve_official_trip(%L)', a), '^INVALID_STATUS');

  perform test.as_user('emp1');
  perform public.cancel_official_trip(a);
  perform test.expect_error(format('select public.cancel_official_trip(%L)', a), '^INVALID_STATUS');
  perform test.as_postgres();
  assert exists (select 1 from public.notifications where user_id = test.u('emp2') and type = 'trip_cancelled'),
    'member told of cancellation';
  perform test.pass('D01 official trip rules');

  -- D02 pickup location: stored trimmed; blank means no pickup
  perform test.as_user('emp1');
  a := (public.create_official_trip('Inspeksi', 'PLTU', test.at(3, '07:00'), test.at(4, '17:00'),
        '[{"full_name": "Budi", "phone": "0812345678"}]', null, ' Lobi UBP Kepri ')).id;
  assert (select pickup_location from public.official_trips where id = a) = 'Lobi UBP Kepri', 'pickup trimmed';
  a := (public.create_official_trip('Inspeksi', 'PLTU', test.at(3, '07:00'), test.at(4, '17:00'),
        '[{"full_name": "Budi", "phone": "0812345678"}]', null, '  ')).id;
  assert (select pickup_location from public.official_trips where id = a) is null, 'blank pickup = none';
  perform test.as_postgres();
  perform test.pass('D02 official trip pickup');

  -- D03 the filer must give a phone number; other members may leave it out; spaces/dashes are stripped
  perform test.as_user('emp1');
  perform test.expect_error(format('select public.create_official_trip(%L, %L, %L, %L, %L)', 'Inspeksi', 'PLTU',
    test.at(3, '07:00'), test.at(4, '17:00'), jsonb_build_array(jsonb_build_object('profile_id', test.u('emp1')))),
    '^VALIDATION');
  perform test.expect_error($q$select test.dinas('[{"full_name": "Budi", "phone": "08abc"}]')$q$, '^VALIDATION');
  perform test.expect_error($q$select test.dinas('[{"full_name": "Budi", "phone": "0812"}]')$q$, '^VALIDATION');
  a := test.dinas(format('[{"profile_id": "%s", "phone": "+62 812-3456-7890"}, {"full_name": "Budi", "phone": ""}]',
    test.u('emp1'))::jsonb);
  assert (select array_agg(phone order by sort_order) from public.official_trip_members where trip_id = a)
         = array['+6281234567890', null], 'filer phone normalized, member phone optional';
  perform test.as_postgres();
  perform test.pass('D03 official trip member phone');
end $$;
