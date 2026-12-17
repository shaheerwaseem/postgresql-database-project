SET search_path TO ticket, public;
ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM booking WHERE customer_id=42;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM seat_status_history WHERE performance_id=1 ORDER BY changed_at;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM booking WHERE status='HELD' AND booking_time<CURRENT_TIMESTAMP;
CREATE INDEX booking_customer_idx ON booking(customer_id);
CREATE INDEX history_performance_time_idx ON seat_status_history(performance_id,changed_at);
CREATE INDEX booking_held_time_idx ON booking(booking_time) WHERE status='HELD';
CREATE INDEX customer_lower_email_idx ON customer(lower(email));
ANALYZE;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM booking WHERE customer_id=42;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM seat_status_history WHERE performance_id=1 ORDER BY changed_at;
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM booking WHERE status='HELD' AND booking_time<CURRENT_TIMESTAMP;
-- A sequential scan may be cheaper when most rows qualify.
EXPLAIN (ANALYZE, BUFFERS) SELECT * FROM booking WHERE customer_id>0;
RESET search_path;
