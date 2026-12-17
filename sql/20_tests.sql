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
DO $extra$
DECLARE bid int; pid int; sid int; oldprice numeric; cat int; total numeric;
BEGIN
 SELECT ss.performance_id,ss.seat_id,sec.category_id INTO STRICT pid,sid,cat
 FROM seat_status ss JOIN seat s USING(seat_id) JOIN section sec USING(section_id)
 WHERE ss.status='AVAILABLE' LIMIT 1;
 INSERT INTO booking(customer_id,performance_id,sales_channel) VALUES(1,pid,'ONLINE') RETURNING booking_id INTO bid;
 BEGIN
  CALL confirm_booking(bid);
  RAISE EXCEPTION 'Empty booking confirmed' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS empty confirmation rejected'; END;
 CALL hold_seats(bid,ARRAY[sid]);
 SELECT ticket_price INTO oldprice FROM booking_line WHERE booking_id=bid;
 UPDATE price_list SET price=price+1 WHERE performance_id=pid AND category_id=cat;
 IF (SELECT ticket_price FROM booking_line WHERE booking_id=bid)<>oldprice THEN RAISE EXCEPTION 'Price snapshot changed'; END IF;
 RAISE NOTICE 'PASS price snapshot preserved';
 IF NOT EXISTS(SELECT 1 FROM audit_log WHERE table_name LIKE '%price_list%') THEN RAISE EXCEPTION 'Missing price audit'; END IF;
 RAISE NOTICE 'PASS price audit';
 SELECT total_amount INTO total FROM booking WHERE booking_id=bid;
 IF total<>round((oldprice+10)*1.2,2) THEN RAISE EXCEPTION 'Incorrect service fee or VAT'; END IF;
 RAISE NOTICE 'PASS booking total';
 BEGIN
  DELETE FROM customer WHERE customer_id=1;
  RAISE EXCEPTION 'Referenced customer deleted' USING ERRCODE='XX000';
 EXCEPTION WHEN foreign_key_violation OR restrict_violation THEN RAISE NOTICE 'PASS referenced customer protected'; END;
 UPDATE booking SET booking_time=CURRENT_TIMESTAMP-interval '11 minutes' WHERE booking_id=bid;
 BEGIN
  CALL confirm_booking(bid);
  RAISE EXCEPTION 'Expired hold confirmed' USING ERRCODE='XX000';
 EXCEPTION WHEN raise_exception THEN RAISE NOTICE 'PASS expired hold rejected'; END;
END;
$extra$;
DO $promo_test$
DECLARE bid int; perf int; seats int[]; total_lines numeric; pct numeric; applied numeric;
BEGIN
 SELECT ss.performance_id,(array_agg(ss.seat_id ORDER BY ss.seat_id))[1:2]
 INTO perf,seats
 FROM seat_status ss
 WHERE ss.status='AVAILABLE'
 GROUP BY ss.performance_id
 HAVING COUNT(*)>=2
 ORDER BY ss.performance_id LIMIT 1;
 INSERT INTO booking(customer_id,performance_id,sales_channel)
 VALUES(1,perf,'ONLINE') RETURNING booking_id INTO bid;
 CALL hold_seats(bid,ARRAY[seats[1]]);
 INSERT INTO promo_redemption(promo_code_id,booking_id)
 VALUES(1,bid);
 CALL hold_seats(bid,ARRAY[seats[2]]);
 SELECT sum(ticket_price) INTO total_lines FROM booking_line WHERE booking_id=bid;
 SELECT discount_percent INTO pct FROM promo_code WHERE promo_code_id=1;
 SELECT discount_amount INTO applied FROM booking WHERE booking_id=bid;
 IF applied IS DISTINCT FROM round(total_lines*pct/100,2) THEN
  RAISE EXCEPTION 'Promo discount stale after additional held line';
 END IF;
 IF (SELECT total_amount FROM booking WHERE booking_id=bid)
    IS DISTINCT FROM round((total_lines-applied+20)*1.2,2) THEN
  RAISE EXCEPTION 'Promo booking total stale after additional held line';
 END IF;
 RAISE NOTICE 'PASS promo discount refresh after adding held line';
 BEGIN
  INSERT INTO promo_redemption(promo_code_id,booking_id) VALUES(2,bid);
  RAISE EXCEPTION 'Second promo unexpectedly succeeded' USING ERRCODE='XX000';
 EXCEPTION WHEN unique_violation THEN RAISE NOTICE 'PASS one promo per booking'; END;
END;
$promo_test$;
ROLLBACK;
