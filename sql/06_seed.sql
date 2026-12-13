
BEGIN;

SET LOCAL search_path TO ticket, public;

-- Venues in six cities
INSERT INTO venue (name, city, address) VALUES
('Ladin Istanbul', 'Istanbul', 'Besiktas'),
('Ladin Ankara', 'Ankara', 'Cankaya'),
('Ladin Izmir', 'Izmir', 'Konak'),
('Ladin Bursa', 'Bursa', 'Nilufer'),
('Ladin Antalya', 'Antalya', 'Muratpasa'),
('Ladin Eskisehir', 'Eskisehir', 'Tepebasi');

-- 12 halls, each with 240 seats
INSERT INTO hall (venue_id, name, capacity)
SELECT v.venue_id, 'Hall ' || n, 240
FROM venue v
CROSS JOIN generate_series(1, 2) n;

-- Ticket categories
INSERT INTO ticket_category (category_code, description)
VALUES
('VIP', 'Premium seats'),
('CAT1', 'First category'),
('CAT2', 'Second category'),
('CAT3', 'Third category');

-- Four sections per hall
INSERT INTO section (hall_id, category_id, name)
SELECT h.hall_id, c.category_id,
    CASE c.category_code
        WHEN 'VIP' THEN 'VIP'
        WHEN 'CAT1' THEN 'Stalls'
        WHEN 'CAT2' THEN 'Balcony'
        ELSE 'Upper Balcony'
    END
FROM hall h
CROSS JOIN ticket_category c;

-- 60 seats per section: 2880 seats
INSERT INTO seat (section_id, row_label, seat_number)
SELECT s.section_id, CHR(64 + r), n
FROM section s
CROSS JOIN generate_series(1, 6) r
CROSS JOIN generate_series(1, 10) n;

-- 10 organizers
INSERT INTO organizer
(name, email, phone, commission_rate, contract_fee)
SELECT
    (ARRAY[
        'Anatolia Music', 'Bosphorus Events',
        'Marmara Productions', 'Ege Arts',
        'Golden Stage', 'Istanbul Cinema',
        'Capital Theatre', 'Mediterranean Music',
        'Modern Arts', 'Ladin Productions'
    ])[n],
    'organizer' || n || '@example.com',
    '555100' || LPAD(n::TEXT, 4, '0'),
    10 + n,
    20000 + n * 2500
FROM generate_series(1, 10) n;

-- 300 customers in eight cities
INSERT INTO customer (name, email, phone, city)
SELECT
    (ARRAY[
        'Ali', 'Ayse', 'Mehmet', 'Elif',
        'Deniz', 'Can', 'Zeynep', 'Ece',
        'Mert', 'Selin'
    ])[1 + (n - 1) % 10]
    || ' ' ||
    (ARRAY[
        'Yilmaz', 'Kaya', 'Demir', 'Celik',
        'Sahin', 'Aydin', 'Arslan', 'Koc'
    ])[1 + ((n - 1) / 10) % 8],
    'customer' || n || '@example.com',
    '555200' || LPAD(n::TEXT, 4, '0'),
    (ARRAY[
        'Istanbul', 'Ankara', 'Izmir', 'Bursa',
        'Antalya', 'Eskisehir', 'Konya', 'Adana'
    ])[1 + (n - 1) % 8]
FROM generate_series(1, 300) n;

-- 36 staff members
INSERT INTO staff (venue_id, name, email, staff_role)
SELECT
    CASE WHEN n > 30 THEN NULL
         ELSE 1 + (n - 1) % 6 END,
    'Staff Member ' || n,
    'staff' || n || '@example.com',
    CASE
        WHEN n <= 12 THEN 'BOX_OFFICE_CLERK'
        WHEN n <= 18 THEN 'DOOR_STAFF'
        WHEN n <= 30 THEN 'USHER'
        WHEN n <= 32 THEN 'EVENT_PLANNER'
        WHEN n <= 34 THEN 'FINANCE_OFFICER'
        WHEN n = 35 THEN 'MARKETING_OFFICER'
        ELSE 'ADMINISTRATOR'
    END
FROM generate_series(1, 36) n;

UPDATE staff
SET supervisor_id = 36
WHERE staff_id <> 36;

-- 40 events covering all three types
INSERT INTO event (
    organizer_id, title, description, event_kind,
    artist, genre, playwright, director, age_limit,
    film_title, language, subtitled
)
SELECT
    1 + (n - 1) % 10,
    CASE n % 3
        WHEN 0 THEN 'Anatolian Concert ' || n
        WHEN 1 THEN 'Evening Theatre ' || n
        ELSE 'Cinema Festival ' || n
    END,
    'Ladin Tickets cultural event',
    CASE n % 3
        WHEN 0 THEN 'CONCERT'
        WHEN 1 THEN 'THEATRE'
        ELSE 'CINEMA'
    END,
    CASE WHEN n % 3 = 0 THEN 'Artist ' || n END,
    CASE WHEN n % 3 = 0 THEN 'Pop' END,
    CASE WHEN n % 3 = 1 THEN 'Playwright ' || n END,
    CASE WHEN n % 3 = 1 THEN 'Director ' || n END,
    CASE WHEN n % 3 = 1 THEN 12 END,
    CASE WHEN n % 3 = 2 THEN 'Film ' || n END,
    CASE WHEN n % 3 = 2 THEN 'Turkish' END,
    CASE WHEN n % 3 = 2 THEN TRUE END
FROM generate_series(1, 40) n;

-- 120 performances across 2026
INSERT INTO performance
(event_id, hall_id, start_time, end_time, seats_remaining)
SELECT
    1 + (n - 1) % 40,
    1 + (n - 1) % 12,
    TIMESTAMP '2026-01-15 19:00:00'
        + (n - 1) * INTERVAL '2 days 21 hours',
    TIMESTAMP '2026-01-15 21:00:00'
        + (n - 1) * INTERVAL '2 days 21 hours',
    240
FROM generate_series(1, 120) n;

-- Prices for every performance and category
INSERT INTO price_list (performance_id, category_id, price)
SELECT
    p.performance_id,
    c.category_id,
    CASE c.category_code
        WHEN 'VIP' THEN 1200
        WHEN 'CAT1' THEN 800
        WHEN 'CAT2' THEN 500
        ELSE 300
    END + (p.performance_id % 5) * 25
FROM performance p
CROSS JOIN ticket_category c;

-- Initialize current seat status
INSERT INTO seat_status (performance_id, seat_id, status)
SELECT p.performance_id, s.seat_id, 'AVAILABLE'
FROM performance p
JOIN section sec ON sec.hall_id = p.hall_id
JOIN seat s ON s.section_id = sec.section_id;

-- Initial seat history
INSERT INTO seat_status_history
(performance_id, seat_id, old_status, new_status, changed_at)
SELECT ss.performance_id, ss.seat_id,
    NULL, 'AVAILABLE', TIMESTAMP '2026-01-01'
FROM seat_status ss;

-- 10 promotional codes
INSERT INTO promo_code
(code, discount_percent, valid_from, valid_until, max_redemptions)
SELECT
    'LADIN' || n,
    5 + n,
    TIMESTAMP '2026-01-01',
    TIMESTAMP '2026-12-31 23:59:59',
    10
FROM generate_series(1, 10) n;

-- 400 bookings
INSERT INTO booking (
    customer_id, performance_id, clerk_id,
    booking_time, confirmed_at, status, sales_channel
)
SELECT
    1 + (n - 1) % 250,
    p.performance_id,
    CASE WHEN n % 2 = 0
         THEN 1 + (n - 1) % 12 END,
    p.start_time - (1 + n % 14) * INTERVAL '1 day',
    CASE WHEN n <= 380 THEN
        p.start_time - (1 + n % 14) * INTERVAL '1 day'
        + INTERVAL '2 minutes'
    END,
    CASE
        WHEN n <= 220 THEN 'CHECKED_IN'
        WHEN n <= 350 THEN 'CONFIRMED'
        WHEN n <= 380 THEN 'CANCELLED'
        WHEN n <= 390 THEN 'EXPIRED'
        ELSE 'HELD'
    END,
    CASE WHEN n % 2 = 0
         THEN 'BOX_OFFICE' ELSE 'ONLINE' END
FROM generate_series(1, 400) n
JOIN performance p
ON p.performance_id =
    CASE
        WHEN n <= 75 THEN 1
        WHEN n <= 150 THEN 2
        WHEN n <= 225 THEN 3
        ELSE 4 + (n - 226) % 117
    END;

-- Allocate three distinct seats per booking
WITH ranked_bookings AS (
    SELECT booking_id, performance_id,
        ROW_NUMBER() OVER (
            PARTITION BY performance_id
            ORDER BY booking_id
        ) AS booking_rank
    FROM booking
),
ranked_seats AS (
    SELECT performance_id, seat_id,
        ROW_NUMBER() OVER (
            PARTITION BY performance_id
            ORDER BY seat_id
        ) AS seat_rank
    FROM seat_status
)
INSERT INTO booking_line
(booking_id, line_no, seat_id, ticket_price)
SELECT
    b.booking_id,
    n,
    rs.seat_id,
    pl.price
FROM ranked_bookings b
CROSS JOIN generate_series(1, 3) n
JOIN ranked_seats rs
    ON rs.performance_id = b.performance_id
    AND rs.seat_rank = (b.booking_rank - 1) * 3 + n
JOIN seat s ON s.seat_id = rs.seat_id
JOIN section sec ON sec.section_id = s.section_id
JOIN price_list pl
    ON pl.performance_id = b.performance_id
    AND pl.category_id = sec.category_id;

-- Redeem promotions for 80 bookings
INSERT INTO promo_redemption
(promo_code_id, booking_id, redeemed_at)
SELECT
    1 + (booking_id - 1) % 10,
    booking_id,
    booking_time
FROM booking
WHERE booking_id <= 80;

-- Calculate booking discounts
UPDATE booking b
SET discount_amount = ROUND(
    totals.subtotal * pc.discount_percent / 100, 2
)
FROM promo_redemption pr
JOIN promo_code pc
    ON pc.promo_code_id = pr.promo_code_id
JOIN (
    SELECT booking_id, SUM(ticket_price) AS subtotal
    FROM booking_line
    GROUP BY booking_id
) totals ON totals.booking_id = pr.booking_id
WHERE b.booking_id = pr.booking_id;

-- Booking total: tickets - discount + fees + VAT
UPDATE booking b
SET total_amount = ROUND(
    (totals.subtotal - b.discount_amount
        + totals.ticket_count * 10) * 1.20, 2
)
FROM (
    SELECT booking_id,
        SUM(ticket_price) AS subtotal,
        COUNT(*) AS ticket_count
    FROM booking_line
    GROUP BY booking_id
) totals
WHERE b.booking_id = totals.booking_id;

-- Record historical holds
INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT b.performance_id, bl.seat_id, b.booking_id,
    'AVAILABLE', 'HELD', b.booking_time
FROM booking b
JOIN booking_line bl USING (booking_id);

-- Record historical sales
INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT b.performance_id, bl.seat_id, b.booking_id,
    'HELD', 'SOLD', b.confirmed_at
FROM booking b
JOIN booking_line bl USING (booking_id)
WHERE b.confirmed_at IS NOT NULL;

-- Release cancelled or expired seats
INSERT INTO seat_status_history (
    performance_id, seat_id, booking_id,
    old_status, new_status, changed_at
)
SELECT b.performance_id, bl.seat_id, b.booking_id,
    CASE WHEN b.status = 'CANCELLED'
         THEN 'SOLD' ELSE 'HELD' END,
    'AVAILABLE',
    b.booking_time + INTERVAL '10 minutes'
FROM booking b
JOIN booking_line bl USING (booking_id)
WHERE b.status IN ('CANCELLED', 'EXPIRED');

-- Set current seat status
UPDATE seat_status ss
SET status = CASE
        WHEN b.status = 'HELD' THEN 'HELD'
        ELSE 'SOLD'
    END,
    booking_id = b.booking_id
FROM booking b
JOIN booking_line bl USING (booking_id)
WHERE ss.performance_id = b.performance_id
AND ss.seat_id = bl.seat_id
AND b.status IN ('HELD', 'CONFIRMED', 'CHECKED_IN');

-- Synchronize remaining seat counts
UPDATE performance p
SET seats_remaining = (
    SELECT COUNT(*)
    FROM seat_status ss
    WHERE ss.performance_id = p.performance_id
    AND ss.status = 'AVAILABLE'
);

-- 380 payments
INSERT INTO payment
(booking_id, amount, payment_method, payment_time)
SELECT
    booking_id,
    total_amount,
    CASE WHEN sales_channel = 'ONLINE'
         THEN 'CARD' ELSE 'CASH' END,
    confirmed_at
FROM booking
WHERE confirmed_at IS NOT NULL;

-- 30 refunds
INSERT INTO refund
(booking_id, amount, refund_time, reason)
SELECT
    booking_id,
    total_amount,
    confirmed_at + INTERVAL '8 minutes',
    'Customer cancellation'
FROM booking
WHERE status = 'CANCELLED';

-- 660 ticket check-ins
INSERT INTO check_in
(booking_id, line_no, staff_id, checkin_time, gate)
SELECT
    b.booking_id,
    bl.line_no,
    13 + (h.venue_id - 1),
    p.start_time
        + ((b.booking_id % 30) - 20) * INTERVAL '1 minute',
    'Gate ' || bl.line_no
FROM booking b
JOIN booking_line bl USING (booking_id)
JOIN performance p USING (performance_id)
JOIN hall h USING (hall_id)
WHERE b.status = 'CHECKED_IN';

-- Two ushers per performance: 240 assignments
INSERT INTO usher_assignment
(staff_id, performance_id, section_id)
SELECT
    19 + (h.venue_id - 1) + (n - 1) * 6,
    p.performance_id,
    (
        SELECT sec.section_id
        FROM section sec
        WHERE sec.hall_id = p.hall_id
        ORDER BY sec.section_id
        LIMIT 1 OFFSET (n - 1)
    )
FROM performance p
JOIN hall h USING (hall_id)
CROSS JOIN generate_series(1, 2) n;

COMMIT;
