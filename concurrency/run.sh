#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
db="${1:-cmpe351_build_test}"
p(){ psql -X -v ON_ERROR_STOP=1 -d "$db" "$@"; }
p -f setup.sql
trap 'p -c "DROP SCHEMA IF EXISTS concurrency_demo CASCADE"' EXIT
p -f g2_1_session_a.sql & a=$!
sleep 1
p -f g2_1_session_b.sql
wait "$a"
test "$(p -Atc 'SELECT remaining FROM concurrency_demo.seats WHERE id=1')" = 9
echo "PASS: lost update reproduced (9 instead of 8)"
p -c 'UPDATE concurrency_demo.seats SET remaining=10'
p -c 'BEGIN; UPDATE concurrency_demo.seats SET remaining=remaining-1 WHERE id=1; SELECT pg_sleep(3); COMMIT;' & a=$!
sleep 1
p -c 'UPDATE concurrency_demo.seats SET remaining=remaining-1 WHERE id=1'
wait "$a"
test "$(p -Atc 'SELECT remaining FROM concurrency_demo.seats WHERE id=1')" = 8
echo "PASS: atomic update prevents lost update"
set +e
p -f g2_2_session_a.sql > /tmp/ticket-deadlock-a.log 2>&1 & a=$!
sleep 1
p -f g2_2_session_b.sql > /tmp/ticket-deadlock-b.log 2>&1
bstatus=$?
wait "$a"; astatus=$?
set -e
cat /tmp/ticket-deadlock-{a,b}.log
test "$((astatus+bstatus))" -ne 0
grep -qi 'deadlock detected' /tmp/ticket-deadlock-{a,b}.log
echo "PASS: deadlock reproduced"
p -c 'BEGIN; SELECT id FROM concurrency_demo.seats ORDER BY id FOR UPDATE; SELECT pg_sleep(3); COMMIT;' & a=$!
sleep 1
p -c 'BEGIN; SELECT id FROM concurrency_demo.seats ORDER BY id FOR UPDATE; COMMIT;'
wait "$a"
echo "PASS: consistent lock order"
for isolation in 'READ COMMITTED' 'SERIALIZABLE'; do
 p -c 'TRUNCATE concurrency_demo.redemption'
 set +e
 p -v isolation="$isolation" -f g2_3_session_a.sql > /tmp/ticket-skew-a.log 2>&1 & a=$!
 sleep 1
 p -v isolation="$isolation" -f g2_3_session_b.sql > /tmp/ticket-skew-b.log 2>&1
 bstatus=$?
 wait "$a"; astatus=$?
 set -e
 cat /tmp/ticket-skew-{a,b}.log
 count=$(p -Atc 'SELECT count(*) FROM concurrency_demo.redemption')
 if [[ "$isolation" == 'READ COMMITTED' ]]; then
  test "$count" = 2
  echo "PASS: write skew reproduced"
 else
  test "$count" = 1
  test "$((astatus+bstatus))" -ne 0
  grep -qi 'could not serialize' /tmp/ticket-skew-{a,b}.log
  echo "PASS: serializable prevents write skew"
 fi
done
