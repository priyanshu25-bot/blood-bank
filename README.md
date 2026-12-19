# Blood Bank Management System (DBMS Project — MySQL 8.0)

A normalized relational database project for managing donors, donations, blood units, lab screening tests, hospitals, patients, blood requests, and staff across blood banks.

**Author:** Priyanshu Singh  
**Roll No.:** `2510992629`  
**Primary Database:** MySQL 8.0+ (MySQL Workbench)

---

## Project Phases

| Phase | Topic | Documentation |
| --- | --- | --- |
| Phase 1 | Problem Statement, Scope & Objectives *(reconstructed from Phases 2–4)* | [docs/phase1_overview.md](docs/phase1_overview.md) |
| Phase 2 | ER Design, Relationships & Relational Schema | [docs/phase2_er_design.md](docs/phase2_er_design.md) |
| Phase 3 | Functional Dependencies, Normalization (1NF → BCNF) & Verification | [docs/phase3_normalization.md](docs/phase3_normalization.md) |
| Phase 4 | Cursors, Stored Procedures, Functions, Triggers & Exception Handling | [docs/phase4_stored_programs.md](docs/phase4_stored_programs.md) |

> **Note:** The original Phase 1 PDF was not attached when assembling this repository, so [docs/phase1_overview.md](docs/phase1_overview.md) is a concise summary reconstructed from Phases 2–4.

---

## Entity-Relationship Diagram

```mermaid
erDiagram
    BLOOD_GROUP ||--o{ DONOR : classifies
    BLOOD_GROUP ||--o{ BLOOD_UNIT : classifies
    BLOOD_GROUP ||--o{ PATIENT : classifies
    BLOOD_GROUP ||--o{ BLOOD_REQUEST : requests
    BLOOD_BANK ||--o{ DONATION : receives
    BLOOD_BANK ||--o{ STAFF : employs
    DONOR ||--o{ DONATION : makes
    DONATION ||--o{ BLOOD_UNIT : produces
    PATIENT ||--o{ BLOOD_REQUEST : places
    HOSPITAL ||--o{ BLOOD_REQUEST : submits
    BLOOD_UNIT ||--o{ TEST : undergoes
    BLOOD_REQUEST ||--o{ REQUEST_UNIT : allocates
    BLOOD_UNIT ||--o{ REQUEST_UNIT : assigned_to
```

All 11 tables are implemented in [`sql/01_schema.sql`](sql/01_schema.sql) with `PRIMARY KEY`, `AUTO_INCREMENT`, `UNIQUE`, `CHECK`, and `FOREIGN KEY` constraints (`ON DELETE RESTRICT` for core tables, `ON DELETE CASCADE` for `Request_Unit`).

---

## Repository Structure

```text
.
├── .gitignore
├── README.md
├── sql/
│   ├── 01_schema.sql            # DDL for database blood_bank_management (11 tables)
│   ├── 02_sample_data.sql       # Seeded dataset (16 blood units, relative dates)
│   ├── 03_queries_verify.sql    # Phase 3 JOIN & integrity verification queries
│   ├── 04_stored_programs.sql   # Phase 4: 2 cursors, 2 procedures, 2 functions, 2 triggers
│   └── 05_demo_tests.sql        # Sequential test script for all 8 stored programs
├── docs/
│   ├── phase1_overview.md
│   ├── phase2_er_design.md
│   ├── phase3_normalization.md
│   └── phase4_stored_programs.md
└── demo/
    └── run_sqlite_demo.py       # Optional zero-dependency local SQLite preview
```

---

## Quick Start (MySQL 8.0 / MySQL Workbench)

Run the SQL scripts in order inside MySQL Workbench:

1. [`sql/01_schema.sql`](sql/01_schema.sql) — creates `blood_bank_management` and all 11 tables.
2. [`sql/02_sample_data.sql`](sql/02_sample_data.sql) — inserts sample data using relative dates (`CURDATE()`), so tests stay valid regardless of when you run them.
3. [`sql/03_queries_verify.sql`](sql/03_queries_verify.sql) — checks table row counts and runs the Phase 3 JOIN verification queries.
4. [`sql/04_stored_programs.sql`](sql/04_stored_programs.sql) — creates all 8 stored programs (cursors, procedures, functions, triggers).
5. [`sql/05_demo_tests.sql`](sql/05_demo_tests.sql) — runs all 8 stored programs sequentially against the seeded dataset. Error-triggering tests (`SIGNAL SQLSTATE '45000'`, Error Code `1644`) are commented out so the script runs cleanly end-to-end; uncomment them one at a time to observe each rejection.

---

## Optional Local Preview (SQLite)

If you do not have MySQL Server running locally, you can run a zero-dependency Python 3 preview that mirrors the 11-table schema, seeded data, JOIN queries, and real database triggers in an in-memory SQLite database:

```bash
python demo/run_sqlite_demo.py
```

> **Note:** MySQL 8.0 in `sql/` is the primary implementation. `demo/run_sqlite_demo.py` is only a lightweight local preview.

---

## Implementation Notes

- **Completed PDF-truncated procedure tails:** Two procedure definitions in the Phase 4 PDF were slightly cut off at page breaks. In [`sql/04_stored_programs.sql`](sql/04_stored_programs.sql), both tails are cleanly completed:
  - `check_low_blood_stock`: returns `SELECT blood_group, available_units, stock_status FROM temp_stock_alert;` and drops the temporary table.
  - `issue_blood_unit`: verifies a passed lab test and non-issued status, inserts/updates `Request_Unit`, marks `Blood_Unit` as `'issued'`, updates `Blood_Request.status` (`'fulfilled'` / `'partially_fulfilled'`), and commits.
- **Sequential test unit IDs:** The single seeded dataset contains 16 blood units (`1–12` available and tested, `13–14` expired, `15–16` quarantined and untested) so that the stock-count report table AND all 8 stored-program tests run sequentially without conflicting. Trigger tests therefore use **`unit_id = 15`** (pass test) and **`unit_id = 16`** (blocked-issue test) instead of the PDF's `11`/`12`, and `add_donation_and_unit` creates **`unit_id = 17`**.
