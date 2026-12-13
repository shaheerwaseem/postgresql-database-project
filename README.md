Scenario: S4 — Event Ticketing



# CMPE 351 — PostgreSQL Database Project

## Project Overview

This project implements a PostgreSQL database for an
Event Ticketing system that manages events, venues,
performances, seats, bookings, tickets and check-ins.

## Technologies

- PostgreSQL 18
- pgAdmin 4
- GitHub
- Draw.io

## M1 — Requirements and Database Design

### Documentation

- [Requirements](docs/requirements.md)
- [ER Design](docs/er_design.md)
- [ER Diagram](docs/ER_Diagram_v2.png)
- [Editable ER Diagram](docs/ER_Diagram_v2.drawio)
- [B2 Normalization](docs/normalization_b2.md)
- [B3 Normalization](docs/normalization_b3.md)
- [B4 Normalization](docs/normalization_b4.md)
- [ER PDF](docs/ER.pdf)

### SQL Verification

- [B2 Verification Script](sql/b2_verification.sql)

To verify B2, open the SQL script in the PostgreSQL
Query Tool and execute it.

Verification results:

- Original rows: 5
- Reconstructed rows: 5
- Missing rows: 0
- Additional rows: 0
- Result: PASS

## Project Milestones

| Milestone | Deadline | Tag |
|---|---|---|
| M1 | November 29, 2026 | m1 |
| M2 | December 13, 2026 | m2 |
| Final | December 27, 2026 | v1.0 |

## Current Status

M1 and the main database implementation for M2 have been completed.

## M2 — Database Implementation

- 22 relational tables
- Primary and foreign key constraints
- Composite and alternate candidate keys
- Monetary domain constraint
- Realistic sample data
- 20 business queries
- Five database views
- Automated database build
- GitHub Actions build testing

### Sample Data

| Entity | Records |
|---|---:|
| Venues | 6 |
| Halls | 12 |
| Seats | 2880 |
| Events | 40 |
| Performances | 120 |
| Customers | 300 |
| Staff | 36 |
| Bookings | 400 |
| Booking lines | 1200 |
| Payments | 380 |
| Refunds | 30 |
| Check-ins | 660 |

### Build Instructions

Create an empty PostgreSQL database:

```bash
createdb cmpe351_event_ticketing
```

From the repository root, execute:

```bash
bash build.sh cmpe351_event_ticketing
```

Configure PGHOST, PGPORT and PGUSER as necessary for your PostgreSQL connection.

The build script resets the ticket schema, creates the tables, generates sample data, creates views and executes the business queries.

**Warning:** The build removes existing data in the ticket schema.

### Automated Verification

GitHub Actions tests the build using a fresh PostgreSQL 18 database and verifies the booking count.

### Final Milestone

The final milestone will implement stored procedures, functions, triggers, indexes, concurrency experiments, security roles and business rule tests.
