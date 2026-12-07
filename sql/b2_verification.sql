
-- B2: Legacy sales normalization verification
-- S4 Event Ticketing - Ladin Tickets

BEGIN;

-- 1. Original relation in 1NF

CREATE TEMP TABLE legacy_sales (
    order_no INT,
    order_date DATE,
    customer_email TEXT,
    customer_name TEXT,
    customer_city TEXT,
    performance_code TEXT,
    performance_start TIMESTAMP,
    event_code TEXT,
    event_title TEXT,
    organizer_name TEXT,
    hall_code TEXT,
    venue_city TEXT,
    seat_code TEXT,
    category_code TEXT,
    list_price NUMERIC(10,2),
    paid_price NUMERIC(10,2),
    PRIMARY KEY (order_no, seat_code)
);

-- 2. Sample legacy records

INSERT INTO legacy_sales VALUES
(
    1001, '2026-03-01',
    'ali@example.com', 'Ali Yilmaz', 'Istanbul',
    'P001', '2026-03-20 19:00:00',
    'E001', 'Spring Concert', 'Ladin Music',
    'H001', 'Istanbul',
    'PAR-C12', 'CAT1', 500, 450
),
(
    1001, '2026-03-01',
    'ali@example.com', 'Ali Yilmaz', 'Istanbul',
    'P001', '2026-03-20 19:00:00',
    'E001', 'Spring Concert', 'Ladin Music',
    'H001', 'Istanbul',
    'PAR-C13', 'CAT1', 500, 450
),
(
    1002, '2026-03-02',
    'ayse@example.com', 'Ayse Kaya', 'Ankara',
    'P001', '2026-03-20 19:00:00',
    'E001', 'Spring Concert', 'Ladin Music',
    'H001', 'Istanbul',
    'PAR-C12', 'CAT1', 500, 500
),
(
    1003, '2026-04-05',
    'mehmet@example.com', 'Mehmet Demir', 'Izmir',
    'P002', '2026-04-25 20:00:00',
    'E002', 'Evening Theatre', 'Ladin Theatre',
    'H002', 'Ankara',
    'BAL-A01', 'CAT2', 350, 350
),
(
    1003, '2026-04-05',
    'mehmet@example.com', 'Mehmet Demir', 'Izmir',
    'P002', '2026-04-25 20:00:00',
    'E002', 'Evening Theatre', 'Ladin Theatre',
    'H002', 'Ankara',
    'BAL-A02', 'CAT2', 350, 350
);

-- 3. Create normalized relations

CREATE TEMP TABLE legacy_customer (
    customer_email TEXT PRIMARY KEY,
    customer_name TEXT,
    customer_city TEXT
);

CREATE TEMP TABLE legacy_event (
    event_code TEXT PRIMARY KEY,
    event_title TEXT,
    organizer_name TEXT
);

CREATE TEMP TABLE legacy_hall (
    hall_code TEXT PRIMARY KEY,
    venue_city TEXT
);

CREATE TEMP TABLE legacy_category (
    category_code TEXT PRIMARY KEY,
    list_price NUMERIC(10,2)
);

CREATE TEMP TABLE legacy_performance (
    performance_code TEXT PRIMARY KEY,
    performance_start TIMESTAMP,
    event_code TEXT REFERENCES legacy_event(event_code),
    hall_code TEXT REFERENCES legacy_hall(hall_code)
);

CREATE TEMP TABLE legacy_order (
    order_no INT PRIMARY KEY,
    order_date DATE,
    customer_email TEXT
        REFERENCES legacy_customer(customer_email),
    performance_code TEXT
        REFERENCES legacy_performance(performance_code)
);

CREATE TEMP TABLE legacy_order_line (
    order_no INT REFERENCES legacy_order(order_no),
    seat_code TEXT,
    category_code TEXT
        REFERENCES legacy_category(category_code),
    paid_price NUMERIC(10,2),
    PRIMARY KEY (order_no, seat_code)
);

-- 4. Populate normalized relations

INSERT INTO legacy_customer
SELECT DISTINCT
    customer_email,
    customer_name,
    customer_city
FROM legacy_sales;

INSERT INTO legacy_event
SELECT DISTINCT
    event_code,
    event_title,
    organizer_name
FROM legacy_sales;

INSERT INTO legacy_hall
SELECT DISTINCT
    hall_code,
    venue_city
FROM legacy_sales;

INSERT INTO legacy_category
SELECT DISTINCT
    category_code,
    list_price
FROM legacy_sales;

INSERT INTO legacy_performance
SELECT DISTINCT
    performance_code,
    performance_start,
    event_code,
    hall_code
FROM legacy_sales;

INSERT INTO legacy_order
SELECT DISTINCT
    order_no,
    order_date,
    customer_email,
    performance_code
FROM legacy_sales;

INSERT INTO legacy_order_line
SELECT
    order_no,
    seat_code,
    category_code,
    paid_price
FROM legacy_sales;

-- 5. Reconstruct the original relation

CREATE TEMP VIEW reconstructed_sales AS
SELECT
    o.order_no,
    o.order_date,
    c.customer_email,
    c.customer_name,
    c.customer_city,
    p.performance_code,
    p.performance_start,
    e.event_code,
    e.event_title,
    e.organizer_name,
    h.hall_code,
    h.venue_city,
    ol.seat_code,
    cat.category_code,
    cat.list_price,
    ol.paid_price
FROM legacy_order_line ol
JOIN legacy_order o
    ON ol.order_no = o.order_no
JOIN legacy_customer c
    ON o.customer_email = c.customer_email
JOIN legacy_performance p
    ON o.performance_code = p.performance_code
JOIN legacy_event e
    ON p.event_code = e.event_code
JOIN legacy_hall h
    ON p.hall_code = h.hall_code
JOIN legacy_category cat
    ON ol.category_code = cat.category_code;

-- 6. Verify lossless reconstruction

WITH missing_rows AS (
    SELECT * FROM legacy_sales
    EXCEPT ALL
    SELECT * FROM reconstructed_sales
),
extra_rows AS (
    SELECT * FROM reconstructed_sales
    EXCEPT ALL
    SELECT * FROM legacy_sales
)
SELECT
    (SELECT COUNT(*) FROM legacy_sales)
        AS original_rows,
    (SELECT COUNT(*) FROM reconstructed_sales)
        AS reconstructed_rows,
    (SELECT COUNT(*) FROM missing_rows)
        AS missing_rows,
    (SELECT COUNT(*) FROM extra_rows)
        AS extra_rows,
    CASE
        WHEN NOT EXISTS (SELECT 1 FROM missing_rows)
         AND NOT EXISTS (SELECT 1 FROM extra_rows)
        THEN 'PASS'
        ELSE 'FAIL'
    END AS result;

-- 7. Remove temporary test objects

ROLLBACK;
