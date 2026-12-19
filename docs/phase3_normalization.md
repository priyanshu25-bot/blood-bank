# Phase 3 — Normalization (1NF → BCNF)

This document summarizes how the Blood Bank Management System was normalized from a single combined relation into 11 BCNF tables, eliminating insertion, update, and deletion anomalies.

## Starting Relation: `BLOOD_BANK_RECORD` (46 Attributes)

Imagine storing every entity together in one flat table (with entity prefixes where names overlap):

| Group | Attributes |
| --- | --- |
| Blood Group | `blood_group_id`, `blood_group_name` |
| Blood Bank | `bank_id`, `bank_name`, `bank_location`, `bank_contact_no` |
| Donor | `donor_id`, `donor_name`, `donor_age`, `donor_gender`, `donor_phone`, `donor_address`, `donor_blood_group_id` |
| Donation | `donation_id`, `donation_bank_id`, `donation_date`, `quantity_ml` |
| Blood Unit | `unit_id`, `unit_blood_group_id`, `collection_date`, `expiry_date`, `unit_status` |
| Patient | `patient_id`, `patient_name`, `patient_age`, `patient_gender`, `patient_blood_group_id` |
| Hospital | `hospital_id`, `hospital_name`, `hospital_location`, `hospital_contact_no` |
| Blood Request | `request_id`, `request_blood_group_id`, `quantity`, `request_date`, `request_status` |
| Staff | `staff_id`, `staff_name`, `staff_role`, `staff_phone` |
| Test | `test_id`, `test_date`, `test_result` |
| Request Allocation | `allocation_status`, `allocated_date`, `issued_date` |

## Functional Dependencies (FDs)

1. `blood_group_id → blood_group_name`
2. `bank_id → bank_name, bank_location, bank_contact_no`
3. `donor_id → donor_name, donor_age, donor_gender, donor_phone, donor_address, donor_blood_group_id`
4. `donation_id → donor_id, donation_bank_id, donation_date, quantity_ml`
5. `unit_id → donation_id, unit_blood_group_id, collection_date, expiry_date, unit_status`
6. `patient_id → patient_name, patient_age, patient_gender, patient_blood_group_id`
7. `hospital_id → hospital_name, hospital_location, hospital_contact_no`
8. `request_id → patient_id, hospital_id, request_blood_group_id, quantity, request_date, request_status`
9. `staff_id → staff_name, staff_role, staff_phone, bank_id`
10. `test_id → unit_id, test_date, test_result`
11. `request_id, unit_id → allocation_status, allocated_date, issued_date`

## Candidate Key & Closure

Using attribute closure on the combined relation:

**Candidate Key:** `(request_id, test_id, staff_id)`

Step-by-step closure:
1. Start with `{request_id, test_id, staff_id}`
2. From `request_id` (FD8) → adds `patient_id, hospital_id, request_blood_group_id, quantity, request_date, request_status`
3. From `patient_id` (FD6) and `hospital_id` (FD7) → adds all Patient and Hospital attributes
4. From `test_id` (FD10) → adds `unit_id, test_date, test_result`
5. From `unit_id` (FD5) → adds `donation_id, unit_blood_group_id, collection_date, expiry_date, unit_status`
6. From `donation_id` (FD4) → adds `donor_id, donation_bank_id, donation_date, quantity_ml`
7. From `donor_id` (FD3) → adds all Donor attributes
8. From `request_id, unit_id` (FD11) → adds `allocation_status, allocated_date, issued_date`
9. From `staff_id` (FD9) → adds `staff_name, staff_role, staff_phone, bank_id`
10. From `bank_id` (FD2) and `blood_group_id` (FD1) → adds all Blood Bank and Blood Group attributes

**Caveat:** In a real system, a single flat table assumes each donation/unit/test is tied to a request and staff row — which prevents storing donors with no donations or banks with no requests. Splitting into normalized tables fixes this.

## Normalization Steps

### 1NF (First Normal Form)
- Every attribute holds an atomic (single, indivisible) value — no repeating groups or comma-separated lists (e.g., multiple test results or multiple phone numbers in one cell).

### 2NF (Second Normal Form)
- Eliminates **partial dependencies** on the composite candidate key `(request_id, test_id, staff_id)`:
  - Attributes depending only on `request_id` move to `Blood_Request`.
  - Attributes depending only on `test_id` move to `Test`.
  - Attributes depending only on `staff_id` move to `Staff`.
  - Attributes depending on `(request_id, unit_id)` move to `Request_Unit`.

### 3NF (Third Normal Form)
- Eliminates **transitive dependencies** where a non-key attribute depends on another non-key attribute:
  - `blood_group_name` depends on `blood_group_id` → `Blood_Group`.
  - `bank_name, location, contact_no` depend on `bank_id` → `Blood_Bank`.
  - `donor_*` depend on `donor_id` → `Donor`.
  - `donation_*` depend on `donation_id` → `Donation`.
  - `unit_*` depend on `unit_id` → `Blood_Unit`.
  - `patient_*` depend on `patient_id` → `Patient`.
  - `hospital_*` depend on `hospital_id` → `Hospital`.

### BCNF (Boyce–Codd Normal Form)
- In every resulting table, the determinant (left-hand side) of every non-trivial functional dependency is a **superkey** of that table.
- All 11 tables satisfy BCNF.

## Final 11 Normalized Tables

1. `Blood_Group` (**PK:** `blood_group_id`; **UK:** `blood_group_name`)
2. `Blood_Bank` (**PK:** `bank_id`)
3. `Donor` (**PK:** `donor_id`; **FK:** `blood_group_id`)
4. `Donation` (**PK:** `donation_id`; **FK:** `donor_id`, `bank_id`)
5. `Blood_Unit` (**PK:** `unit_id`; **FK:** `donation_id`, `blood_group_id`)
6. `Patient` (**PK:** `patient_id`; **FK:** `blood_group_id`)
7. `Hospital` (**PK:** `hospital_id`)
8. `Blood_Request` (**PK:** `request_id`; **FK:** `patient_id`, `hospital_id`, `blood_group_id`)
9. `Staff` (**PK:** `staff_id`; **FK:** `bank_id`)
10. `Test` (**PK:** `test_id`; **FK:** `unit_id`)
11. `Request_Unit` (**PK:** `request_id, unit_id`; **FK:** `request_id`, `unit_id`)

## Verification Queries

See [`sql/03_queries_verify.sql`](../sql/03_queries_verify.sql), which includes:
- `SHOW TABLES` and row-count check across all 11 tables
- Donors joined with their blood group (`Donor` + `Blood_Group`)
- Blood requests joined with patient, hospital, and requested blood group
- Unit allocations joined with request and unit status (`Request_Unit` + `Blood_Request` + `Blood_Unit`)
- A commented-out foreign-key violation test (`INSERT` into `Donation` with non-existent `donor_id = 9999`)
