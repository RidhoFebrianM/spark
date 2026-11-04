-- Phone notifications for the installed web app (client request 2026-10-23): every in-app notification
-- (new request for admins, approved/rejected/cancelled for the organizer, ...) is also sent as a
-- Web Push to each device the recipient enabled, via the `send-push` Edge Function.
--
-- Wiring: notifications insert -> trigger -> pg_net POST to send-push. The function URL and the shared
-- secret live in Vault (`spark_project_url`, `spark_push_secret`); until both exist the trigger does nothing.

create table public.push_subscriptions (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles (id) on delete cascade,
  endpoint text not null unique,
  p256dh text not null,
  auth text not null,
  created_at timestamptz not null default now()
);
create index push_subscriptions_user_idx on public.push_subscriptions (user_id);
-- No client policies: only the RPCs below and the service role touch this table.
alter table public.push_subscriptions enable row level security;

-- A device belongs to whoever is signed in on it now, so re-saving moves the endpoint to the caller.
create function public.save_push_subscription(p_endpoint text, p_p256dh text, p_auth text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := private.require_user();
begin
  if coalesce(p_endpoint, '') !~ '^https://' or coalesce(p_p256dh, '') = '' or coalesce(p_auth, '') = '' then
    raise exception 'VALIDATION: Data notifikasi perangkat tidak valid.' using errcode = '22023';
  end if;
  insert into public.push_subscriptions (user_id, endpoint, p256dh, auth)
  values (v_uid, p_endpoint, p_p256dh, p_auth)
  on conflict (endpoint) do update
    set user_id = excluded.user_id, p256dh = excluded.p256dh, auth = excluded.auth, created_at = now();
end $$;

create function public.delete_push_subscription(p_endpoint text) returns void
language sql security definer set search_path = '' as $$
  delete from public.push_subscriptions where endpoint = p_endpoint and user_id = (select auth.uid());
$$;

revoke execute on function public.save_push_subscription(text, text, text), public.delete_push_subscription(text)
  from public, anon;
grant execute on function public.save_push_subscription(text, text, text), public.delete_push_subscription(text)
  to authenticated;

create extension if not exists pg_net with schema extensions;

create function private.push_notification() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  v_url text;
  v_secret text;
begin
  if not exists (select 1 from public.push_subscriptions where user_id = new.user_id) then
    return new;
  end if;
  select decrypted_secret into v_url from vault.decrypted_secrets where name = 'spark_project_url';
  select decrypted_secret into v_secret from vault.decrypted_secrets where name = 'spark_push_secret';
  if v_url is null or v_secret is null then
    return new; -- push not configured yet
  end if;
  perform net.http_post(
    url := v_url || '/functions/v1/send-push',
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-push-secret', v_secret),
    body := jsonb_build_object('notification_id', new.id));
  return new;
exception when others then
  -- A push problem must never block the booking action that created the notification.
  return new;
end $$;

create trigger notifications_push after insert on public.notifications
  for each row execute function private.push_notification();
