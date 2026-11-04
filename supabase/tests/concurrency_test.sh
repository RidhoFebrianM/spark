#!/usr/bin/env bash
# AC-12: parallel sessions booking conflicting resources -> exactly one wins.
# Expects the container from run.sh with migrations + test helpers loaded.
set -uo pipefail
C=${C:-spark-pg-test}

session() { # user room start end
  docker exec -i "$C" psql -U postgres -v ON_ERROR_STOP=1 -qtA >/dev/null 2>&1 <<SQL
begin;
set local role authenticated;
select set_config('request.jwt.claim.sub', test.u('$1')::text, true);
select test.book('$2', 13, '$3', '$4', 5);
select pg_sleep(1);  -- hold the transaction open so the others really overlap
commit;
SQL
}

race() { # label expected_wins "user room start end" ...
  local label=$1 expected=$2; shift 2
  local dir; dir=$(mktemp -d)
  local i=0
  for args in "$@"; do
    i=$((i + 1))
    ( session $args && touch "$dir/ok.$i" ) &
  done
  wait
  local wins; wins=$(ls "$dir" | wc -l)
  rm -rf "$dir"
  if [ "$wins" -ne "$expected" ]; then
    echo "FAIL $label: $wins sessions succeeded, expected $expected"; exit 1
  fi
  echo "PASS $label ($i parallel sessions, $wins succeeded)"
}

race "10 users, same room, same slot" 1 \
  "emp1 ANW 09:00 10:00" "emp2 ANW 09:00 10:00" "emp1 ANW 09:15 10:15" "emp2 ANW 09:30 10:30" \
  "emp1 ANW 08:30 09:30" "emp2 ANW 09:00 10:00" "emp1 ANW 09:45 10:45" "emp2 ANW 08:45 09:45" \
  "emp1 ANW 09:00 11:00" "emp2 ANW 09:10 09:50"
race "UBP Full vs UBP A" 1 "emp1 UBP 13:00 14:00" "emp2 UBP-A 13:00 14:00"
race "UBP A vs UBP B (children exclusive by default)" 1 "emp1 UBP-A 15:00 16:00" "emp2 UBP-B 15:00 16:00"

n=$(docker exec -i "$C" psql -U postgres -qtA -c \
  "select count(*) from public.booking_slots s1 join public.booking_slots s2
     on s1.resource_id = s2.resource_id and s1.id < s2.id and s1.period && s2.period")
[ "$n" -eq 0 ] || { echo "FAIL: $n overlapping slot pairs in database"; exit 1; }
echo "PASS no overlapping slots in database"
