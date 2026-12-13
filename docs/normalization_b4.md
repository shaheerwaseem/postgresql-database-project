
# B4 — Normalization of the Actual Database

## 1. Overview

This section examines four relations from
the revised Ladin Tickets database design.

The objective is to identify their functional
dependencies and demonstrate that they satisfy
Boyce-Codd Normal Form (BCNF).

A relation satisfies BCNF when every determinant
of a non-trivial functional dependency is a
superkey.

## 2. BookingLine


An additional candidate key is (booking_id, seat_id), enforced by a UNIQUE constraint.

This prevents the same seat from appearing more than once within a booking.

Additional functional dependency:

(booking_id, seat_id) → line_no, ticket_price

Both determinants are candidate keys. Therefore, BOOKING_LINE remains in BCNF.



### Relation

booking_line(
    booking_id,
    line_no,
    seat_id,
    ticket_price
)

### Primary Key

(booking_id, line_no)

### Functional Dependencies

(booking_id, line_no) -> seat_id, ticket_price

### Explanation

A booking may contain multiple tickets.

Each line number identifies a ticket within
a particular booking.

Neither booking_id nor line_no alone can
identify a booking line.

The ticket price is stored at the time of
booking according to BR4.

seat_id does not determine ticket_price
because the same seat may be sold for different
prices across different performances or bookings.

### BCNF Verification

The determinant (booking_id, line_no)
is a candidate key.

There are no additional non-trivial functional
dependencies with non-superkey determinants
under the proposed business rules.

Therefore, booking_line satisfies BCNF.

## 3. PriceList

### Relation

price_list(
    performance_id,
    category_id,
    price
)

### Primary Key

(performance_id, category_id)

### Functional Dependencies

(performance_id, category_id) -> price

### Explanation

Each performance has one price for each
ticket category used in its hall.

performance_id alone does not determine
price because a performance can have
multiple ticket categories.

category_id alone does not determine
price because different performances
can have different prices for the same
ticket category.

The price depends on the complete
composite key.

### BCNF Verification

The determinant (performance_id, category_id)
is a candidate key.

Every non-trivial functional dependency
has a superkey as its determinant.

Therefore, price_list satisfies BCNF.

## 4. Seat

### Relation

seat(
    seat_id,
    section_id,
    row_label,
    seat_number
)

### Primary Key

seat_id

### Alternative Candidate Key

(section_id, row_label, seat_number)

### Functional Dependencies

seat_id -> section_id, row_label, seat_number

(section_id, row_label, seat_number) -> seat_id

### Explanation

Each seat has a unique integer identifier.

A seat can also be identified naturally
by its section, row label and seat number.

The same row label and seat number may
appear in different sections.

A unique constraint on the natural identifier
prevents duplicate seats within a section.

### BCNF Verification

Both determinants are candidate keys.

Neither functional dependency violates BCNF.

Therefore, seat satisfies BCNF.

## 5. Customer

### Relation

customer(
    customer_id,
    name,
    email,
    phone,
    city
)

### Primary Key

customer_id

### Alternative Candidate Key

email

### Functional Dependencies

customer_id -> name, email, phone, city

email -> customer_id, name, phone, city

### Explanation

Each customer has a unique customer_id.

Email addresses are required and unique.

Customer names, phone numbers and cities
are not assumed to be unique.

Customer information is stored independently
from bookings to avoid repeated customer data.

### BCNF Verification

Both customer_id and email are candidate keys.

Every non-trivial functional dependency
has a superkey as its determinant.

Therefore, customer satisfies BCNF.

## 6. Summary

| Relation | Primary Key | Alternative Candidate Key | Normal Form |
|---|---|---|---|
| booking_line | booking_id, line_no | None | BCNF |
| price_list | performance_id, category_id | None | BCNF |
| seat | seat_id | section_id, row_label, seat_number | BCNF |
| customer | customer_id | email | BCNF |

## 7. Normalization and Historical Data

The booking_line relation stores historical
ticket prices independently from price_list.

This is necessary because changes to current
prices must not affect existing bookings.

Storing the historical ticket price does not
violate BCNF because the price belongs to
the individual booking line.

Some other relations contain deliberately
stored derived values.

Examples include:

- performance.seats_remaining
- booking.total_amount

These values are maintained for operational
efficiency and are required by the business rules.

Triggers and procedures will maintain their
consistency with the underlying records.

## 8. Conclusion

All four examined relations satisfy BCNF
under the functional dependencies identified
in the proposed database design.

The design minimizes unnecessary redundancy
and reduces insertion, update and deletion
anomalies while preserving historical
ticket pricing information.
