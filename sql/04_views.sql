
BEGIN;

SET LOCAL search_path TO ticket, public;

-- View 1: Seat availability
CREATE VIEW v_seat_availability AS
SELECT
    p.performance_id,
    e.title,
    h.capacity,
    COUNT(*) FILTER (WHERE ss.status = 'HELD') AS held,
    COUNT(*) FILTER (WHERE ss.status = 'SOLD') AS sold,
    COUNT(*) FILTER (WHERE ss.status = 'BLOCKED') AS blocked,
    COUNT(*) FILTER (WHERE ss.status = 'AVAILABLE') AS available,
    COUNT(*) FILTER (WHERE ss.status = 'SOLD')
        >= h.capacity * 0.90 AS almost_sold_out
FROM performance p
JOIN event e USING (event_id)
JOIN hall h USING (hall_id)
JOIN seat_status ss USING (performance_id)
GROUP BY p.performance_id, e.title, h.capacity;

-- View 2: Open bookings
-- Updatable view with CHECK OPTION
CREATE VIEW v_open_bookings AS
SELECT b.*
FROM booking b
WHERE b.status IN ('HELD', 'CONFIRMED')
AND EXISTS (
    SELECT 1
    FROM performance p
    WHERE p.performance_id = b.performance_id
    AND p.start_time > CURRENT_TIMESTAMP
)
WITH LOCAL CHECK OPTION;

-- View 3: Monthly sales
CREATE VIEW v_monthly_sales AS
SELECT
    DATE_TRUNC('month', confirmed_at)::DATE AS month,
    COUNT(*) AS booking_count,
    SUM(total_amount) AS total_sales,
    AVG(total_amount)::NUMERIC(12,2) AS average_booking
FROM booking
WHERE status IN ('CONFIRMED', 'CHECKED_IN')
GROUP BY DATE_TRUNC('month', confirmed_at);

-- View 4: Booking balance
CREATE VIEW v_booking_balance AS
SELECT
    b.booking_id,
    b.total_amount,
    COALESCE(p.paid, 0) AS paid,
    COALESCE(r.refunded, 0) AS refunded,
    CASE
        WHEN b.status IN ('CANCELLED', 'EXPIRED') THEN 0
        ELSE b.total_amount
            - COALESCE(p.paid, 0)
            + COALESCE(r.refunded, 0)
    END AS outstanding
FROM booking b
LEFT JOIN (
    SELECT booking_id, SUM(amount) AS paid
    FROM payment
    GROUP BY booking_id
) p USING (booking_id)
LEFT JOIN (
    SELECT booking_id, SUM(amount) AS refunded
    FROM refund
    GROUP BY booking_id
) r USING (booking_id);

-- View 5: Public organizer directory
CREATE VIEW v_organizer_directory AS
SELECT organizer_id, name, email, phone
FROM organizer;

COMMIT;
