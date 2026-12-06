
# Requirements — S4 Event Ticketing

## 1. Project Overview

Ladin Tickets sells tickets for concerts, theatre plays
and film screenings through online bookings and box offices.

The company operates in six cities: Istanbul, Ankara,
Izmir, Bursa, Antalya and Eskisehir.

The database manages venues, halls, sections, seats,
events, performances, bookings, payments, refunds,
promo codes and ticket check-ins.

The PostgreSQL schema name is ticket.

## 2. Actors and Operations

| Actor | Main Operations |
|---|---|
| Box-office clerk | Create bookings, hold seats, confirm bookings and record payments |
| Door staff | Validate tickets and record check-ins |
| Event planner | Manage events, performances, price lists and usher assignments |
| Finance officer | Manage payments, refunds and organizer contract terms |
| Marketing officer | Manage promo codes and analyze ticket sales |
| Administrator | Manage database access, staff and system configuration |

Customers purchase tickets online or through box offices.

## 3. Business Rules

### BR1 — Seat Availability

Each seat has exactly one current status per performance.

The possible statuses are AVAILABLE, HELD, SOLD and BLOCKED.

A seat cannot be held or sold twice for the same
performance. The number of remaining seats cannot
be negative.

### BR2 — Booking Confirmation

A booking can be confirmed only when:

- It contains at least one booking line.
- Its hold is not older than 10 minutes.
- Every selected seat is currently HELD by that booking.

Confirmation changes all selected seats to SOLD.

### BR3 — Booking Status and Check-in

Valid booking status transitions are:

- HELD to CONFIRMED
- CONFIRMED to CHECKED_IN
- HELD to EXPIRED
- HELD to CANCELLED
- CONFIRMED to CANCELLED

Expired and cancelled bookings release their seats.

Each ticket can be checked in at most once and only
when its booking is CONFIRMED or CHECKED_IN.

The first check-in changes the booking status
to CHECKED_IN.

### BR4 — Historical Ticket Prices

Each booking line stores the ticket price at the
time of booking.

Changes to performance price lists must not change
existing booking line prices.

### BR5 — Promo Codes

A promo code can only be redeemed within its
validity period.

The number of redemption records must not exceed
the maximum number of allowed redemptions.

Each booking can use at most one promo code.

### BR6 — Seat Status History

Every seat status change must be recorded in the
seat status history.

The current status must match the latest history
record for that seat and performance.

The performance's seats_remaining value must equal
the number of AVAILABLE seats.

### BR7 — Moving a Booking

A confirmed booking can be moved to another
performance of the same event.

Each replacement seat must belong to the same
ticket category as the original seat.

All new seats become SOLD and all old seats
become AVAILABLE.

The operation must be atomic, and existing
booking line prices must remain unchanged.

### BR8 — Refunds

A booking can receive multiple partial refunds.

The total refunded amount must never exceed
the total amount paid.

### BR9 — Booking Total and Payments

The booking total is calculated as:

Subtotal = Sum of booking line prices

Service fee = Number of tickets * 10.00 TRY

Taxable amount = Subtotal - Promo discount + Service fee

VAT = Taxable amount * 0.20

Booking total = Taxable amount + VAT

The sum of payments must not exceed the booking total.

### BR10 — Deletion Rules

Referenced venues, halls, seats, events, customers
and promo codes cannot be deleted.

Deleting a performance without bookings must also
delete its price list, seat statuses and seat history.

### BR11 — Audit Logging

Changes to performance price-list prices and
organizer contract terms must be recorded in an
audit log.

The audit log records:

- Old value
- New value
- Database user
- Time of change

### BR12 — Confidential Information

Organizer commission rates and contract fees
are confidential.

Only finance officers and administrators are
allowed to read these values under the scenario's
business access rules.

Other operational roles use the organizer
directory view, which excludes these columns.

## 4. Additional Design Assumptions

- All monetary amounts are stored in TRY.
- Each venue contains one or more halls.
- Each hall contains sections.
- Each section belongs to one ticket category.
- Seats are identified within their section by
  row and seat number.
- The ticket categories are VIP, CAT1, CAT2 and CAT3.
- Each event belongs to one organizer.
- Events are concerts, theatre plays or film screenings.
- Each performance takes place in one hall.
- Each performance has a price for every ticket
  category used in its hall.
- Each booking belongs to one customer and
  one performance.
- Each booking line represents one ticket for one seat.
- Payments can be made by card, cash or gift voucher.
- Staff work at a venue or at the head office.
- Staff supervision is represented by a recursive
  relationship.
- Ushers are assigned to performance sections.
- Monetary calculations are rounded to two decimal places.

## 5. Successful Operation

A customer selects two available seats for a concert.

The system creates a booking and holds both seats.

The ticket prices are copied from the performance's
price list.

The booking total is calculated using the applicable
discount, service fees and VAT.

The booking is confirmed within 10 minutes,
and both seats become SOLD.

The payment and seat status changes are recorded.

## 6. Rejected Operation

A customer attempts to hold a seat that is already
SOLD to another booking.

The database rejects the operation.

No conflicting booking line or seat status change
is created.

## 7. Database Invariants

- Every performance seat has exactly one current status.
- Remaining seat counts are never negative.
- Current seat statuses agree with seat status history.
- Booking totals agree with their booking lines,
  discounts, service fees and VAT.
- Total payments never exceed the booking total.
- Total refunds never exceed total payments.
- Promo code redemption limits are respected.
- Each ticket can be checked in at most once.
- Historical ticket prices remain unchanged when
  price lists are updated.

## 8. Design Revision

This document updates the initial M1 requirements
to match the official S4 Ladin Tickets scenario catalog.

The original M1 submission remains preserved
under the m1 Git tag.

The revised requirements will be used for M2
and the final database implementation.
