-- Every 5 minutes: expire unanswered requests on time (before, only when someone else wrote) and mark
-- finished bookings 'completed' so history shows "Selesai" instead of an approval that never ends.
create extension if not exists pg_cron with schema pg_catalog;

create function private.sweep_statuses() returns void
language plpgsql security definer set search_path = '' as $$
begin
  perform private.expire_pending_bookings();
  perform private.expire_pending_vehicle_bookings();
  perform private.expire_pending_official_trips();
  -- Rooms wait out the QR attendance window (24 h after start), which only accepts 'confirmed'.
  update public.bookings set status = 'completed'
   where status = 'confirmed' and greatest(end_at, start_at + interval '24 hours') <= now();
  update public.vehicle_bookings set status = 'completed' where status = 'confirmed' and end_at <= now();
  update public.official_trips set status = 'completed' where status = 'confirmed' and end_at <= now();
end $$;
revoke execute on function private.sweep_statuses() from public;

select cron.schedule('spark-sweep-statuses', '*/5 * * * *', 'select private.sweep_statuses()');
