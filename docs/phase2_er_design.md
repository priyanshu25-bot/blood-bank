# Phase 2 — ER Design & Relational Schema

This document summarizes the conceptual ER design and its conversion into the 11-table MySQL 8.0 schema in [`sql/01_schema.sql`](../sql/01_schema.sql).

## ER Notation Legend

| Symbol | Meaning |
| --- | --- |
| `\|\|` | Exactly one (mandatory) |
| `o{` | Zero or many (optional) |
| `PK` | Primary Key |
| `FK` | Foreign Key |
| `UK` | Unique Key |

## Entities & Primary Keys

| # | Entity | Primary Key | Purpose |
| --- | --- | --- | --- |
| 1 | `Blood_Group` | `blood_group_id` | Master lookup of the 8 ABO/Rh blood types (`A+` through `O-`) |
| 2 | `Blood_Bank` | `bank_id` | Physical blood bank branch information |
| 3 | `Donor` | `donor_id` | Registered blood donors and their blood group |
| 4 | `Donation` | `donation_id` | Individual donation event made by a donor at a bank |
| 5 | `Blood_Unit` | `unit_id` | Traceable blood unit created from a donation |
| 6 | `Patient` | `patient_id` | Patient requiring a blood transfusion |
| 7 | `Hospital` | `hospital_id` | Hospital requesting blood units |
| 8 | `Blood_Request` | `request_id` | Request for a specific blood group and quantity |
| 9 | `Staff` | `staff_id` | Staff members assigned to a blood bank |
| 10 | `Test` | `test_id` | Lab screening test performed on a blood unit |
| 11 | `Request_Unit` | `(request_id, unit_id)` | Associative table linking requests and allocated/issued units |

## Relationships

| # | Relationship | Cardinality | Participation | Business Rule |
| --- | --- | --- | --- | --- |
| 1 | `Blood_Group` — `Donor` | 1 : N | Each donor has 1 blood group; a group has 0..N donors | Donor blood group must exist in `Blood_Group` |
| 2 | `Blood_Group` — `Blood_Unit` | 1 : N | Each unit has 1 blood group; a group has 0..N units | Stored unit matches its source donor's blood group |
| 3 | `Blood_Group` — `Patient` | 1 : N | Each patient has 1 blood group; a group has 0..N patients | Patient blood group must exist in `Blood_Group` |
| 4 | `Blood_Group` — `Blood_Request` | 1 : N | Each request specifies 1 blood group; a group has 0..N requests | Request asks for a valid blood group |
| 5 | `Blood_Bank` — `Donation` | 1 : N | Each donation occurs at 1 bank; a bank receives 0..N donations | Tracks which branch collected the blood |
| 6 | `Blood_Bank` — `Staff` | 1 : N | Each staff member works at 1 bank; a bank employs 0..N staff | Staff belong to one branch |
| 7 | `Donor` — `Donation` | 1 : N | Each donation is made by 1 donor; a donor makes 0..N donations | Tracks donation history for 90-day eligibility |
| 8 | `Donation` — `Blood_Unit` | 1 : N | Each unit comes from 1 donation; a donation yields 0..N units | Full donor-to-unit traceability |
| 9 | `Patient` — `Blood_Request` | 1 : N | Each request is for 1 patient; a patient has 0..N requests | Links request to recipient patient |
| 10 | `Hospital` — `Blood_Request` | 1 : N | Each request is submitted by 1 hospital; a hospital submits 0..N requests | Identifies requesting hospital |
| 11 | `Blood_Unit` — `Test` | 1 : N | Each test belongs to 1 unit; a unit can undergo 0..N tests | Supports re-testing before release |
| 12 | `Blood_Request` — `Blood_Unit` (via `Request_Unit`) | M : N | A request can use 0..N units; a unit can be linked to 0..N requests over time | Resolved using associative table `Request_Unit` |

## ER Diagram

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

## Relational Conversion & Delete Rules

- Every 1:N relationship is implemented by placing the parent's `PK` as a `FK` on the child ("many") side.
- The M:N relationship between `Blood_Request` and `Blood_Unit` is converted into the junction table `Request_Unit` with composite primary key `(request_id, unit_id)`.
- **Update rule:** `ON UPDATE CASCADE` on all foreign keys.
- **Delete rules:**
  - `ON DELETE RESTRICT` on all core tables (`Donor`, `Donation`, `Blood_Unit`, `Patient`, `Blood_Request`, `Staff`, `Test`) so historical medical and audit records cannot be accidentally wiped out.
  - `ON DELETE CASCADE` on `Request_Unit` foreign keys because allocation link rows have no standalone meaning if the parent request or unit is removed.

## Data Dictionary

| Table | Column | Type | Constraints |
| --- | --- | --- | --- |
| `Blood_Group` | `blood_group_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `blood_group_name` | `VARCHAR(3)` | `NOT NULL, UNIQUE, CHECK IN ('A+','A-','B+','B-','AB+','AB-','O+','O-')` |
| `Blood_Bank` | `bank_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `bank_name` | `VARCHAR(120)` | `NOT NULL` |
| | `location` | `VARCHAR(200)` | `NOT NULL` |
| | `contact_no` | `VARCHAR(20)` | `NOT NULL` |
| `Donor` | `donor_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `name` | `VARCHAR(100)` | `NOT NULL` |
| | `age` | `SMALLINT` | `NOT NULL, CHECK (age BETWEEN 0 AND 120)` |
| | `gender` | `VARCHAR(20)` | `NOT NULL, CHECK IN ('Female','Male','Other','Prefer not to say')` |
| | `phone` | `VARCHAR(20)` | `NOT NULL` |
| | `address` | `VARCHAR(255)` | `NOT NULL` |
| | `blood_group_id` | `INT` | `NOT NULL, FK → Blood_Group` |
| `Donation` | `donation_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `donor_id` | `INT` | `NOT NULL, FK → Donor` |
| | `bank_id` | `INT` | `NOT NULL, FK → Blood_Bank` |
| | `donation_date` | `DATE` | `NOT NULL` |
| | `quantity_ml` | `DECIMAL(7,2)` | `NOT NULL, CHECK (quantity_ml > 0)` |
| `Blood_Unit` | `unit_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `donation_id` | `INT` | `NOT NULL, FK → Donation` |
| | `blood_group_id` | `INT` | `NOT NULL, FK → Blood_Group` |
| | `collection_date` | `DATE` | `NOT NULL` |
| | `expiry_date` | `DATE` | `NOT NULL, CHECK (expiry_date > collection_date)` |
| | `status` | `VARCHAR(20)` | `NOT NULL, CHECK IN ('available','reserved','issued','discarded','expired','quarantined')` |
| `Patient` | `patient_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `name` | `VARCHAR(100)` | `NOT NULL` |
| | `age` | `SMALLINT` | `NOT NULL, CHECK (age BETWEEN 0 AND 120)` |
| | `gender` | `VARCHAR(20)` | `NOT NULL, CHECK IN ('Female','Male','Other','Prefer not to say')` |
| | `blood_group_id` | `INT` | `NOT NULL, FK → Blood_Group` |
| `Hospital` | `hospital_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `hospital_name` | `VARCHAR(150)` | `NOT NULL` |
| | `location` | `VARCHAR(200)` | `NOT NULL` |
| | `contact_no` | `VARCHAR(20)` | `NOT NULL` |
| `Blood_Request` | `request_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `patient_id` | `INT` | `NOT NULL, FK → Patient` |
| | `hospital_id` | `INT` | `NOT NULL, FK → Hospital` |
| | `blood_group_id` | `INT` | `NOT NULL, FK → Blood_Group` |
| | `quantity` | `INT` | `NOT NULL, CHECK (quantity > 0)` |
| | `request_date` | `DATE` | `NOT NULL` |
| | `status` | `VARCHAR(24)` | `NOT NULL, DEFAULT 'pending', CHECK IN ('pending','approved','partially_fulfilled','fulfilled','cancelled')` |
| `Staff` | `staff_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `name` | `VARCHAR(100)` | `NOT NULL` |
| | `role` | `VARCHAR(60)` | `NOT NULL` |
| | `phone` | `VARCHAR(20)` | `NOT NULL` |
| | `bank_id` | `INT` | `NOT NULL, FK → Blood_Bank` |
| `Test` | `test_id` | `INT` | `PK, AUTO_INCREMENT` |
| | `unit_id` | `INT` | `NOT NULL, FK → Blood_Unit` |
| | `test_date` | `DATE` | `NOT NULL` |
| | `result` | `VARCHAR(20)` | `NOT NULL, CHECK IN ('pass','fail','pending','inconclusive')` |
| `Request_Unit` | `request_id` | `INT` | `PK, FK → Blood_Request (ON DELETE CASCADE)` |
| | `unit_id` | `INT` | `PK, FK → Blood_Unit (ON DELETE CASCADE)` |
| | `allocation_status` | `VARCHAR(20)` | `NOT NULL, DEFAULT 'considered', CHECK IN ('considered','reserved','issued','released','rejected')` |
| | `allocated_date` | `DATE` | `NOT NULL` |
| | `issued_date` | `DATE` | `NULL, CHECK (issued_date IS NULL OR issued_date >= allocated_date)` |
