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

COMMIT;
