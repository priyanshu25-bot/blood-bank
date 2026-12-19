# Phase 1 — Project Overview & Scope

> **Note:** The original Phase 1 PDF was not provided when building this repository. This overview is a concise reconstruction based on the Phase 2–4 submissions.

## Problem Statement

Blood banks often struggle to track donor eligibility, unit expiry dates, lab screening results, and hospital blood requests reliably using spreadsheets or manual registers. Mistakes such as issuing untested or expired units, mismatching blood groups, or allowing an ineligible donor to donate too soon pose serious safety risks.

The **Blood Bank Management System** solves this by modeling the full workflow in a normalized MySQL 8.0 relational database with strict constraints, automated expiry/stock checks, and transactional stored programs.

## Objectives

1. **Maintain accurate records** for blood groups, blood banks, donors, donations, blood units, patients, hospitals, blood requests, staff, lab tests, and unit allocations.
2. **Enforce data integrity** using primary keys, foreign keys, `UNIQUE`, and `CHECK` constraints (e.g., valid blood groups, positive quantities, `expiry_date > collection_date`).
3. **Eliminate redundancy and anomalies** through systematic normalization from 1NF to BCNF.
4. **Automate core safety checks** using MySQL cursors, stored procedures, functions, triggers, and exception handling.

## Scope

**Included in this project:**
- Donor registration and eligibility checking (age `18–65` and minimum `90`-day gap between donations)
- Donation logging and automatic creation of quarantined blood units (42-day expiry)
- Lab test recording that automatically transitions blood units out of quarantine (`pass` → `available`, `fail` → `discarded`)
- Blood inventory tracking and low-stock / expiry reporting
- Hospital blood request management and safe unit issuing with blood-group matching
- Staff assignment to blood banks

**Out of scope:**
- Web/mobile frontend UI, authentication, billing, and real-time notification services.

## Typical Workflow & User Roles

| Role | Responsibility |
| --- | --- |
| **Blood Bank Staff / Receptionist** | Registers donors, records donations, logs hospital requests. |
| **Lab Technician** | Records screening results in `Test`, releasing passed units or discarding failed ones. |
| **Inventory / Blood Bank Manager** | Runs expiry updates, checks low-stock alerts, oversees unit allocation and issue. |
| **Hospital Representative** | Submits patient blood requests specifying blood group and quantity. |

```text
Donor registers → Donation logged → Blood_Unit created ('quarantined')
→ Lab Test recorded ('pass' → 'available' | 'fail' → 'discarded')
→ Hospital submits Blood_Request → Unit matched & issued via Request_Unit
→ Request marked 'partially_fulfilled' or 'fulfilled'
```

## Technology Stack

- **Database:** MySQL 8.0+
- **Client / IDE:** MySQL Workbench
- **Documentation:** Markdown + Mermaid ER diagrams
- **Optional Preview:** Python 3 (`sqlite3` standard library) in `demo/run_sqlite_demo.py`
