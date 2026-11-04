-- Car booking rules. Runs after 01_booking_rules_test.sql (reuses its test.* helpers and users).
\set ON_ERROR_STOP on
\set QUIET on

insert into public.vehicles (name, plate_number, seat_capacity) values ('Innova Uji', 'B 1 UJI', 6);

create function test.car() returns uuid language sql stable as $$
  select id from public.vehicles where plate_number = 'B 1 UJI'
$$;

create function test.trip(p_days int, p_start time, p_end_days int, p_end time, p_n int default 3)
returns uuid language sql as $$
  select id from public.create_vehicle_booking(
    p_vehicle_id => test.car(), p_purpose => 'Kunjungan uji', p_destination => 'Kantor Pusat',
    p_start_at => test.at(p_days, p_start), p_end_at => test.at(p_end_days, p_end), p_passenger_count => p_n)
$$;

-- V01 validation, multi-day trip, approval flow, conflicts, cancel, RLS
do $$
declare
  a uuid;
  c uuid;
  b public.vehicle_bookings;
begin
  perform test.as_user('emp1');
  perform test.expect_error($q$select test.trip(3, '09:00', 3, '08:00')$q$, '^INVALID_TIME');
  perform test.expect_error($q$select test.trip(-1, '09:00', 1, '08:00')$q$, '^TOO_SOON');
  perform test.expect_error($q$select test.trip(90, '09:00', 91, '08:00')$q$, '^TOO_FAR');
  perform test.expect_error($q$select test.trip(3, '09:00', 3, '12:00', 7)$q$, '^CAPACITY');

  a := test.trip(3, '09:00', 4, '17:00'); -- two-day trip
  select * into b from public.vehicle_bookings where id = a;
  assert b.status = 'pending_approval', 'pending until approved';
  assert b.booking_code ~ '^MBL-\d{8}-\d{5}$', 'code format: ' || b.booking_code;

  -- Pending holds the car; touching ranges are fine.
  perform test.as_user('emp2');
  perform test.expect_error($q$select test.trip(4, '08:00', 4, '10:00')$q$, '^CONFLICT');
  c := test.trip(4, '17:00', 4, '19:00');
  assert (select count(*) from public.vehicle_bookings where id = a) = 0, 'emp2 cannot read emp1 trip';
  assert (select status from public.vehicle_availability(test.at(3, '10:00'), test.at(3, '11:00'))
          where vehicle_id = test.car()) = 'pending', 'availability shows pending';
  perform test.expect_error(format('select public.approve_vehicle_booking(%L)', a), '^FORBIDDEN');
  perform test.expect_error('insert into public.vehicles (name, plate_number, seat_capacity) values (''x'', ''y'', 1)',
                            'row-level security|permission denied');

  perform test.as_user('super');
  perform test.expect_error(format('select public.reject_vehicle_booking(%L, %L)', c, ' '), '^VALIDATION');
  perform public.approve_vehicle_booking(a);
  perform public.reject_vehicle_booking(c, 'Mobil dipakai direksi');
  assert (select status from public.vehicle_availability(test.at(3, '10:00'), test.at(3, '11:00'))
          where vehicle_id = test.car()) = 'booked', 'availability shows booked';
  assert exists (select 1 from public.notifications where user_id = test.u('super') and type = 'vehicle_pending'),
    'admin notified of new request';

  perform test.as_user('emp2');
  perform test.expect_error(format('select public.cancel_vehicle_booking(%L)', a), '^NOT_FOUND');
  perform test.as_user('emp1');
  perform public.cancel_vehicle_booking(a);
  assert (select status from public.vehicle_availability(test.at(3, '10:00'), test.at(3, '11:00'))
          where vehicle_id = test.car()) = 'available', 'cancel frees the car';
  perform test.expect_error(format('select public.cancel_vehicle_booking(%L)', a), '^INVALID_STATUS');

  -- Inactive cars cannot be booked and are hidden from availability.
  perform test.as_postgres();
  update public.vehicles set is_active = false where id = test.car();
  perform test.as_user('emp1');
  perform test.expect_error($q$select test.trip(5, '09:00', 5, '12:00')$q$, '^VEHICLE_INACTIVE');
  assert not exists (select 1 from public.vehicle_availability(test.at(5, '09:00'), test.at(5, '12:00'))),
    'inactive car hidden';
  perform test.as_postgres();
  perform test.pass('V01 car booking rules');
end $$;
