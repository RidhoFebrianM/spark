#!/usr/bin/env bash
# Applies migrations + dev seed to a throwaway PostgreSQL 16 container and runs the DB test suite.
# Usage: bash supabase/tests/run.sh      (KEEP=1 to leave the container running for inspection)
set -euo pipefail
cd "$(dirname "$0")/.."
export C=spark-pg-test

docker rm -f "$C" >/dev/null 2>&1 || true
docker run -d --name "$C" -e POSTGRES_PASSWORD=postgres postgres:16-alpine >/dev/null
[ "${KEEP:-0}" = 1 ] || trap 'docker rm -f "$C" >/dev/null 2>&1' EXIT

psql() { docker exec -i "$C" psql -U postgres -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
# The image restarts once after init; wait until the final server accepts queries.
for _ in $(seq 60); do
  docker exec "$C" sh -c 'test -f /var/lib/postgresql/data/postmaster.pid && pg_isready -U postgres -h 127.0.0.1 -q' && break
  sleep 1
done

# Stand-in pg_net extension (web push migration): same entry point, sends nothing.
docker exec -i "$C" sh -c 'd=$(pg_config --sharedir)/extension; cat > "$d/pg_net.control" && cat > "$d/pg_net--0.0.sql" <<SQL
create schema if not exists net;
create function net.http_post(url text, body jsonb default '"'{}'"', params jsonb default '"'{}'"',
  headers jsonb default '"'{}'"', timeout_milliseconds int default 5000) returns bigint language sql as '"'select 0::bigint'"';
SQL' <<'CONTROL'
default_version = '0.0'
relocatable = false
CONTROL

# Stand-in pg_cron (status sweep migration): records jobs in cron.job, never runs them.
docker exec -i "$C" sh -c 'd=$(pg_config --sharedir)/extension; cat > "$d/pg_cron.control" && cat > "$d/pg_cron--0.0.sql" <<SQL
create schema cron;
create table cron.job (jobid bigserial primary key, jobname text unique, schedule text, command text);
create function cron.schedule(job_name text, schedule text, command text) returns bigint language sql as
  '"'insert into cron.job (jobname, schedule, command) values (job_name, schedule, command)
   on conflict (jobname) do update set schedule = excluded.schedule, command = excluded.command returning jobid'"';
SQL' <<'CONTROL'
default_version = '0.0'
relocatable = false
CONTROL

psql < tests/00_supabase_stub.sql
for f in migrations/*.sql; do echo "migrate $f"; psql < "$f"; done
psql < seed.sql
cat tests/01_booking_rules_test.sql tests/02_vehicle_rules_test.sql tests/03_official_trip_rules_test.sql tests/04_status_sweep_test.sql | psql 2>&1 | sed -n -e 's/^.*NOTICE:  //p' -e '/ERROR\|CONTEXT/p'
bash tests/concurrency_test.sh
echo "ALL DB TESTS PASSED"
