BEGIN;
SET LOCAL search_path TO ticket, pg_temp;
DO $test$
DECLARE bid integer; pid integer; sid integer; before_count integer;
BEGIN
    SELECT performance_id,seat_id INTO STRICT pid,sid FROM seat_status WHERE status='AVAILABLE' LIMIT 1;
    SELECT seats_remaining INTO before_count FROM performance WHERE performance_id=pid;
    INSERT INTO booking(customer_id,performance_id,sales_channel) VALUES(1,pid,'ONLINE') RETURNING booking_id INTO bid;
    BEGIN
        CALL hold_seats(bid,ARRAY[sid,sid]);
        RAISE EXCEPTION 'Unexpected success' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN
        RAISE NOTICE 'PASS duplicate hold rejected';
    END;
    IF EXISTS(SELECT 1 FROM booking_line WHERE booking_id=bid) THEN RAISE EXCEPTION 'Partial hold survived'; END IF;
    CALL hold_seats(bid,ARRAY[sid]);
    CALL confirm_booking(bid);
    IF NOT EXISTS(SELECT 1 FROM seat_status WHERE performance_id=pid AND seat_id=sid AND status='SOLD' AND booking_id=bid)
       OR (SELECT seats_remaining FROM performance WHERE performance_id=pid)<>before_count-1 THEN
        RAISE EXCEPTION 'Confirmation inconsistent';
    END IF;
    RAISE NOTICE 'PASS hold and confirm';
    BEGIN
        INSERT INTO payment(booking_id,amount,payment_method) VALUES(bid,999999,'CARD');
        RAISE EXCEPTION 'Unexpected success' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS overpayment rejected'; END;
    BEGIN
        INSERT INTO refund(booking_id,amount,reason) VALUES(bid,1,'test');
        RAISE EXCEPTION 'Unexpected success' USING ERRCODE='XX000';
    EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS excess refund rejected'; END;
    UPDATE booking SET status='CANCELLED' WHERE booking_id=bid;
    IF (SELECT seats_remaining FROM performance WHERE performance_id=pid)<>before_count THEN
        RAISE EXCEPTION 'Cancellation did not release seat';
    END IF;
    RAISE NOTICE 'PASS cancellation releases seat';
END;
$test$;
ROLLBACK;
