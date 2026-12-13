
SET search_path TO ticket, public;

-- Q1: Event performances, tickets sold and revenue
-- Expected rows: 40
SELECT e.event_id, e.title,
    COUNT(DISTINCT p.performance_id) AS performances,
    COUNT(bl.line_no) AS tickets_sold,
    COALESCE(SUM(bl.ticket_price), 0) AS revenue
FROM event e
LEFT JOIN performance p USING (event_id)
LEFT JOIN booking b
    ON b.performance_id = p.performance_id
    AND b.status IN ('CONFIRMED', 'CHECKED_IN')
LEFT JOIN booking_line bl USING (booking_id)
GROUP BY e.event_id, e.title;


-- Q2: Performances with less than 10% seats remaining
-- Expected rows: 3
SELECT p.performance_id, e.title, v.city,
    o.name AS organizer, p.seats_remaining
FROM performance p
JOIN event e USING (event_id)
JOIN organizer o USING (organizer_id)
JOIN hall h USING (hall_id)
JOIN venue v USING (venue_id)
WHERE p.seats_remaining < h.capacity * 0.10;


-- Q3a: Customers without confirmed bookings (LEFT JOIN)
-- Expected rows: 50
SELECT c.customer_id, c.name
FROM customer c
LEFT JOIN booking b
    ON b.customer_id = c.customer_id
    AND b.status IN ('CONFIRMED', 'CHECKED_IN')
WHERE b.booking_id IS NULL;


-- Q3b: Same question using NOT EXISTS
-- Expected rows: 50
SELECT c.customer_id, c.name
FROM customer c
WHERE NOT EXISTS (
    SELECT 1 FROM booking b
    WHERE b.customer_id = c.customer_id
    AND b.status IN ('CONFIRMED', 'CHECKED_IN')
);


-- Q4: Monthly net sales and average booking value
-- Expected rows: 12
WITH months AS (
    SELECT generate_series(
        DATE '2026-01-01',
        DATE '2026-12-01',
        INTERVAL '1 month'
    )::DATE AS month
),
sales AS (
    SELECT DATE_TRUNC('month', confirmed_at)::DATE AS month,
        COUNT(*) AS bookings,
        SUM(total_amount) AS sales,
        AVG(total_amount) AS average_value
    FROM booking
    WHERE confirmed_at >= DATE '2026-01-01'
    AND confirmed_at < DATE '2027-01-01'
    GROUP BY 1
),
refunds AS (
    SELECT DATE_TRUNC('month', refund_time)::DATE AS month,
        SUM(amount) AS refunds
    FROM refund
    GROUP BY 1
)
SELECT m.month,
    COALESCE(s.sales, 0) - COALESCE(r.refunds, 0) AS net_sales,
    COALESCE(s.bookings, 0) AS confirmed_bookings,
    ROUND(COALESCE(s.average_value, 0), 2) AS average_booking
FROM months m
LEFT JOIN sales s USING (month)
LEFT JOIN refunds r USING (month)
ORDER BY m.month;


-- Q5: Top three events by tickets sold per city
-- Expected rows: 18
WITH event_sales AS (
    SELECT v.city, e.event_id, e.title,
        COUNT(bl.line_no) AS tickets_sold
    FROM event e
    JOIN performance p USING (event_id)
    JOIN hall h USING (hall_id)
    JOIN venue v USING (venue_id)
    JOIN booking b USING (performance_id)
    JOIN booking_line bl USING (booking_id)
    WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
    GROUP BY v.city, e.event_id, e.title
),
ranked AS (
    SELECT *,
        ROW_NUMBER() OVER (
            PARTITION BY city
            ORDER BY tickets_sold DESC, event_id
        ) AS ranking
    FROM event_sales
)
SELECT *
FROM ranked
WHERE ranking <= 3;


-- Q6: Clerks with above-average sales
-- Expected rows: 6
SELECT s.staff_id, s.name,
    COALESCE(SUM(b.total_amount), 0) AS sales
FROM staff s
LEFT JOIN booking b
    ON b.clerk_id = s.staff_id
    AND b.status IN ('CONFIRMED', 'CHECKED_IN')
WHERE s.staff_role = 'BOX_OFFICE_CLERK'
GROUP BY s.staff_id, s.name
HAVING COALESCE(SUM(b.total_amount), 0) > (
    SELECT AVG(clerk_sales)
    FROM (
        SELECT s2.staff_id,
            COALESCE(SUM(b2.total_amount), 0) AS clerk_sales
        FROM staff s2
        LEFT JOIN booking b2
            ON b2.clerk_id = s2.staff_id
            AND b2.status IN ('CONFIRMED', 'CHECKED_IN')
        WHERE s2.staff_role = 'BOX_OFFICE_CLERK'
        GROUP BY s2.staff_id
    ) totals
);


-- Q7: Events without sales in the last 90 days of data
-- Expected rows: 6
SELECT e.event_id, e.title
FROM event e
WHERE NOT EXISTS (
    SELECT 1
    FROM performance p
    JOIN booking b USING (performance_id)
    JOIN booking_line bl USING (booking_id)
    WHERE p.event_id = e.event_id
    AND b.status IN ('CONFIRMED', 'CHECKED_IN')
    AND b.confirmed_at >= (
        SELECT MAX(confirmed_at) - INTERVAL '90 days'
        FROM booking
    )
);


-- Q8: Bookings with incorrect stored totals
-- Expected rows: 0
SELECT b.booking_id, b.total_amount,
    ROUND((
        COALESCE(SUM(bl.ticket_price), 0)
        - b.discount_amount
        + COUNT(bl.line_no) * 10
    ) * 1.20, 2) AS calculated_total
FROM booking b
LEFT JOIN booking_line bl USING (booking_id)
GROUP BY b.booking_id
HAVING b.total_amount <> ROUND((
    COALESCE(SUM(bl.ticket_price), 0)
    - b.discount_amount
    + COUNT(bl.line_no) * 10
) * 1.20, 2);


-- Q9: December performances with insufficient ushers
-- Expected rows: 0
WITH sold_sections AS (
    SELECT DISTINCT ss.performance_id, s.section_id
    FROM seat_status ss
    JOIN seat s USING (seat_id)
    WHERE ss.status = 'SOLD'
)
SELECT p.performance_id, e.title,
    COUNT(DISTINCT ss.section_id) AS sold_sections,
    COUNT(DISTINCT ua.section_id) AS assigned_sections
FROM performance p
JOIN event e USING (event_id)
JOIN sold_sections ss USING (performance_id)
LEFT JOIN usher_assignment ua
    ON ua.performance_id = p.performance_id
    AND ua.section_id = ss.section_id
WHERE p.start_time >= DATE '2026-12-01'
AND p.start_time < DATE '2027-01-01'
GROUP BY p.performance_id, e.title
HAVING COUNT(DISTINCT ss.section_id)
    > COUNT(DISTINCT ua.section_id);


-- Q10: Cheapest price and difference from first performance
-- Expected rows: 160
WITH prices AS (
    SELECT p.event_id, pl.category_id, pl.price,
        FIRST_VALUE(pl.price) OVER (
            PARTITION BY p.event_id, pl.category_id
            ORDER BY p.start_time, p.performance_id
        ) AS first_price
    FROM performance p
    JOIN price_list pl USING (performance_id)
)
SELECT e.title, c.category_code,
    MIN(pr.price) AS cheapest_price,
    pr.first_price,
    pr.first_price - MIN(pr.price) AS price_difference
FROM prices pr
JOIN event e USING (event_id)
JOIN ticket_category c USING (category_id)
GROUP BY e.event_id, e.title, c.category_code, pr.first_price;


-- Q11: Staff supervisors and venue headcount
-- Expected rows: 36
SELECT s.staff_id, s.name,
    supervisor.name AS supervisor,
    v.name AS venue,
    COUNT(*) OVER (
        PARTITION BY s.venue_id
    ) AS location_headcount
FROM staff s
LEFT JOIN staff supervisor
    ON supervisor.staff_id = s.supervisor_id
LEFT JOIN venue v ON v.venue_id = s.venue_id;


-- Q12: Promo codes exceeding 80% redemption capacity
-- Expected rows: 0
SELECT pc.code, pc.max_redemptions,
    COUNT(pr.redemption_id) AS uses,
    ROUND(
        COUNT(pr.redemption_id) * 100.0
        / pc.max_redemptions, 2
    ) AS percentage_used
FROM promo_code pc
LEFT JOIN promo_redemption pr USING (promo_code_id)
GROUP BY pc.promo_code_id
HAVING COUNT(pr.redemption_id)
    > pc.max_redemptions * 0.80;


-- Q13: Average booking lead time by event type and quarter
-- Expected rows: 12
SELECT e.event_kind,
    EXTRACT(QUARTER FROM p.start_time) AS quarter,
    ROUND(AVG(
        EXTRACT(EPOCH FROM (p.start_time - b.booking_time))
        / 86400
    ), 2) AS average_days
FROM booking b
JOIN performance p USING (performance_id)
JOIN event e USING (event_id)
WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
GROUP BY e.event_kind, quarter
ORDER BY e.event_kind, quarter;


-- Q14: Ushers assigned to every section of hall 1
-- Expected rows: 0
SELECT s.staff_id, s.name
FROM staff s
WHERE s.staff_role = 'USHER'
AND NOT EXISTS (
    SELECT 1
    FROM section sec
    WHERE sec.hall_id = 1
    AND NOT EXISTS (
        SELECT 1
        FROM usher_assignment ua
        JOIN performance p USING (performance_id)
        WHERE ua.staff_id = s.staff_id
        AND ua.section_id = sec.section_id
        AND p.hall_id = sec.hall_id
    )
);


-- Q15a: Cities with customers but no venue
-- Expected rows: 2
SELECT city FROM customer
EXCEPT
SELECT city FROM venue;


-- Q15b: Cities with both customers and venues
-- Expected rows: 6
SELECT city FROM customer
INTERSECT
SELECT city FROM venue;


-- Q16: Revenue by venue, hall and grand total
-- Expected rows: 19
SELECT
    COALESCE(v.name, 'ALL VENUES') AS venue,
    COALESCE(h.name, 'ALL HALLS') AS hall,
    SUM(bl.ticket_price) AS revenue
FROM booking_line bl
JOIN booking b USING (booking_id)
JOIN performance p USING (performance_id)
JOIN hall h USING (hall_id)
JOIN venue v USING (venue_id)
WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
GROUP BY ROLLUP (v.name, h.name);


-- Q17: Percentage sold within seven days of performance
-- Expected rows: 12
SELECT
    DATE_TRUNC('month', p.start_time)::DATE AS month,
    COUNT(*) AS tickets_sold,
    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE b.confirmed_at BETWEEN
                p.start_time - INTERVAL '7 days'
                AND p.start_time
        ) / COUNT(*), 2
    ) AS last_week_percentage
FROM booking_line bl
JOIN booking b USING (booking_id)
JOIN performance p USING (performance_id)
WHERE b.status IN ('CONFIRMED', 'CHECKED_IN')
GROUP BY 1
ORDER BY 1;


-- Q18: ABC classification of events by revenue
-- Expected rows: 40
WITH revenues AS (
    SELECT e.event_id, e.title,
        COALESCE(SUM(bl.ticket_price), 0) AS revenue
    FROM event e
    LEFT JOIN performance p USING (event_id)
    LEFT JOIN booking b
        ON b.performance_id = p.performance_id
        AND b.status IN ('CONFIRMED', 'CHECKED_IN')
        AND b.confirmed_at >= DATE '2026-01-01'
        AND b.confirmed_at < DATE '2027-01-01'
    LEFT JOIN booking_line bl USING (booking_id)
    GROUP BY e.event_id, e.title
),
ranked AS (
    SELECT *,
        SUM(revenue) OVER (
            ORDER BY revenue DESC, event_id
            ROWS UNBOUNDED PRECEDING
        ) AS cumulative_revenue,
        SUM(revenue) OVER () AS total_revenue
    FROM revenues
)
SELECT event_id, title, revenue,
    CASE
        WHEN total_revenue = 0 THEN 'C'
        WHEN (cumulative_revenue - revenue)
            / total_revenue < 0.80 THEN 'A'
        WHEN (cumulative_revenue - revenue)
            / total_revenue < 0.95 THEN 'B'
        ELSE 'C'
    END AS classification
FROM ranked
ORDER BY revenue DESC, event_id;


-- Q19: Running available seats for performance 1
-- Expected rows: 690
SELECT history_id, changed_at, seat_id,
    old_status, new_status,
    SUM(
        CASE WHEN new_status = 'AVAILABLE' THEN 1 ELSE 0 END
        -
        CASE WHEN old_status = 'AVAILABLE' THEN 1 ELSE 0 END
    ) OVER (
        ORDER BY changed_at, history_id
        ROWS UNBOUNDED PRECEDING
    ) AS available_seats
FROM seat_status_history
WHERE performance_id = 1
ORDER BY changed_at, history_id;


-- Q20: Late check-ins and customer late arrival count
-- Expected rows: 189
SELECT c.customer_id, c.name, e.title,
    ci.booking_id, ci.line_no,
    ROUND(
        EXTRACT(EPOCH FROM (
            ci.checkin_time - p.start_time
        )) / 60, 2
    ) AS minutes_late,
    COUNT(*) OVER (
        PARTITION BY c.customer_id
    ) AS total_late_arrivals
FROM check_in ci
JOIN booking b USING (booking_id)
JOIN customer c USING (customer_id)
JOIN performance p USING (performance_id)
JOIN event e USING (event_id)
WHERE ci.checkin_time > p.start_time
ORDER BY c.customer_id, ci.checkin_time;
