BEGIN ISOLATION LEVEL :isolation;
SELECT count(*) AS used FROM concurrency_demo.redemption \gset
SELECT pg_sleep(3);
INSERT INTO concurrency_demo.redemption SELECT 1 WHERE :used=0;
COMMIT;
