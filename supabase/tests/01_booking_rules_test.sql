-- Business-rule tests for the core schema. Run via supabase/tests/run.sh.
-- Each DO block raises (and stops the run) on the first failed assertion.
\set ON_ERROR_STOP on
\set QUIET on

create schema test;
grant usage on schema test to authenticated, anon;

create function test.u(p_name text) returns uuid language sql immutable as $$ select md5(p_name)::uuid $$;

create function test.as_user(p_name text) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claim.sub', coalesce(test.u(p_name)::text, ''), false);
  execute 'set role authenticated';
end $$;

create function test.as_postgres() returns void language plpgsql as $$
begin
  execute 'reset role';
  perform set_config('request.jwt.claim.sub', '', false);
end $$;

create function test.at(p_days int, p_time time) returns timestamptz language sql stable as $$
  select (((now() at time zone 'Asia/Jakarta')::date + p_days) + p_time) at time zone 'Asia/Jakarta'
$$;

create function test.room(p_code text) returns uuid language sql stable as $$
  select id from public.rooms where code = p_code
$$;

create function test.book(p_code text, p_days int, p_start time, p_end time, p_n int default 5)
returns uuid language sql as $$
  select id from public.create_booking(
    p_room_id => test.room(p_code), p_title => 'Rapat uji',
    p_start_at => test.at(p_days, p_start), p_end_at => test.at(p_days, p_end), p_participant_count => p_n)
$$;

create function test.expect_error(p_sql text, p_pattern text) returns void language plpgsql as $$
begin
  execute p_sql;
  raise exception 'TEST FAILED: expected error ~ "%" but succeeded: %', p_pattern, p_sql;
exception when others then
  if sqlerrm like 'TEST FAILED:%' then raise; end if;
  if sqlerrm !~ p_pattern then
    raise exception 'TEST FAILED: expected error ~ "%", got "%" for: %', p_pattern, sqlerrm, p_sql;
  end if;
end $$;

create function test.status(p_id uuid) returns public.booking_status language sql stable security definer as $$
  select status from public.bookings where id = p_id
$$;

create function test.pass(p_name text) returns void language plpgsql as $$
begin raise notice 'PASS %', p_name; end $$;

-- Users: every auth user gets a profile + employee role via trigger.
insert into auth.users (id, email, raw_user_meta_data)
select test.u(n), n || '@dev.local', jsonb_build_object('full_name', 'User ' || n)
from unnest(array['emp1', 'emp2', 'approver', 'facility', 'catering', 'transport', 'inactive', 'super']) n;
insert into public.user_roles (user_id, role) values
  (test.u('approver'), 'approver'), (test.u('facility'), 'facility_admin'),
  (test.u('catering'), 'catering_admin'), (test.u('transport'), 'transport_admin'),
  (test.u('super'), 'super_admin');
update public.profiles set is_active = false where id = test.u('inactive');

-- T01 authentication is required (AC-10)
do $$ begin
  execute 'set role anon';
  perform test.expect_error($q$select test.book('ANW', 2, '09:00', '10:00')$q$, 'permission denied');
  perform test.as_postgres();
  execute 'set role authenticated';
  perform test.expect_error($q$select test.book('ANW', 2, '09:00', '10:00')$q$, '^FORBIDDEN');
  perform test.as_user('inactive');
  perform test.expect_error($q$select test.book('ANW', 2, '09:00', '10:00')$q$, '^FORBIDDEN');
  perform test.as_postgres();
  perform test.pass('T01 authentication required');
end $$;

-- T02 capacity (AC-02)
do $$ begin
  perform test.as_user('emp1');
  perform test.expect_error($q$select test.book('MGR', 1, '09:00', '10:00', 20)$q$, '^CAPACITY');
  perform test.expect_error($q$select test.book('UBP-A', 1, '09:00', '10:00', 30)$q$, '^CAPACITY');
  perform test.expect_error($q$select test.book('ANW', 1, '09:00', '10:00', 0)$q$, '^CAPACITY');
  perform test.as_postgres();
  perform test.pass('T02 capacity validation');
end $$;

-- T03 time, duration, hours, lead time, layout
do $$ begin
  perform test.as_user('emp1');
  perform test.expect_error($q$select test.book('ANW', 1, '10:00', '09:00')$q$, '^INVALID_TIME');
  perform test.expect_error($q$select test.book('ANW', 1, '10:00', '10:00')$q$, '^INVALID_TIME');
  perform test.expect_error($q$select test.book('ANW', 1, '09:00', '09:15')$q$, '^INVALID_DURATION');
  perform test.expect_error($q$select test.book('ANW', 1, '07:00', '16:00')$q$, '^INVALID_DURATION');
  perform test.expect_error($q$select test.book('ANW', 1, '06:00', '08:00')$q$, '^OUTSIDE_HOURS');
  perform test.expect_error($q$select test.book('ANW', 1, '16:00', '18:00')$q$, '^OUTSIDE_HOURS');
  perform test.expect_error($q$select test.book('ANW', -1, '09:00', '10:00')$q$, '^TOO_SOON');
  perform test.expect_error($q$select test.book('ANW', 90, '09:00', '10:00')$q$, '^TOO_FAR');
  perform test.expect_error($q$select public.create_booking(p_room_id => test.room('MGR'), p_title => 'x',
      p_start_at => test.at(1, '09:00'), p_end_at => test.at(1, '10:00'), p_participant_count => 5,
      p_layout_type => 'seminar')$q$, '^LAYOUT_NOT_ALLOWED');
  perform test.expect_error($q$select public.create_booking(p_room_id => test.room('MGR'), p_title => '  ',
      p_start_at => test.at(1, '09:00'), p_end_at => test.at(1, '10:00'), p_participant_count => 5)$q$, '^VALIDATION');
  perform test.as_postgres();
  perform test.pass('T03 time/duration/hours/layout validation');
end $$;

-- T04 create -> pending_approval, booking code, notification, audit (AC-05)
do $$
declare
  v uuid;
  b public.bookings;
begin
  perform test.as_user('emp1');
  v := test.book('ANW', 2, '09:00', '10:00');
  select * into b from public.bookings where id = v;
  assert b.status = 'pending_approval', 'status should be pending_approval';
  assert b.booking_code ~ '^SPK-\d{8}-\d{5}$', 'booking code format: ' || b.booking_code;
  assert b.expires_at is not null and b.expires_at <= b.start_at, 'pending must expire no later than start';
  assert b.setup_start_at = b.start_at - interval '15 min' and b.setup_end_at = b.end_at + interval '15 min', 'buffers';
  assert exists (select 1 from public.notifications where related_booking_id = v and type = 'booking_submitted'),
    'organizer notified';
  perform test.as_postgres();
  assert exists (select 1 from public.audit_logs where entity_id = v::text and action = 'booking.created'), 'audit';
  perform test.pass('T04 create booking');
end $$;

-- T05 conflicts incl. buffers (AC-03)
do $$ begin
  perform test.as_user('emp2');
  perform test.expect_error($q$select test.book('ANW', 2, '09:30', '10:30')$q$, '^CONFLICT');
  perform test.expect_error($q$select test.book('ANW', 2, '08:00', '11:00')$q$, '^CONFLICT');
  -- 10:00 start: its 15 min setup overlaps the previous booking's 15 min cleanup.
  perform test.expect_error($q$select test.book('ANW', 2, '10:00', '11:00')$q$, '^CONFLICT');
  perform test.book('ANW', 2, '10:30', '11:30');
  perform test.book('PLTD', 2, '09:00', '10:00');
  perform test.as_postgres();
  perform test.pass('T05 conflict prevention incl. buffers');
end $$;

-- T06 UBP hierarchy, concurrent children NOT allowed (default) (AC-04)
do $$ begin
  perform test.as_user('emp1');
  perform test.book('UBP-A', 3, '09:00', '10:00');
  perform test.as_user('emp2');
  perform test.expect_error($q$select test.book('UBP', 3, '09:00', '10:00')$q$, '^CONFLICT');
  perform test.expect_error($q$select test.book('UBP-B', 3, '09:00', '10:00')$q$, '^CONFLICT');
  perform test.book('UBP', 4, '09:00', '10:00', 50);
  perform test.as_user('emp1');
  perform test.expect_error($q$select test.book('UBP-A', 4, '09:30', '10:30')$q$, '^CONFLICT');
  perform test.expect_error($q$select test.book('UBP-B', 4, '09:00', '10:00')$q$, '^CONFLICT');
  perform test.as_postgres();
  perform test.pass('T06 UBP Full/A/B (children exclusive)');
end $$;

-- T07 UBP hierarchy, concurrent children allowed by configuration (AC-04)
do $$
declare
  v_b uuid;
begin
  perform test.as_user('facility');
  update public.rooms set allow_concurrent_children = true where code = 'UBP';
  perform test.as_user('emp2');
  v_b := test.book('UBP-B', 3, '09:00', '10:00');          -- A already booked day 3
  perform test.expect_error($q$select test.book('UBP', 3, '09:00', '10:00')$q$, '^CONFLICT');
  perform test.expect_error($q$select test.book('UBP-B', 4, '09:00', '10:00')$q$, '^CONFLICT'); -- Full day 4
  -- Re-forbidding while A and B overlap must be refused, not leave inconsistent slots.
  perform test.as_user('facility');
  perform test.expect_error($q$update public.rooms set allow_concurrent_children = false where code = 'UBP'$q$, '^CONFLICT');
  perform public.cancel_booking(v_b, 'Uji konfigurasi');
  update public.rooms set allow_concurrent_children = false where code = 'UBP';
  perform test.as_user('emp2');
  perform test.expect_error($q$select test.book('UBP-B', 3, '09:00', '10:00')$q$, '^CONFLICT');
  perform test.as_postgres();
  perform test.pass('T07 UBP concurrency is configuration-driven and safely re-derived');
end $$;

-- T08 availability reflects pending / booked / maintenance / capacity (AC-01)
do $$
declare
  v uuid;
  s text;
begin
  perform test.as_user('emp1');
  v := test.book('UBP-A', 6, '09:00', '10:00');
  select status into s from public.room_availability(test.at(6, '09:00'), test.at(6, '10:00')) where room_code = 'UBP-A';
  assert s = 'pending', 'UBP-A pending, got ' || s;
  select status into s from public.room_availability(test.at(6, '09:00'), test.at(6, '10:00')) where room_code = 'UBP';
  assert s = 'pending', 'UBP Full blocked by pending A, got ' || s;
  select status into s from public.room_availability(test.at(6, '09:00'), test.at(6, '10:00')) where room_code = 'ANW';
  assert s = 'available', 'ANW available, got ' || s;
  select status into s from public.room_availability(test.at(6, '09:00'), test.at(6, '10:00'), 20) where room_code = 'MGR';
  assert s = 'unavailable', 'MGR too small, got ' || s;

  perform test.as_user('approver');
  perform public.approve_booking(v);
  perform test.as_user('emp2');
  select status into s from public.room_availability(test.at(6, '09:00'), test.at(6, '10:00')) where room_code = 'UBP';
  assert s = 'booked', 'UBP Full booked via A, got ' || s;

  perform test.as_user('facility');
  insert into public.room_closures (room_id, start_at, end_at, reason)
  values (test.room('PLTD'), test.at(6, '08:00'), test.at(6, '12:00'), 'Perbaikan AC');
  perform test.as_user('emp2');
  select status into s from public.room_availability(test.at(6, '09:00'), test.at(6, '10:00')) where room_code = 'PLTD';
  assert s = 'maintenance', 'PLTD maintenance, got ' || s;
  perform test.expect_error($q$select test.book('PLTD', 6, '10:00', '11:00')$q$, '^CONFLICT');

  -- Closing a room over an existing booking is refused.
  perform test.as_user('facility');
  perform test.expect_error($q$insert into public.room_closures (room_id, start_at, end_at, reason)
      values (test.room('ANW'), test.at(2, '08:00'), test.at(2, '12:00'), 'x')$q$, '^CONFLICT');
  -- Employees cannot close rooms.
  perform test.as_user('emp1');
  perform test.expect_error($q$insert into public.room_closures (room_id, start_at, end_at, reason)
      values (test.room('MGR'), test.at(6, '08:00'), test.at(6, '12:00'), 'x')$q$, 'row-level security');
  perform test.as_postgres();
  perform test.pass('T08 availability statuses');
end $$;

-- T09 approval & rejection (AC-05, AC-06, AC-10)
do $$
declare
  v uuid;
  b public.bookings;
begin
  perform test.as_user('emp1');
  v := test.book('MGR', 5, '09:00', '10:00');
  perform test.expect_error(format('select public.approve_booking(%L)', v), '^FORBIDDEN');
  perform test.expect_error(format('select public.reject_booking(%L, %L)', v, 'x'), '^FORBIDDEN');
  perform test.as_user('approver');
  perform test.expect_error(format('select public.reject_booking(%L, %L)', v, '   '), '^VALIDATION');
  perform public.reject_booking(v, 'Ruangan dipakai direksi');
  perform test.expect_error(format('select public.approve_booking(%L)', v), '^INVALID_STATUS');
  perform test.as_user('emp1');
  select * into b from public.bookings where id = v;
  assert b.status = 'rejected' and b.rejection_reason = 'Ruangan dipakai direksi', 'organizer sees rejection + reason';
  assert exists (select 1 from public.booking_approvals where booking_id = v and decision = 'rejected'), 'approval history';
  -- Rejection released the slot.
  perform test.as_user('emp2');
  v := test.book('MGR', 5, '09:00', '10:00');
  perform test.as_user('approver');
  perform public.approve_booking(v);
  assert test.status(v) = 'confirmed', 'approved -> confirmed';
  perform test.as_postgres();
  perform test.pass('T09 approval & rejection');
end $$;

-- T10 cancellation (AC-08)
do $$
declare
  v uuid;
begin
  perform test.as_user('emp1');
  v := test.book('MGR', 7, '09:00', '10:00');
  perform test.as_user('emp2');
  perform test.expect_error(format('select public.cancel_booking(%L)', v), '^NOT_FOUND');
  perform test.as_user('facility');
  perform test.expect_error(format('select public.cancel_booking(%L)', v), '^VALIDATION');
  perform test.as_user('emp1');
  perform public.cancel_booking(v, 'Rapat ditunda');
  assert test.status(v) = 'cancelled', 'cancelled';
  perform test.expect_error(format('select public.cancel_booking(%L)', v), '^INVALID_STATUS');
  perform test.as_user('emp2');
  perform test.book('MGR', 7, '09:00', '10:00');            -- slot released
  perform test.as_postgres();
  assert exists (select 1 from public.audit_logs where entity_id = v::text and action = 'booking.cancelled'
                 and actor_id = test.u('emp1')), 'cancel audit';
  perform test.pass('T10 cancellation');
end $$;

-- T11 clients cannot bypass RPCs or read others' data (AC-10)
do $$
declare
  n int;
  v uuid;
begin
  perform test.as_user('emp1');
  v := test.book('ANW', 9, '09:00', '10:00');
  perform test.expect_error(format($q$insert into public.bookings (booking_code, organizer_id, room_id, title,
      participant_count, start_at, end_at, setup_start_at, setup_end_at, status)
      values ('X', %L, test.room('ANW'), 'x', 1, now(), now() + interval '1h', now(), now() + interval '1h', 'confirmed')$q$,
      test.u('emp1')), 'row-level security');
  update public.bookings set status = 'confirmed' where id = v;
  assert test.status(v) = 'pending_approval', 'client cannot change status directly';
  delete from public.bookings where id = v;                  -- no delete policy: 0 rows
  assert test.status(v) = 'pending_approval', 'client cannot delete';
  select count(*) into n from public.booking_slots;
  assert n = 0, 'booking_slots hidden';
  select count(*) into n from public.audit_logs;
  assert n = 0, 'audit_logs hidden from employees';
  perform test.expect_error(format($q$insert into public.user_roles (user_id, role) values (%L, 'super_admin')$q$,
      test.u('emp1')), 'row-level security');
  perform test.expect_error($q$update public.notifications set title = 'x'$q$, 'permission denied');
  update public.notifications set read_at = now() where related_booking_id = v;
  perform test.as_user('emp2');
  select count(*) into n from public.bookings where organizer_id = test.u('emp1');
  assert n = 0, 'employees cannot read others'' bookings';
  select count(*) into n from public.notifications where user_id = test.u('emp1');
  assert n = 0, 'employees cannot read others'' notifications';
  perform test.as_user('emp1');
  update public.rooms set max_capacity = 500 where code = 'MGR';
  perform test.as_postgres();
  assert (select max_capacity from public.rooms where code = 'MGR') = 10, 'employee cannot edit rooms';
  select count(*) into n from public.notifications where related_booking_id = v and read_at is not null;
  assert n = 1, 'owner can mark notification read';
  perform test.pass('T11 RLS / no direct writes');
end $$;

-- T12 facility, catering, transport requests + need-to-know access (AC-07)
do $$
declare
  v uuid;
  n int;
begin
  perform test.as_user('emp1');
  perform test.expect_error($q$select public.create_booking(p_room_id => test.room('MGR'), p_title => 'x',
      p_start_at => test.at(10, '09:00'), p_end_at => test.at(10, '10:00'), p_participant_count => 5,
      p_facilities => '[{"facility_type":"projector","quantity":1}]')$q$, '^FACILITY_UNAVAILABLE');
  perform test.expect_error($q$select public.create_booking(p_room_id => test.room('PLTD'), p_title => 'x',
      p_start_at => test.at(10, '09:00'), p_end_at => test.at(10, '10:00'), p_participant_count => 5,
      p_facilities => '[{"facility_type":"microphone","quantity":9}]')$q$, '^FACILITY_UNAVAILABLE');
  select count(*) into n from public.bookings where start_at = test.at(10, '09:00');
  assert n = 0, 'failed booking rolled back entirely';

  select id into v from public.create_booking(
    p_room_id => test.room('PLTD'), p_title => 'Rapat koordinasi', p_meeting_mode => 'hybrid',
    p_start_at => test.at(10, '09:00'), p_end_at => test.at(10, '11:00'), p_participant_count => 30,
    p_layout_type => 'u_shape',
    p_facilities => '[{"facility_type":"projector","quantity":1},{"facility_type":"microphone","quantity":2,"notes":"wireless"}]',
    p_catering => '{"catering_type":"snack"}',
    p_transport => format('[{"guest_name":"Narasumber","pickup_at":"%s","pickup_location":"Bandara Hang Nadim"}]',
                          test.at(10, '07:30'))::jsonb);
  select count(*) into n from public.booking_facilities where booking_id = v and fulfillment_status = 'pending';
  assert n = 2, 'facility requests recorded';
  assert (select quantity from public.booking_catering where booking_id = v) = 30, 'catering defaults to participants';
  assert (select layout_status from public.bookings where id = v) = 'pending', 'layout request tracked';
  select count(*) into n from public.booking_transport where booking_id = v;
  assert n = 1, 'organizer sees own transport request';

  perform test.as_user('catering');
  select count(*) into n from public.booking_catering where booking_id = v;
  assert n = 1, 'catering admin sees catering';
  select count(*) into n from public.booking_transport where booking_id = v;
  assert n = 0, 'catering admin cannot see guest data';
  perform test.as_user('transport');
  select count(*) into n from public.booking_transport where booking_id = v;
  assert n = 1, 'transport admin sees guest data';
  perform test.as_user('emp2');
  select count(*) into n from public.booking_transport where booking_id = v;
  assert n = 0, 'other employees cannot see guest data';
  perform test.as_postgres();
  perform test.pass('T12 operational requests & need-to-know access');
end $$;

-- T13 pending expiry releases the slot
do $$
declare
  v uuid;
begin
  perform test.as_user('emp1');
  v := test.book('MGR', 8, '09:00', '10:00');
  perform test.as_postgres();
  update public.bookings set expires_at = now() - interval '1 minute' where id = v;
  perform test.as_user('emp2');
  perform test.book('MGR', 8, '09:00', '10:00');
  perform test.as_postgres();
  assert test.status(v) = 'cancelled', 'expired pending booking cancelled';
  perform test.pass('T13 pending expiry');
end $$;

-- T14 reschedule re-runs validation and conflict checks
do $$
declare
  v uuid;
begin
  perform test.as_user('emp2');
  perform test.book('MGR', 11, '11:00', '12:00');
  perform test.as_user('emp1');
  v := test.book('MGR', 11, '09:00', '10:00');
  perform test.expect_error(format('select public.reschedule_booking(%L, %L, %L)', v, test.at(11, '11:00'), test.at(11, '12:00')), '^CONFLICT');
  perform test.expect_error(format('select public.reschedule_booking(%L, %L, %L)', v, test.at(11, '18:00'), test.at(11, '19:00')), '^OUTSIDE_HOURS');
  perform public.reschedule_booking(v, test.at(11, '13:00'), test.at(11, '14:00'));
  perform test.book('MGR', 11, '09:00', '10:00');           -- old slot released
  perform test.as_user('emp2');
  perform test.expect_error(format('select public.reschedule_booking(%L, %L, %L)', v, test.at(11, '15:00'), test.at(11, '16:00')), '^NOT_FOUND');
  perform test.as_postgres();
  assert exists (select 1 from public.audit_logs where entity_id = v::text and action = 'booking.rescheduled'), 'audit';
  perform test.pass('T14 reschedule');
end $$;

-- T15 approval can be switched off by policy
do $$
declare
  v uuid;
begin
  perform test.as_user('emp1');
  update public.booking_policies set approval_required = false;
  perform test.as_postgres();
  assert (select approval_required from public.booking_policies), 'employee cannot change policy';
  perform test.as_user('super');
  update public.booking_policies set approval_required = false;
  perform test.as_user('emp1');
  v := test.book('ANW', 12, '09:00', '10:00');
  assert test.status(v) = 'confirmed', 'no approval -> confirmed';
  perform test.as_user('super');
  update public.booking_policies set approval_required = true;
  perform test.as_postgres();
  perform test.pass('T15 approval policy toggle');
end $$;

-- T16 room hierarchy stays one level
do $$ begin
  perform test.as_user('facility');
  perform test.expect_error($q$insert into public.rooms (name, code, max_capacity, parent_resource_id)
      values ('x', 'X', 5, test.room('UBP-A'))$q$, '^VALIDATION');
  perform test.as_postgres();
  perform test.pass('T16 one-level hierarchy');
end $$;

-- T17 schedule hides other users' booking details
do $$
declare
  r record;
begin
  perform test.as_user('emp1');
  perform test.book('MGR', 15, '09:00', '10:00');
  perform test.as_user('emp2');
  select * into r from public.room_schedule(test.at(15, '00:00'), test.at(16, '00:00')) where room_id = test.room('MGR');
  assert r.status = 'pending' and r.title is null and r.booking_code is null and not r.is_mine, 'others see only busy slot';
  perform test.as_user('emp1');
  select * into r from public.room_schedule(test.at(15, '00:00'), test.at(16, '00:00')) where room_id = test.room('MGR');
  assert r.title = 'Rapat uji' and r.is_mine, 'organizer sees own details';
  perform test.as_user('approver');
  select * into r from public.room_schedule(test.at(15, '00:00'), test.at(16, '00:00')) where room_id = test.room('MGR');
  assert r.booking_code is not null, 'approver sees details';
  perform test.expect_error($q$select * from public.room_schedule(test.at(1, '00:00'), test.at(60, '00:00'))$q$, '^INVALID_TIME');
  perform test.as_postgres();
  perform test.pass('T17 room schedule privacy');
end $$;

-- T18 one approval covers room + requested items; super admins are notified of new requests
do $$
declare
  v uuid;
begin
  perform test.as_user('emp1');
  v := test.book('ANW', 20, '09:00', '10:00');
  perform test.as_postgres();
  assert exists (select 1 from public.notifications where user_id = test.u('super') and related_booking_id = v
                 and type = 'booking_pending'), 'super admin notified of new request';
  insert into public.booking_catering (booking_id, catering_type, quantity, serving_at)
  values (v, 'snack', 5, test.at(20, '09:00'));
  perform test.as_user('super');
  perform public.approve_booking(v);
  assert test.status(v) = 'confirmed', 'super admin approves';
  assert (select status from public.booking_catering where booking_id = v) = 'in_progress', 'requested item approved too';
  assert (select layout_status from public.bookings where id = v) = 'not_requested', 'unrequested items untouched';
  perform test.as_postgres();
  perform test.pass('T18 single approval covers items');
end $$;

-- T19 catering can be served at most twice, numbered in request order
do $$
declare
  v uuid;
begin
  perform test.as_user('emp1');
  v := (public.create_booking(
    p_room_id => test.room('PLTD'), p_title => 'Rapat konsumsi', p_participant_count => 10,
    p_start_at => test.at(21, '09:00'), p_end_at => test.at(21, '12:00'),
    p_catering => jsonb_build_array(
      jsonb_build_object('catering_type', 'snack', 'serving_at', test.at(21, '09:00')),
      jsonb_build_object('catering_type', 'snack', 'serving_at', test.at(21, '11:00'))))).id;
  perform test.as_postgres();
  assert (select array_agg(sequence order by serving_at) from public.booking_catering where booking_id = v) = '{1,2}',
    'two servings numbered 1 and 2';
  assert (select bool_and(quantity = 10) from public.booking_catering where booking_id = v), 'quantity defaults to participants';
  perform test.as_user('emp1');
  perform test.expect_error($q$select public.create_booking(
    p_room_id => test.room('PLTD'), p_title => 'x', p_participant_count => 10,
    p_start_at => test.at(22, '09:00'), p_end_at => test.at(22, '12:00'),
    p_catering => '[{"catering_type":"snack"},{"catering_type":"snack"},{"catering_type":"lunch"}]')$q$, '^VALIDATION');
  perform test.as_postgres();
  perform test.pass('T19 two catering servings');
end $$;

-- T20 push subscriptions: validated, owned by whoever saved them last, never readable by clients
do $$ begin
  perform test.as_user('emp1');
  perform test.expect_error($q$select public.save_push_subscription('http://insecure', 'k', 'a')$q$, '^VALIDATION');
  perform public.save_push_subscription('https://push.example/dev1', 'k', 'a');
  assert not exists (select 1 from public.push_subscriptions), 'clients cannot read subscriptions';
  perform test.as_user('emp2');
  perform public.delete_push_subscription('https://push.example/dev1'); -- not theirs: no effect
  perform test.as_postgres();
  assert (select user_id from public.push_subscriptions where endpoint = 'https://push.example/dev1') = test.u('emp1'),
    'other users cannot remove a device';
  perform test.as_user('emp2');
  perform public.save_push_subscription('https://push.example/dev1', 'k2', 'a2'); -- emp2 signs in on that device
  perform test.as_postgres();
  assert (select user_id from public.push_subscriptions where endpoint = 'https://push.example/dev1') = test.u('emp2'),
    'device moves to the signed-in user';
  -- Push is not configured here (no vault): creating a notification must still succeed.
  perform private.notify(test.u('emp2'), 't', 'b', 'test', null);
  execute 'set role anon';
  perform test.expect_error($q$select public.save_push_subscription('https://x', 'k', 'a')$q$, 'permission denied');
  perform test.as_postgres();
  perform test.pass('T20 push subscriptions');
end $$;

-- T21 usage report: super admin reads every booking, an employee only their own
do $$ begin
  perform test.as_user('super');
  assert (select count(distinct organizer_id) from public.bookings) > 1, 'super admin sees all organizers';
  perform test.as_user('emp2');
  assert not exists (select 1 from public.bookings where organizer_id <> test.u('emp2')), 'employee sees only own';
  perform test.as_postgres();
  perform test.pass('T21 usage report access');
end $$;

-- T22 QR attendance: public form only for approved meetings, from 15 minutes before the start until 24 hours after
do $$
declare
  v uuid;
  t text;
  i record;
begin
  perform test.as_user('emp1');
  v := test.book('ANW', 25, '09:00', '10:00');
  perform test.as_postgres();
  t := (select attendance_token from public.bookings where id = v);
  assert length(t) = 32, 'random token per booking';

  execute 'set role anon';
  select * into i from public.attendance_info(t);
  assert i.state = 'unavailable', 'pending meeting has no usable QR';
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'device-aaaaaaaaaaaa', 'A', 'B', 'C')$q$, t), '^NOT_FOUND');
  perform test.as_postgres();

  perform test.as_user('super');
  perform public.approve_booking(v);
  perform test.as_postgres();
  -- Move the meeting so it starts in 10 minutes (form open).
  update public.bookings set setup_start_at = now() - interval '5 minutes', start_at = now() + interval '10 minutes',
    end_at = now() + interval '70 minutes', setup_end_at = now() + interval '70 minutes' where id = v;

  execute 'set role anon';
  select * into i from public.attendance_info(t);
  assert i.state = 'open' and i.title = 'Rapat uji' and i.room_name is not null, 'open window shows meeting';
  assert (select count(*) from public.attendance_info('salah')) = 0, 'unknown code reveals nothing';
  perform public.submit_attendance(t, 'device-rina-000001', '  Rina Vendor ', 'Manajer', 'PT Mitra');
  perform public.submit_attendance(t, 'device-budi-000002', 'Budi', 'Staf', 'PLN IP');
  -- One phone, one attendance: the same device cannot sign in someone else.
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'device-rina-000001', 'Andi', 'Staf', 'PT Lain')$q$, t),
    '^DEVICE_USED');
  perform test.expect_error(format($q$select public.submit_attendance(%L, '', 'Andi', 'Staf', 'PT Lain')$q$, t), '^VALIDATION');
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'x', 'Andi', 'Staf', 'PT Lain')$q$, t), '^VALIDATION');
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'device-other-00003', 'rina vendor', 'x', 'pt mitra')$q$, t), '^DUPLICATE');
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'device-other-00003', 'X', '', 'Y')$q$, t), '^VALIDATION');
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'device-other-00003', repeat('x', 101), 'a', 'b')$q$, t), '^VALIDATION');
  perform test.expect_error($q$select public.submit_attendance('salah', 'device-other-00003', 'A', 'B', 'C')$q$, '^NOT_FOUND');
  assert not exists (select 1 from public.booking_attendees), 'anon cannot read the list';
  perform test.as_postgres();

  assert (select participant_name from public.booking_attendees where booking_id = v and company = 'PT Mitra') = 'Rina Vendor',
    'input trimmed';
  perform test.as_user('emp1');
  assert (select count(*) from public.booking_attendees where booking_id = v) = 2, 'organizer sees the list';
  perform test.as_user('emp2');
  assert (select count(*) from public.booking_attendees where booking_id = v) = 0, 'other employees do not';
  perform test.as_user('super');
  assert (select count(*) from public.booking_attendees where booking_id = v) = 2, 'admin sees the list';
  perform test.as_postgres();

  -- Before and after the window.
  update public.bookings set start_at = now() + interval '20 minutes', setup_start_at = now() + interval '20 minutes' where id = v;
  execute 'set role anon';
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'device-late-000004', 'Telat', 'a', 'b')$q$, t), '^NOT_YET');
  perform test.as_postgres();
  update public.bookings set start_at = now() - interval '25 hours', setup_start_at = now() - interval '25 hours' where id = v;
  execute 'set role anon';
  perform test.expect_error(format($q$select public.submit_attendance(%L, 'device-late-000004', 'Telat', 'a', 'b')$q$, t), '^CLOSED');
  perform test.as_postgres();
  perform test.pass('T22 QR attendance');
end $$;
