-- Benchmark-only history, isolated from operational history.
CREATE TABLE IF NOT EXISTS ticket.history_benchmark (LIKE ticket.seat_status_history INCLUDING DEFAULTS);
TRUNCATE ticket.history_benchmark;
INSERT INTO ticket.history_benchmark(history_id,performance_id,seat_id,booking_id,old_status,new_status,changed_at)
SELECT n, h.performance_id,h.seat_id,h.booking_id,h.old_status,h.new_status,h.changed_at
FROM generate_series(1,300000) n
JOIN (SELECT *,row_number() OVER (ORDER BY history_id) AS rn FROM ticket.seat_status_history LIMIT 1000) h
ON h.rn=1+(n-1)%1000;
ANALYZE ticket.history_benchmark;
