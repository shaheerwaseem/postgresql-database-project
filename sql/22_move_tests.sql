-- Test BR7 on a disposable booking; no persisted changes.
BEGIN;
SET LOCAL search_path TO ticket,pg_temp;
DO $move_test$
DECLARE
 src_seats integer[];
 dst_seats integer[];
 b_id integer;
 src_price numeric;
 src_performance integer:=41;
 dst_performance integer:=81;
BEGIN
 IF (SELECT event_id FROM performance WHERE performance_id=src_performance)
    IS DISTINCT FROM (SELECT event_id FROM performance WHERE performance_id=dst_performance) THEN
  RAISE EXCEPTION 'Test fixture does not use same-event performances';
 END IF;
 SELECT (array_agg(ss.seat_id ORDER BY ss.seat_id))[1:2] INTO src_seats
 FROM seat_status ss JOIN seat s USING(seat_id) JOIN section sec USING(section_id)
 WHERE ss.performance_id=src_performance AND ss.status='AVAILABLE' AND sec.category_id=1;
 SELECT (array_agg(ss.seat_id ORDER BY ss.seat_id))[1:2] INTO dst_seats
 FROM seat_status ss JOIN seat s USING(seat_id) JOIN section sec USING(section_id)
 WHERE ss.performance_id=dst_performance AND ss.status='AVAILABLE' AND sec.category_id=1;
 IF cardinality(src_seats)<>2 OR cardinality(dst_seats)<>2 THEN
  RAISE EXCEPTION 'Need two available matching-category seats in fixture';
 END IF;

 INSERT INTO booking(customer_id,performance_id,sales_channel)
 VALUES(1,src_performance,'ONLINE') RETURNING booking_id INTO b_id;
 CALL hold_seats(b_id,src_seats);
 CALL confirm_booking(b_id);
 SELECT SUM(ticket_price) INTO src_price FROM booking_line WHERE booking_id=b_id;

 -- Deliberate failure after the first new seat is provisionally sold.
 BEGIN
  CALL move_booking(b_id,dst_performance,ARRAY[dst_seats[1],999999]);
  RAISE EXCEPTION 'Invalid move unexpectedly succeeded' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN
  RAISE NOTICE 'PASS move rejects nonexistent second destination seat';
 END;
 IF (SELECT performance_id FROM booking WHERE booking_id=b_id)<>src_performance
    OR EXISTS(SELECT 1 FROM seat_status WHERE performance_id=dst_performance
              AND seat_id=dst_seats[1] AND status<>'AVAILABLE')
    OR (SELECT COUNT(*) FROM seat_status WHERE performance_id=src_performance
        AND seat_id=ANY(src_seats) AND status='SOLD' AND booking_id=b_id)<>2 THEN
  RAISE EXCEPTION 'Failed move left partially changed inventory';
 END IF;
 RAISE NOTICE 'PASS failed move rolls back both performances';

 -- Valid all-or-nothing move across two performances of the same event.
 CALL move_booking(b_id,dst_performance,dst_seats);
 IF (SELECT performance_id FROM booking WHERE booking_id=b_id)<>dst_performance
    OR (SELECT COUNT(*) FROM seat_status WHERE performance_id=src_performance
        AND seat_id=ANY(src_seats) AND status='AVAILABLE')<>2
    OR (SELECT COUNT(*) FROM seat_status WHERE performance_id=dst_performance
        AND seat_id=ANY(dst_seats) AND status='SOLD' AND booking_id=b_id)<>2
    OR (SELECT SUM(ticket_price) FROM booking_line WHERE booking_id=b_id)<>src_price THEN
  RAISE EXCEPTION 'Successful move failed integrity or price snapshot checks';
 END IF;
 RAISE NOTICE 'PASS same-event booking move retains prices and releases old seats';
END;
$move_test$;
ROLLBACK;
