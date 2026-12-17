BEGIN;
UPDATE concurrency_demo.seats SET remaining=remaining WHERE id=1;
SELECT pg_sleep(3);
UPDATE concurrency_demo.seats SET remaining=remaining WHERE id=2;
COMMIT;
