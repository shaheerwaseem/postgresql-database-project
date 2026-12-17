# Ladin Tickets — PostgreSQL Database Design and Verification Report

**CMPE351 Database Systems · Project 03 · Scenario S4: Event Ticketing**  
**Final-development report · 17 December 2026**  
**System:** PostgreSQL 18 · **Application schema:** `ticket`

> Scope and evidence: This report describes the SQL implementation and automated checks stored in the repository. It distinguishes verified CI checks from simulations and notes outstanding design limitations. It is not a claim of production readiness.

## 1. Executive summary

Ladin Tickets sells tickets for concerts, theatre plays and film screenings via online purchases and staffed box offices. It operates six venues across six Turkish cities and must protect the integrity of per-performance seat inventory, time-limited holds, payment/refund totals, promotional limits, and one-time ticket check-ins. The implementation uses a normalized relational model, transaction-safe stored procedures, declarative integrity constraints, audit triggers, and a seven-role permissions model.

The sample model has 22 tables, 5 views, 3 user functions and 4 stored procedures. Seed data includes 6 venues, 12 halls, 2,880 physical seats, 40 events, 120 performances, 300 customers, 36 employees, 400 bookings, 1,200 booking lines, 380 payments, 30 refunds and 660 check-ins. Every performance has a status row for every seat in its hall; the corresponding inventory and history are initialized by the seed generator. The separate large-data script adds 300,000 artificial seat-history transitions without changing current seat ownership.

A GitHub Actions job builds PostgreSQL 18 in a fresh service container, executes schema/seed/functions/triggers/views/indexes/security, runs 20 query specifications and the SQL regression scripts (including booking-move rollback), checks the seat-availability view, executes a 300,000-row import twice to assess idempotence and runs two-session concurrency exercises. The user confirmed run #38 passed after the FK-RESTRICT negative-test fix.

## 2. Scope, users and assumptions

**Actors:** customers, box-office clerks, door staff, event planners, finance officers, marketing officers and administrators. Auditors are read-only observers. Staff may have a venue or belong to headquarters, may report to another staff member, and ushers are assigned to event sections.

A venue contains one or more halls; a hall contains named sections, each in a VIP/CAT1/CAT2/CAT3 price category. A physical seat is identified by section, row and number. Events have one organizer and one or more performances. Each performance uses one hall and contains a price per category. A booking belongs to one customer and one performance, comprises one or more seat-specific lines, and can have several payments and partial refunds. An online booking has no clerk, while a box-office booking does.

**Pricing assumptions:** ticket prices are snapshots at line creation; a fixed TRY 10 service fee is charged for each line; 20% VAT applies to the subtotal after the promo discount and service fees. Booking-level promotions are percentage discounts on line prices. Cancellation and expiry release held/sold seats; money refunds are distinct accounting records. Rebooking moves confirmed tickets to another performance of the same event only when all destination categories match.

**Time assumptions:** new holds expire for confirmation after ten minutes based on the database clock. Seeded data is a historical demonstration dataset, not a live commercial calendar. Test scripts use explicit transactions and roll back illustrative changes.

## 3. Logical model and keys

The 22 tables are grouped below. Individual keys and relationship cardinalities are documented in `docs/er_design.md` and `docs/ER.pdf`.

| Area | Relations and principal keys |
|---|---|
| Parties and places | organizer(organizer_id), customer(customer_id), venue(venue_id), hall(hall_id), staff(staff_id) |
| Venue topology | ticket_category(category_id), section(section_id), seat(seat_id) |
| Event inventory | event(event_id), performance(performance_id), price_list(performance_id, category_id), seat_status(performance_id, seat_id), seat_status_history(history_id) |
| Orders | booking(booking_id), booking_line(booking_id, line_no) |
| Financial and promo | payment(payment_id), refund(refund_id), promo_code(promo_code_id), promo_redemption(redemption_id) |
| Admission and allocation | check_in(booking_id, line_no), usher_assignment(staff_id, performance_id) |
| Oversight | audit_log(audit_id) |

The model expresses many-to-many associations via composite-key tables: `price_list` connects performance and category, and `usher_assignment` connects ushers and performances. `booking_line` is dependent on its parent booking and keyed by (booking_id, line_no), with an alternate uniqueness constraint on (booking_id, seat_id). `staff.supervisor_id` implements a recursive relationship. `event` implements a total, disjoint specialization by `event_kind` and a CHECK constraint mandating matching subtype columns for CONCERT, THEATRE or CINEMA.

Foreign keys use explicit update/delete behavior. Referenced customers, venues and events are protected against unsafe deletion, while a performance without bookings can cascade removal of its dependent price lists, seat states and historical states. A numeric money domain prevents negative organizer contract fees; price, amount and quantity checks constrain other monetary and inventory fields.

## 4. Relational normalization

**B2, legacy order export.** The original `legacy_sales` export stored a comma-separated seats field, violating 1NF. Splitting this into atomic rows identifies the composite candidate key (order_no, seat_code). Partial dependencies are removed into order/header and line relations for 2NF; transitive dependencies through customer_email, performance_code, event_code, hall_code and category_code are moved into referenced lookup relations for 3NF. The reconstruction exercise in `sql/b2_verification.sql` records five original rows, five reconstructed rows, zero missing rows and zero extras.

**B3, 3NF but not BCNF.** In the teaching relation `usher_assignment(P,S,U)`, dependencies PS→U and U→S give candidate keys PS and PU. Every attribute is prime, so U→S is valid under 3NF but violates BCNF because U is not a superkey. Decomposing into `usher_section(U,S)` and `performance_usher(P,U)` is lossless but does not preserve the constraint PS→U without an additional validation rule. This is a normalization exercise rather than a claim that the implemented operational usher_assignment enforces U→S.

**B4.** Examples and keys for `booking_line`, `price_list`, `seat` and `customer` are discussed in `docs/normalization_b4.md`. The application primarily uses normalized associations; the current `performance.seats_remaining` counter and `booking.total_amount` are explicitly denormalized, trigger-maintained materializations to improve operational reads.

## 5. Business rules and enforcement design

| Rule | Enforcement mechanism | Test or verification |
|---|---|---|
| BR1 — exclusive seat state and nonnegative inventory | composite PK, seat-status transition trigger and performance row lock | duplicate-hold negative test; current counter vs availability view |
| BR2 — held seats and ten-minute confirmation | booking-state trigger, procedures, booking-line checks | valid hold/confirm, empty and stale-hold tests |
| BR3 — limited booking transitions and one-time check-in | state trigger, check-in PK, check-in triggers | schema constraint; state checks; further end-to-end admission tests recommended |
| BR4 — frozen per-line ticket price | line insertion snapshot, no retroactive price propagation | change price list and assert old line price unchanged |
| BR5 — valid promo period, capacity and one per booking | promotion lock, range checks and unique booking redemption | FK/unique constraints; concurrent promo simulation |
| BR6 — complete transition history and availability | append-only transition entry point and counter maintenance | baseline inventory query and large-history latest-state assertions |
| BR7 — all-or-nothing same-event booking move | `move_booking` stored procedure inside caller transaction | implementation; same-event/category rollback tests should be extended |
| BR8 — cumulative refunds ≤ cumulative payments | serialized financial triggers | attempted over-refund rejected |
| BR9 — service fee, VAT and payment cap | `booking_total`, total refresh, payment triggers | total arithmetic and excess-payment tests |
| BR10 — restricted deletion and dependent cascade | explicit FKs and ON DELETE rules | negative referenced-customer deletion test |
| BR11 — organizer/price change audit | AFTER UPDATE audit triggers with JSON old/new | price-change audit test |
| BR12 — organizer terms limited to finance/admin | organizer table privileges; public directory view | seven-role permission tests |

A constraint or rollback test proves the specified path for the tested case, not all possible adversarial direct writes. The schema owner is trusted. Application-level permissions must not grant direct seat/history writes to untrusted roles.

## 6. Core SQL interface

**Functions in `sql/02_functions.sql`:**

1. `ticket.seat_map(performance_id)`: seat identity, section, ticket category, current category price and current status.
2. `ticket.booking_total(booking_id)`: (sum of ticket snapshots − booking discount + TRY 10 × number of tickets) × 1.20, rounded to two decimal places.
3. `ticket.promo_uses_left(promo_code_id)`: remaining permitted uses, never negative.

**Procedures:**

1. `ticket.hold_seats(booking_id, seat_ids[])` locks the booking/performance, inspects selected seats in deterministic order, inserts HELD history transitions and the matching booking lines.
2. `ticket.confirm_booking(booking_id)` changes a valid held booking to CONFIRMED; the state trigger sells all held seats or rejects the transaction.
3. `ticket.check_in_ticket(booking_id, line_no, gate)` records a ticket scan using a door-staff identity mapped to the SQL session user.
4. `ticket.move_booking(booking_id, new_performance_id, new_seat_ids[])` checks event/category compatibility, holds and sells destination seats, releases old seats and updates the booking atomically.

Security-definer procedures have an explicit safe search path. Their callers require EXECUTE rather than unrestricted DML to the state tables. SQL functions have STABLE volatility where they read relational state. `sql/03_triggers.sql` implements the current-state transition handler, status validation, snapshots/totals, check-in checks, financial limits, promo validation and auditing.

## 7. Queries and views

`sql/10_queries.sql` supplies twenty numbered business questions. Two questions demonstrate alternative formulations; the file therefore executes twenty-two SELECT statements in total.

| Query range | Technique and use |
|---|---|
| Q1–Q4 | joins, grouping, anti-joins and time-based sales aggregation |
| Q5–Q8 | top-N ranking, above-average clerks, dormant events and total reconciliation |
| Q9–Q12 | usher capacity, category price comparisons, supervisor hierarchy and promo utilization |
| Q13–Q16 | time-to-book, division, set operators and revenue ROLLUP |
| Q17–Q20 | sale-window percentage, ABC revenue segmentation, running history inventory and late admissions |

The views are `v_seat_availability`, `v_open_bookings` (updatable with LOCAL CHECK OPTION), `v_monthly_sales`, `v_booking_balance` and `v_organizer_directory`. The CI workflow verifies view counts, reconciles current availability and exercises a rejected update through `v_open_bookings`.

Some demonstration queries intentionally return zero rows because the seed has no applicable exceptional case: insufficient December usher coverage, highly utilized promo codes and certain universal usher assignments. A zero-row result is not itself a SQL failure.

## 8. Index selection and execution plans

The index analysis in `sql/07_indexes.sql` runs `EXPLAIN (ANALYZE, BUFFERS)` before and after index creation, with `ANALYZE` on the seeded tables. It demonstrates four index strategies:

| Index | Definition | Purpose |
|---|---|---|
| `booking_customer_idx` | booking(customer_id) | customer-order lookup / foreign-key access |
| `history_performance_time_idx` | seat_status_history(performance_id, changed_at) | performance-scoped chronological history |
| `booking_held_time_idx` | booking(booking_time) WHERE status='HELD' | selective expired-hold searches |
| `customer_lower_email_idx` | customer(lower(email)) | case-insensitive e-mail filtering |

The accompanying broad booking query illustrates why PostgreSQL may prefer a sequential scan when most rows qualify. The chosen plan depends on table cardinality, statistics, cache state and cost estimates. The CI job checks execution succeeds; it does not assert a fixed execution time or a particular plan. For a fair benchmark, collect the logged BUFFERS and timings on the same dataset and compare multiple runs rather than inventing latency improvements.

## 9. Large-data history experiment

The separate `perf/generate_perf_data.sql` runs after the main build in GitHub Actions. It selects 15,000 seeded performance/seat pairs and appends 20 synthetic transitions per pair, alternating AVAILABLE→BLOCKED and BLOCKED→AVAILABLE, yielding **300,000 additional rows** in `ticket.seat_status_history`. Current live seat states and remaining-seat counters are not changed by this offline historical import.

This is deliberately a benchmark/history backfill. To avoid repeating operational side effects, the history table's user trigger is disabled for the isolated import transaction and re-enabled before commit. Row-count and latest-current-state assertions run afterward; `ANALYZE` updates planner statistics. GitHub Actions executes the import twice to verify it does not duplicate the benchmark rows. Do not use this trigger-bypass approach for online application writes or with concurrent application traffic.

The added sample is synthetic and patterned, so it is suitable for volume and index tests, not for claims about actual sales behavior. The initial unmodified history continues to represent original seeded business activity.

## 10. Concurrency and isolation experiments

Two independent `psql` sessions are launched in `concurrency/run.sh` against disposable `concurrency_demo` tables. The harness removes those tables on exit.

**Lost update.** Two sessions read an original remaining count of 10, each later writing the value 9; the count becomes 9 although two seats were decremented. The correction uses `UPDATE ... SET remaining=remaining-1`, which locks/rechecks the row, resulting in 8.

**Deadlock.** Session A locks seats 1 then 2; B locks seats 2 then 1. PostgreSQL detects the wait cycle and aborts one transaction. In the corrected version both sessions acquire locks ordered by ID, so they serialize without a deadlock.

**Write skew / capacity check.** Two sessions both observe zero promo redemptions under READ COMMITTED and insert different rows, exceeding a one-use policy. Under SERIALIZABLE, PostgreSQL rejects one transaction with a serialization failure, leaving one row. Production code instead also uses a `SELECT ... FOR UPDATE` lock on the promo definition; a retry strategy is required for serializable failures.

The GitHub Actions scripts assert each expected outcome, including the anticipated error cases. This establishes the simulated two-session anomaly and prevention, not a load test of the production booking procedures.

## 11. Permissions and auditing

Seven NOLOGIN group roles exist: `ticket_admin`, `box_office_clerk`, `door_staff`, `event_planner`, `finance_officer`, `marketing_officer` and `auditor`. The schema denies PUBLIC privileges; explicit GRANTs provide scoped SELECT, INSERT and EXECUTE rights. Finance and admins can read organizer commission and contract fee; others see a directory without those fields. The auditor can inspect transactions and historical state but cannot write booking rows.

`sql/21_security_tests.sql` exercises all role identities with `SET ROLE`, including negative privilege cases and positive finance/admin reads. `audit_log` stores the changed table/key, old and new JSON and the effective session identity for price-list and organizer contractual edits.

The final development scripts provide two demo LOGIN identities (`staff1` and `staff13`) mapped to seeded staff and member roles. They have **no passwords in the repository**; an administrator must configure authentication for actual external connections. The permission tests now exercise a door-staff login and call `check_in_ticket`. The wider staff/login identity mapping still requires deployment-specific configuration.

## 12. Test design and observed CI results

The primary command is `bash build.sh <empty_database_name>`, which drops/rebuilds **only the `ticket` schema**, not unrelated database schemas. Within a CI database the runner invokes the schema, seed, functions, triggers, views, indexes, roles, twenty query specifications and rollback-based business/security tests.

Representative positive tests include a held-to-confirmed sale, accurate available-seat decrement, historical price stability, the total formula and price-change audit creation. Negative tests include duplicate seat holds, empty or expired confirmation, excess payment, refund without funding, referenced-customer deletion and unauthorized data modification. SQL blocks signal failures explicitly when an illegal operation succeeds unexpectedly.

**Evidence:** GitHub Actions workflow `PostgreSQL Build Test`, run #38, completed successfully on commit `6503aef51945acf6c27bb0b5c329af2360861097`, as reported in the project conversation. That commit corrected a negative-test handler to accept SQLSTATE 23001 (RESTRICT violation) as well as SQLSTATE 23503 (foreign-key violation). The database constraint was correctly protecting the customer even before the test was corrected.

Do not treat the Node.js 20 runner deprecation warning as a PostgreSQL error. Reported green tests are validation evidence for this commit and seed, not proof that every untested input case is safe.

## 13. Reproduction commands and delivery

**Automated online route:** GitHub → Actions → PostgreSQL Build Test → latest run on `final-development` → Build database, Verify bookings, Verify view check option, Query results, Verify large history dataset, Concurrency experiments.

**CLI route for a reviewer with PostgreSQL installed:**

```sh
createdb cmpe351_event_ticketing
bash build.sh cmpe351_event_ticketing
# Optional: independent large dataset / benchmark
psql -v ON_ERROR_STOP=1 -d cmpe351_event_ticketing -f perf/generate_perf_data.sql
# Optional: isolated two-client anomaly demonstrations
bash concurrency/run.sh cmpe351_event_ticketing
```

The `build.sh` invocation recreates the ticket schema and overwrites its current data. Do not run it against a database whose `ticket` schema must be retained.

Deliverables: `docs/requirements.md`, `docs/er_design.md`, editable and image ER diagrams, `docs/ER.pdf`, B2/B3/B4 normalization writeups, `docs/REPORT.md` and generated `docs/REPORT.pdf`, `sql/` scripts, `perf/` data generator, `concurrency/` session scripts and GitHub Actions logs. A demonstration video and oral defense are still student-presented deliverables; this report does not imply a video has been recorded or a final release tag published.

## 14. Known limitations and recommended improvements

1. Some invariants are enforced by stored-procedure discipline plus privileges rather than by constraints covering every possible privileged direct UPDATE/DELETE. Additional triggers should guard booking-line edits, payment deletion and materialized total tampering if access is broadened.
2. Promo discount is refreshed at redemption and, after the final-development regression fix, whenever an additional held booking line is inserted. The test validates both the recomputed discount and booking total. Direct line UPDATE/DELETE by privileged roles remains outside that tested path.
3. Booking moves depend on same-event/category validation and transaction atomicity; the dedicated `sql/22_move_tests.sql` now exercises a failure during the second destination seat, verifies rollback of the first destination seat, and checks a successful two-seat transfer. Seat swaps and other privileged direct updates remain potential edge cases.
4. Role privileges for planners, marketing and finance are intentionally narrow. Workflow-specific write rights should be added through audited, validated procedures rather than broad direct table grants.
5. Current-seating history after an offline 300,000-row import must be compared by changed_at/history_id; the import is not an online seat transition service.
6. The benchmark data generator creates repeated patterned transitions. It does not simulate realistic customer demand, physical seat degradation or seasonal ticket demand.
7. Serializability and ordered locks manage only transaction anomalies covered by their transaction scope; real applications also need retry behavior, timeouts and connection-pool sizing.
8. This repository demonstrates PostgreSQL behavior, not a hosted ticket-sales application. No payment gateway, web interface, independent identity provider, end-user authentication or live door scanner is provided.

## 15. AI assistance and ownership

GitHub commit history identifies when SQL, tests and documentation were added. Automated assistance was used to help generate, debug and document portions of the project. The student remains responsible for verifying the files, understanding schema/procedure behavior, complying with course AI-usage rules, and personally presenting the demonstration and oral defense.

## Appendix — file manifest

- `build.sh` — clean deterministic database build.
- `sql/00_reset.sql`, `01_schema.sql`, `06_seed.sql` — schema and seeded baseline.
- `sql/02_functions.sql` — 3 functions and 4 procedures.
- `sql/03_triggers.sql` — business and audit triggers.
- `sql/04_views.sql` — 5 reporting/operational views.
- `sql/05_security.sql`, `21_security_tests.sql` — roles, grants and permission checks.
- `sql/07_indexes.sql` — index creation and EXPLAIN comparisons.
- `sql/10_queries.sql` — 20 numbered business questions.
- `sql/20_tests.sql` — rolled-back positive/negative rule tests.
- `perf/generate_perf_data.sql` — synthetic 300,000-row transition workload.
- `concurrency/setup.sql`, `run.sh`, `g2_*_session_{a,b}.sql` — simulated concurrent schedules.
