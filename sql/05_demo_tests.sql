-- ============================================================================
-- Blood Bank Management System - Phase 4: Demo & Exception Tests (MySQL 8.0+)
-- ============================================================================
-- Run sequentially AFTER:
--   1. 01_schema.sql
--   2. 02_sample_data.sql
--   3. 03_queries_verify.sql   (optional verification)
--   4. 04_stored_programs.sql
--
-- Note on unit IDs vs Phase 4 PDF:
--   Because the seeded dataset includes 16 units (1-12 available & tested,
--   13-14 expired, 15-16 quarantined & untested):
--     - Unit 15 (B+, quarantined) is used for Trigger 1 pass test (PDF used 11).
--     - Unit 16 (A+, quarantined) is used for Trigger 2 blocked-issue test (PDF used 12).
--     - Procedure 1 creates unit_id = 17 (quarantined).
--
-- Trigger error tests raise uncaught SQLSTATE '45000' (Error Code 1644), so
-- they are commented out below to prevent aborting full-script execution.
-- Uncomment and run them one by one to verify trigger enforcement.
-- ============================================================================

USE blood_bank_management;

-- ============================================================================
-- 1. CURSOR 1 TEST: mark_expired_blood_units()
-- Expected: '2 expired blood unit(s) updated successfully.' (units 13 and 14)
-- ============================================================================
CALL mark_expired_blood_units();

SELECT unit_id, blood_group_id, collection_date, expiry_date, status
FROM Blood_Unit
WHERE status = 'expired'
ORDER BY unit_id;


-- ============================================================================
-- 2. CURSOR 2 TEST: check_low_blood_stock(p_min_limit)
-- Expected with limit 2:
--   A+: 3 (SUFFICIENT), A-: 1 (LOW STOCK), B+: 2 (SUFFICIENT), B-: 0 (LOW STOCK),
--   AB+: 1 (LOW STOCK), AB-: 0 (LOW STOCK), O+: 4 (SUFFICIENT), O-: 1 (LOW STOCK)
-- Exception test (-1): caught by EXIT HANDLER, returns Error [45000] message.
-- ============================================================================
CALL check_low_blood_stock(2);

CALL check_low_blood_stock(-1);


-- ============================================================================
-- 3. FUNCTION 1 TEST: get_available_stock(p_blood_group)
-- Expected: counts matching non-expired 'available' units; 'X+' returns -1.
-- ============================================================================
SELECT blood_group_name,
       get_available_stock(blood_group_name) AS available_units
FROM Blood_Group
ORDER BY blood_group_id;

SELECT get_available_stock('X+') AS invalid_group_result;


-- ============================================================================
-- 4. FUNCTION 2 TEST: check_donor_eligibility(p_donor_id)
-- Expected for donors 1, 2, 3:
--   1 (Rahul Sharma, 24) -> 'Not Eligible (90-Day Wait)'
--   2 (Neha Verma, 29)   -> 'Eligible'
--   3 (Aman Gill, 17)    -> 'Not Eligible (Age Limit)'
-- Expected for 9999: 'Donor Not Found'
-- ============================================================================
SELECT donor_id,
       name,
       age,
       check_donor_eligibility(donor_id) AS eligibility_status
FROM Donor
ORDER BY donor_id;

SELECT check_donor_eligibility(9999) AS missing_donor_status;


-- ============================================================================
-- 5. PROCEDURE 1 TEST: add_donation_and_unit(...)
-- Uses eligible Donor 2 (last donated 120 days ago) to create unit_id = 17 in
-- 'quarantined' status. (Donor 1 donated 30 days ago and is in 90-day wait.)
-- ============================================================================
CALL add_donation_and_unit(2, 1, 450.00, @unit_id, @msg);
SELECT @unit_id AS new_unit_id, @msg AS message;

SELECT unit_id, donation_id, blood_group_id, collection_date, expiry_date, status
FROM Blood_Unit
WHERE unit_id = @unit_id;

-- Error test: donor 9999 does not exist (caught by EXIT HANDLER)
CALL add_donation_and_unit(9999, 1, 450.00, @err_unit_id, @err_msg);
SELECT @err_unit_id AS new_unit_id, @err_msg AS error_message;


-- ============================================================================
-- 6. PROCEDURE 2 TEST: issue_blood_unit(...)
-- Success test: Request 1 (A+, qty 1, pending) issued Unit 2 (A+, available, tested)
-- Expected: unit 2 -> 'issued', request 1 -> 'fulfilled'
-- ============================================================================
CALL issue_blood_unit(1, 2, @status_msg);
SELECT @status_msg AS issue_result;

SELECT request_id, blood_group_id, quantity, status
FROM Blood_Request
WHERE request_id = 1;

SELECT unit_id, blood_group_id, status
FROM Blood_Unit
WHERE unit_id = 2;

SELECT request_id, unit_id, allocation_status, allocated_date, issued_date
FROM Request_Unit
WHERE request_id = 1;

-- Error test: re-issuing already fulfilled request 1 / issued unit 2
-- Expected: 'Issue failed: Blood request is already fulfilled or cancelled.'
CALL issue_blood_unit(1, 2, @dup_status_msg);
SELECT @dup_status_msg AS duplicate_issue_result;


-- ============================================================================
-- 7. TRIGGER 1 TEST: trg_update_unit_after_test (AFTER INSERT ON Test)
-- Success test: log a 'pass' test for quarantined unit 15 (PDF used unit 11)
-- Expected: unit 15 status automatically updates from 'quarantined' to 'available'
-- ============================================================================
INSERT INTO Test (unit_id, test_date, result)
VALUES (15, CURDATE(), 'pass');

SELECT unit_id, blood_group_id, status
FROM Blood_Unit
WHERE unit_id = 15;

-- Error test (uncomment and run alone to see Error Code 1644):
-- INSERT INTO Test (unit_id, test_date, result)
-- VALUES (2, CURDATE(), 'pass');


-- ============================================================================
-- 8. TRIGGER 2 TEST: trg_validate_unit_status_update (BEFORE UPDATE ON Blood_Unit)
-- Uncomment and run each statement one by one in MySQL Workbench to observe
-- Error Code 1644 (SQLSTATE '45000').
-- ============================================================================

-- Error test A: Attempt to issue untested quarantined unit 16 (PDF used unit 12)
-- Expected: Error Code 1644 - Cannot issue a blood unit without a passed lab test.
-- UPDATE Blood_Unit SET status = 'issued' WHERE unit_id = 16;

-- Error test B: Attempt to revert already-issued unit 2 back to 'available'
-- Expected: Error Code 1644 - Cannot change status of an already issued blood unit.
-- UPDATE Blood_Unit SET status = 'available' WHERE unit_id = 2;
