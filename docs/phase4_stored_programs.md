# Phase 4 — Stored Programs & Exception Handling

This document summarizes the 8 MySQL 8.0 stored programs implemented in [`sql/04_stored_programs.sql`](../sql/04_stored_programs.sql) and tested in [`sql/05_demo_tests.sql`](../sql/05_demo_tests.sql).

## Exception-Handling Mechanisms Used

| Mechanism | Purpose |
| --- | --- |
| `DECLARE CONTINUE HANDLER FOR NOT FOUND` | Safely detects when a cursor or `SELECT ... INTO` returns no more rows and sets a `v_done = 1` flag. |
| `DECLARE EXIT HANDLER FOR SQLEXCEPTION` | Catches runtime SQL errors, rolls back open transactions, and returns a clean error message or re-signals. |
| `SIGNAL SQLSTATE '45000'` | Raises custom business-rule errors (MySQL Error Code `1644`), such as invalid input, mismatched blood group, or issuing an untested unit. |
| `GET DIAGNOSTICS` | Captures error metadata (`MESSAGE_TEXT`, `MYSQL_ERRNO`, etc.) inside handlers for clear reporting. |

## Summary of Stored Programs (8 Total)

| # | Type | Name | Purpose |
| --- | --- | --- | --- |
| 1 | Cursor Procedure | `mark_expired_blood_units()` | Scans `available` units with `expiry_date < CURDATE()`, marks them `'expired'` in a transaction, and returns the updated count. |
| 2 | Cursor Procedure | `check_low_blood_stock(IN p_min_limit INT)` | Counts valid `available` non-expired units per blood group via cursor into a temp table and flags `'LOW STOCK'` vs `'SUFFICIENT'`. Rejects `NULL` or negative limits. |
| 3 | Stored Procedure | `add_donation_and_unit(IN p_donor_id, IN p_bank_id, IN p_quantity_ml, OUT p_new_unit_id, OUT p_message)` | Validates donor, age (`18–65`), 90-day cooldown, bank, and quantity; logs a new `Donation` and creates a `'quarantined'` `Blood_Unit` with a 42-day expiry in one transaction. |
| 4 | Stored Procedure | `issue_blood_unit(IN p_request_id, IN p_unit_id, OUT p_result_msg)` | Checks blood-group match, passed lab test, and non-issued status; updates `Request_Unit`, `Blood_Unit`, and `Blood_Request.status` transactionally. |
| 5 | Stored Function | `get_available_stock(p_blood_group VARCHAR(3))` | Returns count of available, non-expired units for a blood group, or `-1` if the blood group name is invalid. |
| 6 | Stored Function | `check_donor_eligibility(p_donor_id INT)` | Returns `'Eligible'`, `'Not Eligible (Age Limit)'`, `'Not Eligible (90-Day Wait)'`, or `'Donor Not Found'`. |
| 7 | Trigger (`AFTER INSERT`) | `trg_update_unit_after_test` on `Test` | Rejects tests on already-issued/discarded/expired units. Updates `Blood_Unit.status` to `'available'` on `'pass'` (or `'expired'` if past expiry), `'discarded'` on `'fail'`, and `'quarantined'` otherwise. |
| 8 | Trigger (`BEFORE UPDATE`) | `trg_validate_unit_status_update` on `Blood_Unit` | Blocks reverting an `'issued'` unit back to `'available'` and blocks issuing any unit without a `'pass'` row in `Test`. |

## Expected Test Results (`sql/05_demo_tests.sql`)

| Test | Call / Statement | Expected Output |
| --- | --- | --- |
| Cursor 1 | `CALL mark_expired_blood_units();` | `2 expired blood unit(s) updated successfully.` (units `13` & `14`) |
| Cursor 2 | `CALL check_low_blood_stock(2);` | Lists all 8 groups (`A+: 3`, `A-: 1`, `B+: 2`, `B-: 0`, `AB+: 1`, `AB-: 0`, `O+: 4`, `O-: 1`) with low-stock flags |
| Cursor 2 Error | `CALL check_low_blood_stock(-1);` | Caught by `EXIT HANDLER`; returns `Error [45000]: Minimum stock limit must be a non-negative integer.` |
| Function 1 | `SELECT get_available_stock('X+');` | `-1` |
| Function 2 | `check_donor_eligibility(1 / 2 / 3 / 9999)` | `1` → `90-Day Wait`, `2` → `Eligible`, `3` → `Age Limit`, `9999` → `Donor Not Found` |
| Procedure 1 | `CALL add_donation_and_unit(2, 1, 450.00, @unit_id, @msg);` | Creates `unit_id = 17` with status `'quarantined'` (Donor 2 is eligible; Donor 1 is blocked by the 90-day wait) |
| Procedure 2 | `CALL issue_blood_unit(1, 2, @status_msg);` | Marks unit `2` `'issued'`, updates request `1` to `'fulfilled'` |
| Trigger 1 | `INSERT INTO Test (unit_id, test_date, result) VALUES (15, CURDATE(), 'pass');` | Unit `15` transitions from `'quarantined'` to `'available'` |
| Trigger 2 | Update untested `unit_id = 16` to `'issued'`, or revert `unit_id = 2` to `'available'` | Commented out in script — uncomment individually to verify Error `1644` |

## Notes on PDF Completions & Test Unit IDs

1. **Completed truncated tails from Phase 4 PDF:**
   - **`check_low_blood_stock`**: After `CLOSE cur_stock;`, the PDF ended at a page break. Completed by adding `SELECT blood_group, available_units, stock_status FROM temp_stock_alert;` and `DROP TEMPORARY TABLE IF EXISTS temp_stock_alert;`.
   - **`issue_blood_unit`**: After the blood-group mismatch check, the PDF ended at a page break. Completed by verifying at least one `'pass'` test in `Test`, checking the unit is not already `'issued'`, inserting/updating `Request_Unit`, marking `Blood_Unit.status = 'issued'`, updating `Blood_Request.status` (`'fulfilled'` vs `'partially_fulfilled'`), and committing.
2. **Test unit ID mapping (`15`/`16` vs PDF `11`/`12`):**
   - To make a single seeded dataset match the Phase 4 stock-count report AND execute all 8 program tests sequentially without colliding, `02_sample_data.sql` seeds 16 units:
     - `1–12`: available, non-expired, with `'pass'` tests
     - `13–14`: expired but initially marked `'available'` (updated by Cursor 1)
     - `15–16`: quarantined with **no** test rows (`15` is used for Trigger 1 pass test; `16` is used for Trigger 2 blocked-issue test)
     - `17`: newly created by `add_donation_and_unit(2, 1, 450.00, ...)`
