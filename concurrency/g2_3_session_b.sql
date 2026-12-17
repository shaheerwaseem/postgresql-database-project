BEGIN ISOLATION LEVEL :isolation;
SELECT count(*) AS used FROM concurrency_demo.redemption \gset
INSERT INTO concurrency_demo.redemption SELECT 2 WHERE :used=0;
COMMIT;
