
# ER Design — S4 Event Ticketing

## 1. Overview

This revised ER design follows the official S4
Ladin Tickets scenario.

The design contains 22 tables, including junction
tables for many-to-many relationships.

All database objects belong to the ticket schema.

## 2. Entities and Attributes

### Organizer
- organizer_id (PK)
- name
- email
- phone
- commission_rate
- contract_fee

### Customer
- customer_id (PK)
- name
- email (Unique)
- phone
- city

### Venue
- venue_id (PK)
- name
- city
- address

### Hall
- hall_id (PK)
- venue_id (FK)
- name
- capacity

### TicketCategory
- category_id (PK)
- category_code (Unique)
- description

### Section
- section_id (PK)
- hall_id (FK)
- category_id (FK)
- name

### Seat
- seat_id (PK)
- section_id (FK)
- row_label
- seat_number

Natural identifier:
(section_id, row_label, seat_number)

### Event
- event_id (PK)
- organizer_id (FK)
- title
- description
- event_kind
- artist
- genre
- playwright
- director
- age_limit
- film_title
- language
- subtitled

### Performance
- performance_id (PK)
- event_id (FK)
- hall_id (FK)
- start_time
- end_time
- seats_remaining

### PriceList
- performance_id (PK, FK)
- category_id (PK, FK)
- price

### Staff
- staff_id (PK)
- venue_id (FK, nullable)
- supervisor_id (FK, nullable)
- name
- email
- staff_role

### Booking
- booking_id (PK)
- customer_id (FK)
- performance_id (FK)
- clerk_id (FK, nullable)
- booking_time
- confirmed_at
- status
- sales_channel
- discount_amount
- total_amount

### BookingLine
- booking_id (PK, FK)
- line_no (PK)
- seat_id (FK)
- ticket_price

### SeatStatus
- performance_id (PK, FK)
- seat_id (PK, FK)
- booking_id (FK, nullable)
- status

### SeatStatusHistory
- history_id (PK)
- performance_id (FK)
- seat_id (FK)
- booking_id (FK, nullable)
- old_status
- new_status
- changed_at

### Payment
- payment_id (PK)
- booking_id (FK)
- amount
- payment_method
- payment_time

### Refund
- refund_id (PK)
- booking_id (FK)
- amount
- refund_time
- reason

### PromoCode
- promo_code_id (PK)
- code (Unique)
- discount_percent
- valid_from
- valid_until
- max_redemptions

### PromoRedemption
- redemption_id (PK)
- promo_code_id (FK)
- booking_id (FK, Unique)
- redeemed_at

### CheckIn
- booking_id (PK, FK)
- line_no (PK, FK)
- staff_id (FK)
- checkin_time
- gate

### UsherAssignment
- staff_id (PK, FK)
- performance_id (PK, FK)
- section_id (FK)

### AuditLog
- audit_id (PK)
- table_name
- record_key
- old_value
- new_value
- changed_by
- changed_at

## 3. Relationships and Participation

T = Total participation
P = Partial participation

| Entity A | Entity B | Cardinality | A | B |
|---|---|---|---|---|
| Organizer | Event | 1:N | P | T |
| Venue | Hall | 1:N | T | T |
| Hall | Section | 1:N | T | T |
| Section | Seat | 1:N | T | T |
| TicketCategory | Section | 1:N | P | T |
| Event | Performance | 1:N | T | T |
| Hall | Performance | 1:N | P | T |
| Customer | Booking | 1:N | P | T |
| Performance | Booking | 1:N | P | T |
| Staff | Booking | 1:N | P | P |
| Booking | BookingLine | 1:N | P | T |
| Seat | BookingLine | 1:N | P | T |
| Booking | Payment | 1:N | P | T |
| Booking | Refund | 1:N | P | T |
| PromoCode | PromoRedemption | 1:N | P | T |
| Booking | PromoRedemption | 1:1 | P | T |
| BookingLine | CheckIn | 1:1 | P | T |
| Staff | CheckIn | 1:N | P | T |
| Venue | Staff | 1:N | P | P |
| Staff | Staff | 1:N | P | P |
| Performance | SeatStatus | 1:N | T | T |
| Seat | SeatStatus | 1:N | P | T |
| Booking | SeatStatus | 1:N | P | P |
| SeatStatus | SeatStatusHistory | 1:N | T | T |
| Booking | SeatStatusHistory | 1:N | P | P |
| Section | UsherAssignment | 1:N | P | T |

## 4. Weak Entities

### BookingLine

A booking line cannot exist without its booking.

Its partial key is line_no.

Its complete primary key is:

(booking_id, line_no)

The relationship between Booking and BookingLine
is an identifying relationship.

### Seat

A seat is identified within its section using
its row label and seat number.

Its natural identifier is:

(section_id, row_label, seat_number)

An integer seat_id is introduced as a surrogate
primary key to support the required procedures
that accept integer arrays of seat identifiers.

The natural identifier remains a unique constraint.

## 5. Many-to-Many Relationships

### Performance and TicketCategory

Cardinality: M:N

Performance participation: Total
TicketCategory participation: Partial

Relationship attribute: price

Mapped to the PriceList junction table.

Primary key:
(performance_id, category_id)

Each performance has a price for every ticket
category used in its hall.

### Staff and Performance

Cardinality: M:N

Staff participation: Partial
Performance participation: Partial

Relationship attribute: section_id

Mapped to the UsherAssignment junction table.

Primary key:
(staff_id, performance_id)

Each assigned usher works in one section
during a particular performance.

The assigned section must belong to the
performance's hall.

## 6. Recursive Relationship

Staff supervises Staff.

A staff member may have zero or one supervisor.

A supervisor may supervise multiple staff members.

This is a recursive 1:N relationship.

It is implemented using supervisor_id as a
self-referencing foreign key.

A staff member cannot supervise themselves.

## 7. Event Specialization

Event is the supertype.

The three subtypes are:

### Concert
- artist
- genre

### Theatre Play
- playwright
- director
- age_limit

### Film Screening
- film_title
- language
- subtitled

The specialization is total and disjoint.

Every event belongs to exactly one subtype.

### Mapping Decision

All event types are stored in a single Event table.

The event_kind attribute identifies the subtype:

- CONCERT
- THEATRE
- CINEMA

Subtype-specific attributes are nullable when
they do not apply to the selected event kind.

CHECK constraints enforce the appropriate
attributes for each event kind.

Separate subtype tables were considered.

The single-table approach was selected because
the three event types share most attributes
and the number of subtype-specific attributes
is small.

This simplifies queries and avoids unnecessary joins.

## 8. ER-to-Relational Mapping

- Regular entities become individual tables.
- One-to-many relationships use foreign keys.
- One-to-one relationships use unique foreign keys
  or shared primary keys.
- BookingLine uses a composite primary key.
- Seat uses a surrogate primary key with a
  unique natural identifier.
- Many-to-many relationships become junction tables.
- Staff supervision uses a self-referencing foreign key.
- Event specialization uses a discriminator column
  and subtype-specific CHECK constraints.
- CheckIn references BookingLine through a
  composite foreign key.

## 9. Integrity and Design Decisions

- Each seat must belong to the hall of its performance.
- Each booking line must reference a valid seat
  for its booking's performance.
- A performance and seat combination has only
  one current seat status.
- Cancelled and expired bookings retain their
  historical booking lines.
- Released seats may be booked again.
- Historical ticket prices are stored independently
  from the current price list.
- Each booking can redeem at most one promo code.
- Each booking line can have at most one check-in.
- Organizer contract terms are confidential.
- Audit records preserve old and new values.
- Staff without an assigned venue work at head office.
- Online bookings do not require a box-office clerk.
- A HELD booking may temporarily contain no lines,
  but confirmation requires at least one line.
- Current seat statuses and remaining seat counts
  must remain consistent with the status history.

Cross-table business rules that cannot be enforced
using ordinary constraints will be implemented
using procedures, triggers and transaction controls.

## 10. Design Revision

This design replaces the initial M1 design with
a revised model based on the official S4 catalog.

The original M1 submission remains preserved
under the m1 Git tag.

This revised design will be used for M2 and
the final implementation.
