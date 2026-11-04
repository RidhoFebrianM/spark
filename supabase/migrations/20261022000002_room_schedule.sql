-- Day/range schedule for the timeline view (PRD 4.3, 8.4). Shows every slot-holding booking and closure,
-- but booking title/code only to the organizer, approvers and facility admins.
create function public.room_schedule(p_from timestamptz, p_to timestamptz)
returns table (
  room_id uuid, booking_id uuid, start_at timestamptz, end_at timestamptz,
  status text, title text, booking_code text, is_mine boolean)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
  v_staff boolean := private.has_role('approver') or private.has_role('facility_admin');
begin
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > interval '31 days' then
    raise exception 'INVALID_TIME: Rentang jadwal tidak valid (maksimal 31 hari).' using errcode = '22023';
  end if;
  return query
  select b.room_id, b.id, b.start_at, b.end_at,
         case when b.status = 'pending_approval' then 'pending' else 'booked' end,
         case when b.organizer_id = v_uid or v_staff then b.title end,
         case when b.organizer_id = v_uid or v_staff then b.booking_code end,
         b.organizer_id = v_uid
  from public.bookings b
  where b.start_at < p_to and b.end_at > p_from
    and (b.status in ('confirmed', 'completed', 'no_show')
         or (b.status = 'pending_approval' and b.expires_at > now()))
  union all
  select c.room_id, null, c.start_at, c.end_at, 'maintenance', c.reason, null, false
  from public.room_closures c
  where c.start_at < p_to and c.end_at > p_from
  order by 3;
end $$;

revoke execute on function public.room_schedule(timestamptz, timestamptz) from public, anon;
grant execute on function public.room_schedule(timestamptz, timestamptz) to authenticated;
