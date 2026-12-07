
# B2 — Normalization of Legacy Sales

## 1. Original Relation (UNF)

Before the new system, box-office sales were
stored in a single spreadsheet.

legacy_sales(
    order_no,
    order_date,
    customer_email,
    customer_name,
    customer_city,
    performance_code,
    performance_start,
    event_code,
    event_title,
    organizer_name,
    hall_code,
    venue_city,
    seats,
    category_code,
    list_price,
    paid_price
)

The seats attribute contains multiple values.

Example:

"PAR-C12, PAR-C13, PAR-C14"

This violates First Normal Form because
the attribute contains non-atomic values.

## 2. First Normal Form (1NF)

Replace the seats attribute with seat_code.

Each row now represents one seat in an order.

Example:

| order_no | seat_code | category_code | list_price | paid_price |
|---|---|---|---|---|
| 1001 | PAR-C12 | CAT1 | 500 | 450 |
| 1001 | PAR-C13 | CAT1 | 500 | 450 |
| 1001 | PAR-C14 | CAT1 | 500 | 450 |

All other attributes remain in the relation.

### Candidate Key

(order_no, seat_code)

order_no alone is not unique because an order
can contain multiple seats.

seat_code alone is not unique because a seat
can appear in multiple orders.

The legacy system also retains cancelled orders.
Therefore, performance_code and seat_code
do not necessarily identify a unique row.

The combination of order_no and seat_code
determines every attribute in the relation.

Neither attribute can be removed from the key.

## 3. Functional Dependencies

The functional dependencies provided in
the official scenario are:

FD1:
order_no -> order_date, customer_email,
performance_code

FD2:
customer_email -> customer_name, customer_city

FD3:
performance_code -> performance_start,
event_code, hall_code

FD4:
event_code -> event_title, organizer_name

FD5:
hall_code -> venue_city

FD6:
category_code -> list_price

FD7:
(order_no, seat_code) -> category_code, paid_price

## 4. Second Normal Form (2NF)

A relation is in 2NF when it is in 1NF
and every non-prime attribute is fully
dependent on the entire candidate key.

The original 1NF relation contains partial
dependencies because order information depends
only on order_no.

To remove these dependencies, decompose
the relation into two tables.

### LegacyOrder

- order_no (PK)
- order_date
- customer_email
- customer_name
- customer_city
- performance_code
- performance_start
- event_code
- event_title
- organizer_name
- hall_code
- venue_city

### LegacyOrderLine

- order_no (PK, FK)
- seat_code (PK)
- category_code
- list_price
- paid_price

Primary key:
(order_no, seat_code)

The partial dependencies have been removed.

However, transitive dependencies still exist.

For example:

order_no -> customer_email -> customer_name

order_no -> performance_code -> event_code

category_code -> list_price

Therefore, further decomposition is required.

## 5. Third Normal Form (3NF)

A relation is in 3NF if, for every non-trivial
functional dependency X -> A, either X is a
superkey or A is a prime attribute.

The transitive dependencies are removed by
creating the following seven relations.

### LegacyCustomer

- customer_email (PK)
- customer_name
- customer_city

### LegacyEvent

- event_code (PK)
- event_title
- organizer_name

### LegacyHall

- hall_code (PK)
- venue_city

### LegacyPerformance

- performance_code (PK)
- performance_start
- event_code (FK)
- hall_code (FK)

### LegacyCategory

- category_code (PK)
- list_price

### LegacyOrder

- order_no (PK)
- order_date
- customer_email (FK)
- performance_code (FK)

### LegacyOrderLine

- order_no (PK, FK)
- seat_code (PK)
- category_code (FK)
- paid_price

Primary key:
(order_no, seat_code)

Each non-key attribute now depends on the key
of its own relation.

The relations satisfy 3NF and also BCNF
under the supplied functional dependencies.

## 6. Lossless Decomposition

A decomposition is lossless if joining the
resulting relations reconstructs the original
1NF relation without losing information or
creating additional rows.

The initial 2NF decomposition is lossless
because order_no is the common attribute
and is the key of LegacyOrder.

The remaining decompositions are also lossless
because each extracted relation is joined
using its determining key:

- customer_email identifies LegacyCustomer.
- performance_code identifies LegacyPerformance.
- event_code identifies LegacyEvent.
- hall_code identifies LegacyHall.
- category_code identifies LegacyCategory.

The original relation can be reconstructed
using the following joins:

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

## 7. Dependency Preservation

All original functional dependencies are
preserved in the decomposed relations.

| Dependency | Relation |
|---|---|
| FD1 | LegacyOrder |
| FD2 | LegacyCustomer |
| FD3 | LegacyPerformance |
| FD4 | LegacyEvent |
| FD5 | LegacyHall |
| FD6 | LegacyCategory |
| FD7 | LegacyOrderLine |

Each dependency can be enforced within its
own relation without joining other tables.

## 8. Anomalies Removed

### Insertion Anomaly

Previously, adding customer or event information
could require an existing ticket sale.

After normalization, customers and events can
be inserted independently.

### Update Anomaly

Previously, changing a customer's name or
a category's list price required updating
multiple sales rows.

After normalization, the relevant information
is stored in one relation.

### Deletion Anomaly

Previously, deleting the last order associated
with an event could remove information about
that event.

After normalization, event information is
stored independently from orders.

## 9. Additional Questions

### Why does category_code -> list_price
### no longer hold in the new system?

In the legacy system, each ticket category
had one fixed price for the entire season.

In the new system, prices depend on both
the performance and the ticket category.

For example:

| Performance | Category | Price |
|---|---|---|
| P001 | VIP | 1000 |
| P002 | VIP | 1500 |

The same category can have different prices
for different performances.

The new functional dependency is:

(performance_id, category_id) -> price

This is implemented using the price_list table.

### Why must paid_price be stored on each ticket?

BR4 requires historical ticket prices to remain
unchanged when performance price lists change.

BR5 allows bookings to receive promo discounts.

Therefore, the current list price alone cannot
reconstruct the historical price or discount
applied to a booking.

For example, a ticket originally priced at
500 TRY may later have a list price of 650 TRY.

The original booking must retain its historical
pricing information.

In the new schema, booking_line.ticket_price
stores the original ticket price.

The applied promo discount is stored separately
in booking.discount_amount, preserving the
booking's historical discount.

Together, these values allow the historical
booking total to be reconstructed without
using current prices or promo terms.

## 10. Conclusion

The original legacy relation was decomposed
from UNF into 1NF, 2NF and finally 3NF.

The resulting seven relations preserve all
supplied functional dependencies.

The decomposition is lossless and removes
insertion, update and deletion anomalies.

This exercise represents the legacy system.
The actual Ladin Tickets database uses the
revised 22-table design.
