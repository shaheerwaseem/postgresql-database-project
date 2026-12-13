-- Run as database owner on the seeded benchmark database.
-- Insert historical block/release pairs before the original initial history.
BEGIN;
LOCK TABLE ticket.seat_status_history IN ACCESS EXCLUSIVE MODE;
CREATE TEMP TABLE benchmark_seats ON COMMIT DROP AS
SELECT performance_id,seat_id,min(changed_at) AS first_at
FROM ticket.seat_status_history
GROUP BY performance_id,seat_id
ORDER BY performance_id,seat_id LIMIT 15000;
DO $check$
BEGIN
 IF (SELECT count(*) FROM benchmark_seats) <> 15000 THEN
 RAISE EXCEPTION 'Expected at least 15000 seeded seat histories';
 END IF;
END;
$check$;
-- Preserve current seat state: each historical pair ends AVAILABLE.
-- Disable user triggers only for this offline historical import.
ALTER TABLE ticket.seat_status_history DISABLE TRIGGER USER;
INSERT INTO ticket.seat_status_history
(performance_id,seat_id,booking_id,old_status,new_status,changed_at)
SELECT s.performance_id,s.seat_id,NULL,
 CASE WHEN n%2=1 THEN 'AVAILABLE' ELSE 'BLOCKED' END,
 CASE WHEN n%2=1 THEN 'BLOCKED' ELSE 'AVAILABLE' END,
 s.first_at + n * interval '1 second'
FROM benchmark_seats s CROSS JOIN generate_series(1,20) n
WHERE NOT EXISTS (
 SELECT 1 FROM ticket.seat_status_history h
 WHERE h.performance_id=s.performance_id AND h.seat_id=s.seat_id
 AND h.changed_at=s.first_at+n*interval '1 second'
 AND h.booking_id IS NULL
);
ALTER TABLE ticket.seat_status_history ENABLE TRIGGER USER;
DO $verify$
BEGIN
 IF (SELECT count(*) FROM ticket.seat_status_history h JOIN benchmark_seats s USING(performance_id,seat_id)
 WHERE h.changed_at BETWEEN s.first_at+interval '1 second' AND s.first_at+interval '20 seconds'
 AND h.booking_id IS NULL) <> 300000 THEN
 RAISE EXCEPTION 'Benchmark history count mismatch';
 END IF;
 IF EXISTS (SELECT 1 FROM ticket.seat_status ss JOIN LATERAL
 (SELECT new_status FROM ticket.seat_status_history h WHERE h.performance_id=ss.performance_id AND h.seat_id=ss.seat_id ORDER BY changed_at DESC,history_id DESC LIMIT 1) h ON true
 WHERE ss.status<>h.new_status) THEN RAISE EXCEPTION 'Latest history does not match current state'; END IF;
END;
$verify$;
COMMIT;
ANALYZE ticket.seat_status_history;
SELECT count(*) AS history_rows FROM ticket.seat_status_history;
