BEGIN;

CREATE FUNCTION ticket.seat_map(p_performance_id integer)
RETURNS TABLE (seat_id integer, seat_label text, section text, category text, price numeric, status text)
LANGUAGE sql STABLE
SET search_path = ticket, pg_temp
AS $fn$
    SELECT s.seat_id, s.row_label || '-' || s.seat_number,
           sec.name, c.category_code, pl.price, ss.status
    FROM seat_status ss
    JOIN seat s USING (seat_id)
    JOIN section sec USING (section_id)
    JOIN ticket_category c USING (category_id)
    JOIN price_list pl ON pl.performance_id = ss.performance_id
        AND pl.category_id = sec.category_id
    WHERE ss.performance_id = p_performance_id
    ORDER BY sec.name, s.row_label, s.seat_number;
$fn$;

CREATE FUNCTION ticket.booking_total(p_booking_id integer)
RETURNS numeric
LANGUAGE sql STABLE
SET search_path = ticket, pg_temp
AS $fn$
    SELECT ROUND((COALESCE(SUM(bl.ticket_price), 0)
        - b.discount_amount + COUNT(bl.line_no) * 10.00) * 1.20, 2)
    FROM booking b
    LEFT JOIN booking_line bl USING (booking_id)
    WHERE b.booking_id = p_booking_id
    GROUP BY b.booking_id, b.discount_amount;
$fn$;

CREATE FUNCTION ticket.promo_uses_left(p_promo_code_id integer)
RETURNS integer
LANGUAGE sql STABLE
SET search_path = ticket, pg_temp
AS $fn$
    SELECT GREATEST(p.max_redemptions - COUNT(r.redemption_id), 0)::integer
    FROM promo_code p
    LEFT JOIN promo_redemption r USING (promo_code_id)
    WHERE p.promo_code_id = p_promo_code_id
    GROUP BY p.promo_code_id, p.max_redemptions;
$fn$;

-- Procedures use history as the single entry point for seat transitions.
CREATE PROCEDURE ticket.hold_seats(p_booking_id integer, p_seat_ids integer[])
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ticket, pg_temp
AS $proc$
DECLARE b booking%ROWTYPE; sid integer; n integer;
BEGIN
    SELECT * INTO STRICT b FROM booking WHERE booking_id=p_booking_id FOR UPDATE;
    IF b.status <> 'HELD' OR b.booking_time < clock_timestamp()-interval '10 minutes'
       OR cardinality(p_seat_ids) IS NULL OR cardinality(p_seat_ids)=0 THEN
        RAISE EXCEPTION 'Booking % cannot hold seats', p_booking_id;
    END IF;
    PERFORM 1 FROM performance WHERE performance_id=b.performance_id FOR UPDATE;
    SELECT COALESCE(MAX(line_no),0) INTO n FROM booking_line WHERE booking_id=p_booking_id;
    FOR sid IN SELECT unnest(p_seat_ids) ORDER BY 1 LOOP
        PERFORM 1 FROM seat_status WHERE performance_id=b.performance_id AND seat_id=sid AND status='AVAILABLE' FOR UPDATE;
        IF NOT FOUND THEN RAISE EXCEPTION 'Seat % unavailable for booking %',sid,p_booking_id; END IF;
        INSERT INTO seat_status_history(performance_id,seat_id,booking_id,old_status,new_status)
        VALUES(b.performance_id,sid,p_booking_id,'AVAILABLE','HELD');
        n := n+1;
        INSERT INTO booking_line(booking_id,line_no,seat_id) VALUES(p_booking_id,n,sid);
    END LOOP;
END;
$proc$;

CREATE PROCEDURE ticket.confirm_booking(p_booking_id integer)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ticket, pg_temp
AS $proc$
BEGIN
    UPDATE booking SET status='CONFIRMED', confirmed_at=clock_timestamp()
    WHERE booking_id=p_booking_id AND status='HELD';
    IF NOT FOUND THEN RAISE EXCEPTION 'Booking % is not held',p_booking_id; END IF;
END;
$proc$;

CREATE PROCEDURE ticket.check_in_ticket(p_booking_id integer,p_line_no integer,p_gate text)
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ticket, pg_temp
AS $proc$
DECLARE sid integer;
BEGIN
    -- Demo door login maps to a staff email matching its login name.
    SELECT staff_id INTO STRICT sid FROM staff
    WHERE split_part(email,'@',1)=session_user AND staff_role='DOOR_STAFF';
    INSERT INTO check_in(booking_id,line_no,staff_id,gate)
    VALUES(p_booking_id,p_line_no,sid,p_gate);
END;
$proc$;

CREATE PROCEDURE ticket.move_booking(p_booking_id integer,p_new_performance_id integer,p_new_seat_ids integer[])
LANGUAGE plpgsql SECURITY DEFINER SET search_path = ticket, pg_temp
AS $proc$
DECLARE b booking%ROWTYPE; ln record; sid integer; i integer:=0; old_event integer; new_event integer;
BEGIN
    SELECT * INTO STRICT b FROM booking WHERE booking_id=p_booking_id FOR UPDATE;
    IF b.status <> 'CONFIRMED' OR b.performance_id=p_new_performance_id THEN
        RAISE EXCEPTION 'Booking must be confirmed and destination different';
    END IF;
    PERFORM 1 FROM performance WHERE performance_id IN (b.performance_id,p_new_performance_id) ORDER BY performance_id FOR UPDATE;
    SELECT event_id INTO STRICT old_event FROM performance WHERE performance_id=b.performance_id;
    SELECT event_id INTO STRICT new_event FROM performance WHERE performance_id=p_new_performance_id;
    IF old_event<>new_event OR cardinality(p_new_seat_ids) IS DISTINCT FROM
       (SELECT count(*)::integer FROM booking_line WHERE booking_id=p_booking_id) THEN
        RAISE EXCEPTION 'Destination must be same event with one seat per line';
    END IF;
    FOR ln IN SELECT bl.*,sec.category_id FROM booking_line bl JOIN seat s USING(seat_id)
              JOIN section sec USING(section_id) WHERE bl.booking_id=p_booking_id ORDER BY line_no LOOP
        i:=i+1; sid:=p_new_seat_ids[i];
        PERFORM 1 FROM seat_status ss JOIN seat s USING(seat_id) JOIN section sec USING(section_id)
        WHERE ss.performance_id=p_new_performance_id AND ss.seat_id=sid AND ss.status='AVAILABLE'
          AND sec.category_id=ln.category_id FOR UPDATE OF ss;
        IF NOT FOUND THEN RAISE EXCEPTION 'Destination seat % unavailable or wrong category',sid; END IF;
        INSERT INTO seat_status_history(performance_id,seat_id,booking_id,old_status,new_status)
        VALUES(p_new_performance_id,sid,p_booking_id,'AVAILABLE','HELD'),
              (p_new_performance_id,sid,p_booking_id,'HELD','SOLD'),
              (b.performance_id,ln.seat_id,p_booking_id,'SOLD','AVAILABLE');
        UPDATE booking_line SET seat_id=sid WHERE booking_id=p_booking_id AND line_no=ln.line_no;
    END LOOP;
    UPDATE booking SET performance_id=p_new_performance_id WHERE booking_id=p_booking_id;
END;
$proc$;

COMMIT;
