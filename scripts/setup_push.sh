#!/usr/bin/env bash
# One-time production setup for phone notifications (Web Push). Safe to re-run.
#   1. migration 20261023000005_web_push (push_subscriptions + notifications trigger)
#   2. Edge Function secrets (VAPID keys, webhook secret) from env/push.secret.env
#   3. deploy send-push (called by the trigger with a shared secret, so no user JWT)
#   4. Vault entries the trigger reads: project URL and the same webhook secret
# Usage (repo root): bash scripts/setup_push.sh
set -euo pipefail
cd "$(dirname "$0")/.."

SB="npx --yes supabase@2.121.0"
ENV_FILE=env/push.secret.env
REF=$(cat supabase/.temp/project-ref)
SECRET=$(grep '^PUSH_WEBHOOK_SECRET=' "$ENV_FILE" | cut -d= -f2-)
[ -n "$REF" ] && [ -n "$SECRET" ] || { echo "Missing project ref or $ENV_FILE"; exit 1; }

echo "== 1/4 database migration"
$SB db push --linked --yes

echo "== 2/4 function secrets"
$SB secrets set --env-file "$ENV_FILE"

echo "== 3/4 deploy send-push"
$SB functions deploy send-push --no-verify-jwt --use-api

echo "== 4/4 vault entries for the trigger"
# Via a file: on Windows npx drops multi-line arguments. The file holds the secret, so it is removed on exit.
SQL_FILE=env/push_vault.secret.sql
trap 'rm -f "$SQL_FILE"' EXIT
cat > "$SQL_FILE" <<SQL
do \$\$
declare v_id uuid;
begin
  select id into v_id from vault.secrets where name = 'spark_project_url';
  if v_id is null then perform vault.create_secret('https://$REF.supabase.co', 'spark_project_url');
  else perform vault.update_secret(v_id, 'https://$REF.supabase.co'); end if;
  select id into v_id from vault.secrets where name = 'spark_push_secret';
  if v_id is null then perform vault.create_secret('$SECRET', 'spark_push_secret');
  else perform vault.update_secret(v_id, '$SECRET'); end if;
end \$\$;
select name from vault.secrets where name like 'spark_%' order by name;
SQL
$SB db query --linked -f "$SQL_FILE"

echo "== done: phone notifications are wired up"
