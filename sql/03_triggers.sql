BEGIN;
SET LOCAL search_path TO ticket, pg_temp;

CREATE FUNCTION apply_seat_history() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
DECLARE s seat_status%ROWTYPE;
BEGIN
    PERFORM 1 FROM performance WHERE performance_id=NEW.performance_id FOR UPDATE;
    SELECT * INTO STRICT s FROM seat_status
    WHERE performance_id=NEW.performance_id AND seat_id=NEW.seat_id FOR UPDATE;
    IF NEW.old_status IS DISTINCT FROM s.status OR NOT (
        (s.status='AVAILABLE' AND NEW.new_status IN ('HELD','BLOCKED'))
        OR (s.status='HELD' AND NEW.new_status IN ('SOLD','AVAILABLE'))
        OR (s.status IN ('SOLD','BLOCKED') AND NEW.new_status='AVAILABLE')
    ) THEN RAISE EXCEPTION 'Invalid seat transition for seat %',NEW.seat_id; END IF;
    IF s.status IN ('HELD','SOLD') AND s.booking_id IS DISTINCT FROM NEW.booking_id THEN
        RAISE EXCEPTION 'Seat belongs to another booking';
    END IF;
    UPDATE seat_status SET status=NEW.new_status,
        booking_id=CASE WHEN NEW.new_status IN ('HELD','SOLD') THEN NEW.booking_id END
    WHERE performance_id=NEW.performance_id AND seat_id=NEW.seat_id;
    UPDATE performance SET seats_remaining=seats_remaining
        + CASE WHEN NEW.new_status='AVAILABLE' THEN 1 ELSE 0 END
        - CASE WHEN s.status='AVAILABLE' THEN 1 ELSE 0 END
    WHERE performance_id=NEW.performance_id;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER apply_seat_history AFTER INSERT ON seat_status_history
FOR EACH ROW EXECUTE FUNCTION apply_seat_history();

CREATE FUNCTION enforce_booking_status() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
BEGIN
    IF NEW.status=OLD.status THEN RETURN NEW; END IF;
    IF NOT ((OLD.status='HELD' AND NEW.status IN ('CONFIRMED','EXPIRED','CANCELLED'))
        OR (OLD.status='CONFIRMED' AND NEW.status IN ('CHECKED_IN','CANCELLED'))) THEN
        RAISE EXCEPTION 'Invalid booking transition: % to %',OLD.status,NEW.status;
    END IF;
    PERFORM 1 FROM performance WHERE performance_id=OLD.performance_id FOR UPDATE;
    IF NEW.status='CONFIRMED' THEN
        IF OLD.booking_time < clock_timestamp()-interval '10 minutes'
           OR NOT EXISTS (SELECT 1 FROM booking_line WHERE booking_id=OLD.booking_id)
           OR EXISTS (SELECT 1 FROM booking_line bl LEFT JOIN seat_status ss
               ON ss.performance_id=OLD.performance_id AND ss.seat_id=bl.seat_id
               WHERE bl.booking_id=OLD.booking_id AND
               (ss.status IS DISTINCT FROM 'HELD' OR ss.booking_id IS DISTINCT FROM OLD.booking_id)) THEN
            RAISE EXCEPTION 'Booking % has expired or lacks held seats',OLD.booking_id;
        END IF;
        NEW.confirmed_at:=clock_timestamp();
        INSERT INTO seat_status_history(performance_id,seat_id,booking_id,old_status,new_status)
        SELECT OLD.performance_id,seat_id,OLD.booking_id,'HELD','SOLD'
        FROM booking_line WHERE booking_id=OLD.booking_id ORDER BY seat_id;
    ELSIF NEW.status IN ('EXPIRED','CANCELLED') THEN
        INSERT INTO seat_status_history(performance_id,seat_id,booking_id,old_status,new_status)
        SELECT performance_id,seat_id,booking_id,status,'AVAILABLE'
        FROM seat_status WHERE booking_id=OLD.booking_id ORDER BY seat_id;
    ELSIF NOT EXISTS (SELECT 1 FROM check_in WHERE booking_id=OLD.booking_id) THEN
        RAISE EXCEPTION 'Check-in requires a scanned ticket';
    END IF;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER enforce_booking_status BEFORE UPDATE OF status ON booking
FOR EACH ROW EXECUTE FUNCTION enforce_booking_status();

CREATE FUNCTION snapshot_price() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
DECLARE b booking%ROWTYPE;
BEGIN
    SELECT * INTO STRICT b FROM booking WHERE booking_id=NEW.booking_id FOR UPDATE;
    IF b.status<>'HELD' OR NOT EXISTS (SELECT 1 FROM seat_status
        WHERE performance_id=b.performance_id AND seat_id=NEW.seat_id
        AND booking_id=b.booking_id AND status='HELD') THEN
        RAISE EXCEPTION 'Ticket requires a held seat';
    END IF;
    IF NEW.ticket_price IS NULL THEN
        SELECT pl.price INTO STRICT NEW.ticket_price FROM seat s JOIN section sec USING(section_id)
        JOIN price_list pl ON pl.category_id=sec.category_id
        WHERE s.seat_id=NEW.seat_id AND pl.performance_id=b.performance_id;
    END IF;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER snapshot_price BEFORE INSERT ON booking_line
FOR EACH ROW EXECUTE FUNCTION snapshot_price();

CREATE FUNCTION refresh_booking_total() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
DECLARE promo_percent numeric;
BEGIN
    -- Recompute the promotion when another held seat is added after redemption.
    SELECT p.discount_percent INTO promo_percent
    FROM promo_redemption pr JOIN promo_code p USING(promo_code_id)
    WHERE pr.booking_id=NEW.booking_id;
    IF FOUND THEN
        UPDATE booking SET discount_amount=ROUND(
            (SELECT COALESCE(SUM(ticket_price),0)
             FROM booking_line WHERE booking_id=NEW.booking_id) * promo_percent/100,2)
        WHERE booking_id=NEW.booking_id;
    END IF;
    UPDATE booking SET total_amount=booking_total(NEW.booking_id)
    WHERE booking_id=NEW.booking_id;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER refresh_booking_total AFTER INSERT ON booking_line
FOR EACH ROW EXECUTE FUNCTION refresh_booking_total();

CREATE FUNCTION validate_checkin() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
DECLARE st text;
BEGIN
    SELECT status INTO STRICT st FROM booking WHERE booking_id=NEW.booking_id FOR UPDATE;
    IF st NOT IN ('CONFIRMED','CHECKED_IN') THEN RAISE EXCEPTION 'Booking is not confirmed'; END IF;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER validate_checkin BEFORE INSERT ON check_in
FOR EACH ROW EXECUTE FUNCTION validate_checkin();

CREATE FUNCTION mark_checked_in() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
BEGIN
    UPDATE booking SET status='CHECKED_IN' WHERE booking_id=NEW.booking_id AND status='CONFIRMED';
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER mark_checked_in AFTER INSERT ON check_in
FOR EACH ROW EXECUTE FUNCTION mark_checked_in();
CREATE FUNCTION validate_money() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
DECLARE lim numeric; used numeric;
BEGIN
    IF TG_OP='UPDATE' AND NEW.booking_id<>OLD.booking_id THEN
        RAISE EXCEPTION 'Cannot transfer financial records';
    END IF;
    SELECT total_amount INTO STRICT lim FROM booking WHERE booking_id=NEW.booking_id FOR UPDATE;
    IF TG_TABLE_NAME='payment' THEN
        SELECT COALESCE(sum(amount),0) INTO used FROM payment WHERE booking_id=NEW.booking_id;
        IF TG_OP='UPDATE' THEN used:=used-OLD.amount; END IF;
        IF used+NEW.amount>lim THEN RAISE EXCEPTION 'Payment exceeds booking total'; END IF;
        IF used+NEW.amount<(SELECT COALESCE(sum(amount),0) FROM refund WHERE booking_id=NEW.booking_id) THEN
            RAISE EXCEPTION 'Payment cannot fall below refunds';
        END IF;
    ELSE
        SELECT COALESCE(sum(amount),0) INTO lim FROM payment WHERE booking_id=NEW.booking_id;
        SELECT COALESCE(sum(amount),0) INTO used FROM refund WHERE booking_id=NEW.booking_id;
        IF TG_OP='UPDATE' THEN used:=used-OLD.amount; END IF;
        IF used+NEW.amount>lim THEN RAISE EXCEPTION 'Refund exceeds payments'; END IF;
    END IF;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER validate_payment BEFORE INSERT OR UPDATE ON payment
FOR EACH ROW EXECUTE FUNCTION validate_money();
CREATE TRIGGER validate_refund BEFORE INSERT OR UPDATE ON refund
FOR EACH ROW EXECUTE FUNCTION validate_money();

CREATE FUNCTION validate_promo() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
DECLARE p promo_code%ROWTYPE; st text;
BEGIN
    SELECT status INTO STRICT st FROM booking WHERE booking_id=NEW.booking_id FOR UPDATE;
    IF st<>'HELD' THEN RAISE EXCEPTION 'Promo requires held booking'; END IF;
    SELECT * INTO STRICT p FROM promo_code WHERE promo_code_id=NEW.promo_code_id FOR UPDATE;
    IF NEW.redeemed_at NOT BETWEEN p.valid_from AND p.valid_until
       OR clock_timestamp() NOT BETWEEN p.valid_from AND p.valid_until
       OR promo_uses_left(p.promo_code_id)<=0 THEN
        RAISE EXCEPTION 'Promo expired or exhausted';
    END IF;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER validate_promo BEFORE INSERT ON promo_redemption
FOR EACH ROW EXECUTE FUNCTION validate_promo();

CREATE FUNCTION refresh_promo_total() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
BEGIN
    UPDATE booking b SET discount_amount=ROUND(
        (SELECT COALESCE(sum(ticket_price),0) FROM booking_line WHERE booking_id=b.booking_id)
        * (SELECT discount_percent FROM promo_code WHERE promo_code_id=NEW.promo_code_id)/100,2)
    WHERE b.booking_id=NEW.booking_id;
    UPDATE booking SET total_amount=booking_total(NEW.booking_id) WHERE booking_id=NEW.booking_id;
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER refresh_promo_total AFTER INSERT ON promo_redemption
FOR EACH ROW EXECUTE FUNCTION refresh_promo_total();

CREATE FUNCTION audit_contract_price() RETURNS trigger
LANGUAGE plpgsql SET search_path = ticket, pg_temp AS $fn$
DECLARE k text;
BEGIN
    IF TG_TABLE_NAME='organizer' THEN
        k:=NEW.organizer_id::text;
    ELSE
        k:=NEW.performance_id::text || ':' || NEW.category_id::text;
    END IF;
    INSERT INTO audit_log(table_name,record_key,old_value,new_value,changed_by)
    VALUES(TG_TABLE_NAME,k,to_jsonb(OLD),to_jsonb(NEW),session_user);
    RETURN NEW;
END;
$fn$;
CREATE TRIGGER audit_price AFTER UPDATE OF price ON price_list
FOR EACH ROW WHEN (OLD.price IS DISTINCT FROM NEW.price)
EXECUTE FUNCTION audit_contract_price();
CREATE TRIGGER audit_contract AFTER UPDATE OF commission_rate,contract_fee ON organizer
FOR EACH ROW WHEN (OLD.commission_rate IS DISTINCT FROM NEW.commission_rate OR OLD.contract_fee IS DISTINCT FROM NEW.contract_fee)
EXECUTE FUNCTION audit_contract_price();
COMMIT;
