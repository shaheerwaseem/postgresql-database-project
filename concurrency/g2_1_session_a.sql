BEGIN;
SELECT remaining AS old_remaining FROM concurrency_demo.seats WHERE id=1 \gset
SELECT pg_sleep(3);
UPDATE concurrency_demo.seats SET remaining=:old_remaining-1 WHERE id=1;
COMMIT;
