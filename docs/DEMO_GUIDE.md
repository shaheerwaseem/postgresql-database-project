# Final Demo and Oral-Exam Guide — Ladin Tickets

**Recording target:** approximately 7–8 minutes. The database lives in GitHub; no local checkout, pgAdmin instance, or laptop database is needed for this demonstration. Record your browser displaying the actual GitHub repository and **green** PostgreSQL Build Test workflow.

## Before recording

- Open the `final-development` branch in `shaheerwaseem/postgresql-database-project`. Do not modify the already submitted M2 tag.
- Open the latest green run in **Actions → PostgreSQL Build Test** and expand the steps; use real output rather than a simulated terminal.
- Open `sql/01_schema.sql`, `sql/02_functions.sql`, `sql/03_triggers.sql`, `sql/10_queries.sql`, `sql/21_security_tests.sql`, `concurrency/run.sh`, and `docs/REPORT.pdf` as browser tabs.
- Confirm the most recent run is green before describing it as verified. The public test login roles have no passwords stored in the repo.

## Suggested ~7:30-minute recording

### 00:00–00:45 — Scenario and problem
Explain: “My project is Ladin Tickets, an event-ticketing PostgreSQL database. It handles events, performances, venues, hall sections, seats, ticket categories, customer bookings, discounts, payments, refunds and ticket admission. The main requirement is that a seat cannot be sold twice for the same performance.”

Show the README counts: 22 tables, 120 performances, 2,880 physical seats, 400 bookings and 1,200 lines.

### 00:45–01:40 — Entity model and normalization
Show `docs/ER_Diagram_v2.png` and `sql/01_schema.sql`. Explain the composite PK `seat_status(performance_id, seat_id)`: seat A-01 can be sold on Friday and available on Saturday because availability is performance-specific. Explain `booking_line(booking_id,line_no)` and the uniqueness of a seat within a booking.

Mention `docs/normalization_b2.md`: a multi-valued `seats` column was decomposed from UNF to 1NF, and redundant customer/performance/event descriptors were separated for 2NF and 3NF. For B3, PS→U and U→S give 3NF but not BCNF.

### 01:40–02:55 — Positive booking workflow
Show `sql/02_functions.sql`: `hold_seats` and `confirm_booking`. A successful hold locks a booking, performance and seat rows, creates HELD history and booking lines. A confirmation validates the ten-minute window and changes HELD→SOLD through the trigger.

Show the latest CI **Build database** step and `sql/20_tests.sql` positive notices: hold and confirm, unchanged ticket snapshot, correct service-fee and VAT formula. Do not claim you manually executed the database if you used GitHub Actions.

### 02:55–03:50 — Negative business rules and history
Show `sql/03_triggers.sql`, `sql/20_tests.sql`. Explain double-hold rejection and rollback: a duplicate seat in one request causes the procedure to fail, leaving no partial booking lines. Show booking status transitions HELD→CONFIRMED→CHECKED_IN, and held/confirmed cancellation releasing inventory.

Explain `performance.seats_remaining` is reconciled with available `seat_status` rows and history keeps the audit trail for each state transition.

### 03:50–04:40 — Payment, discount and reporting
Show `ticket.booking_total` formula: `round((sum(ticket_price) - discount_amount + 10 * line_count) * 1.20, 2)`. Payments cannot exceed total, partial refunds cannot exceed accumulated payment, and price changes do not retroactively edit line prices.

Show `sql/10_queries.sql`, specifically one ranking query and the view `v_seat_availability`. The 20 query specifications include aggregations, window functions, set operations and ROLLUP.

### 04:40–05:45 — Concurrency
Open `concurrency/run.sh` and the green **Concurrency experiments** step. Explain the incorrect lost-update final count 9 versus the correct 8, a two-row deadlock from inconsistent lock order, and the promo write-skew anomaly under READ COMMITTED. Show that atomic update/ordered locks/SERIALIZABLE prevent these respective anomalies.

The two sessions use isolated `concurrency_demo` test tables, not real customer orders.

### 05:45–06:35 — Security
Show `sql/05_security.sql`, `sql/21_security_tests.sql`. Seven group roles get least-privilege access. Clerk and door staff do not read organizer commission/contract fee; finance and administrators do. The tests reject unauthorized direct writes and exercise the door-staff ticket check-in mapped to a seeded employee identity.

### 06:35–07:25 — Scale, CI and closing
Show `perf/generate_perf_data.sql`, the history test step, and the PDF report. The script appends 300,000 **synthetic** transitions in 15,000 pairs of seats × 20 transitions; it does not change live inventory. The import runs twice as an idempotency check. The GitHub Actions job recreates everything in a fresh PostgreSQL 18 service; all demonstration changes are rolled back or isolated.

Finish: “The project demonstrates data modeling, normalization, transactions, triggers, stored procedures, concurrency control and role-based privileges. The technical report documents the design decisions and limitations.”

## Oral questions with compact answers

**Why is seat status keyed by performance and seat?** The same physical seat can have different statuses for different shows; one row per pair prevents two simultaneous current statuses for the same performance.

**Why maintain both current status and history?** Current status supports fast ticketing operations; append-only history supports tracing holds/sales/releases. A transition trigger updates the current record and the remaining counter together.

**What does the ten-minute hold enforce?** Confirmation after the booking-time window is rejected; a confirmed booking must own every held seat in its lines.

**Why snapshot the price?** A later price-list edit cannot change the amount already agreed for the ticket.

**Explain service fee and VAT.** Total = (sum of snapshot prices − booking promo discount + TRY 10 per ticket) × 1.20, rounded to two decimals.

**How can two sessions oversell a seat?** If both read AVAILABLE and write independently without locks, both may believe a seat is available. A composite PK alone does not enforce transaction logic; transaction-safe row locks, state preconditions and history transitions close the race.

**Difference between READ COMMITTED and SERIALIZABLE?** READ COMMITTED permits each statement to see newly committed rows but does not prevent every cross-row predicate anomaly. SERIALIZABLE detects serialization conflicts and aborts one transaction; the caller must retry when appropriate.

**What causes a deadlock and how do you avoid it?** Two sessions take locks in opposite orders and each waits on the other. Acquire all necessary locks in a consistent order; still handle occasional deadlock errors robustly.

**Why does U→S violate BCNF in B3?** U determines S but U is not a superkey for the original relation. Because S is prime, the relation can still satisfy 3NF.

**Why use SECURITY DEFINER?** So a narrowly authorized user can call a validated procedure without getting unrestricted direct write access to underlying inventory tables. The procedure explicitly sets a safe search path.

**What does an index change?** It can reduce data-page accesses for selective predicates, but it adds storage and write overhead. The optimizer may still select sequential scans if most rows qualify.

**What happens if a procedure fails halfway?** PostgreSQL rolls back its statement/transaction, including inserted booking lines and seat history. The negative test confirms no partial holds remain.

**Does the 300k test represent real customers?** No, those are patterned synthetic seat-history transitions for volume and indexing checks. They are not new bookings.

**Can this run as a real ticketing business today?** It is a course database implementation. A real deployment needs application authentication, secured payment integration, concurrent-user load tests, robust error/retry logic and monitoring.

## Submission checklist

- Latest CI green on the intended final commit.
- `docs/REPORT.pdf` exists in the final branch and is readable.
- Final branch merged only after review; `m2` release remains untouched.
- Record and upload the actual video; place the real link in README if required.
- Create `v1.0` only after verification and before final submission.
- Be ready for the oral examination and clarify what you understand and implemented.
