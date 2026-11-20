-- Status sweep (cron job). Runs after 01–03 (reuses their test.* helpers and users).
\set ON_ERROR_STOP on
\set QUIET on

-- S01 expired requests are cancelled; finished bookings become 'completed'; rooms keep the 24 h attendance window
do $$
declare
  room_old uuid; room_recent uuid; room_pending uuid; car_old uuid; trip_old uuid;
begin
  update public.vehicles set is_active = true where id = test.car(); -- V01 leaves it inactive
  perform test.as_user('emp1');
  room_old := test.book('PLTD', 20, '13:00', '14:00');
  room_recent := test.book('PLTD', 21, '13:00', '14:00');
  room_pending := test.book('PLTD', 22, '13:00', '14:00');
  car_old := test.trip(20, '08:00', 20, '17:00');
  trip_old := test.dinas(jsonb_build_array(jsonb_build_object('profile_id', test.u('emp1'))), 20);
  perform test.as_user('super');
  perform public.approve_booking(room_old);
  perform public.approve_booking(room_recent);
  perform public.approve_vehicle_booking(car_old);
  perform public.approve_official_trip(trip_old);
  perform test.as_postgres();

  update public.bookings set start_at = now() - interval '30 days 2 hours', end_at = now() - interval '30 days 1 hour',
    setup_start_at = now() - interval '30 days 2 hours', setup_end_at = now() - interval '30 days 1 hour' where id = room_old;
  update public.bookings set start_at = now() - interval '3 hours', end_at = now() - interval '2 hours',
    setup_start_at = now() - interval '3 hours', setup_end_at = now() - interval '2 hours' where id = room_recent;
  update public.bookings set expires_at = now() - interval '1 minute' where id = room_pending;
  update public.vehicle_bookings set start_at = now() - interval '200 days 9 hours',
    end_at = now() - interval '200 days 1 hour' where id = car_old;
  update public.official_trips set start_at = now() - interval '3 days', end_at = now() - interval '1 hour'
   where id = trip_old;

  perform private.sweep_statuses();

  assert (select status from public.bookings where id = room_old) = 'completed', 'old room booking completed';
  assert (select status from public.bookings where id = room_recent) = 'confirmed', 'attendance window kept open';
  assert (select status from public.bookings where id = room_pending) = 'cancelled', 'expired request cancelled';
  assert exists (select 1 from public.notifications where related_booking_id = room_pending and type = 'booking_expired'),
    'organizer told of expiry';
  assert (select status from public.vehicle_bookings where id = car_old) = 'completed', 'car booking completed';
  assert (select status from public.official_trips where id = trip_old) = 'completed', 'trip completed';
  assert exists (select 1 from cron.job where jobname = 'spark-sweep-statuses'), 'cron job scheduled';
  perform test.pass('S01 status sweep');
end $$;
