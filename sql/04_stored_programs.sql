-- ============================================================================
-- Blood Bank Management System - Phase 4: Stored Programs (MySQL 8.0+)
-- ============================================================================
-- Includes all 8 stored programs:
--   1. Cursor 1:    mark_expired_blood_units()
--   2. Cursor 2:    check_low_blood_stock(IN p_min_limit INT)
--   3. Procedure 1: add_donation_and_unit(...)
--   4. Procedure 2: issue_blood_unit(...)
--   5. Function 1:  get_available_stock(p_blood_group VARCHAR(3))
--   6. Function 2:  check_donor_eligibility(p_donor_id INT)
--   7. Trigger 1:   trg_update_unit_after_test
--   8. Trigger 2:   trg_validate_unit_status_update
--
-- Re-runnable: each object is dropped with IF EXISTS before creation.
-- Run after 01_schema.sql and 02_sample_data.sql.
-- ============================================================================

USE blood_bank_management;

-- ============================================================================
-- 1. CURSOR 1: mark_expired_blood_units()
-- Scans all blood units still marked 'available' whose expiry_date has passed
-- and updates their status to 'expired' inside a transaction.
-- ============================================================================
DROP PROCEDURE IF EXISTS mark_expired_blood_units;

DELIMITER //

CREATE PROCEDURE mark_expired_blood_units()
BEGIN
    DECLARE v_unit_id INT;
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_count INT DEFAULT 0;
    DECLARE v_err_msg TEXT;

    -- Cursor over expired units still marked as 'available'
    DECLARE cur_expired CURSOR FOR
        SELECT unit_id
        FROM Blood_Unit
        WHERE status = 'available'
          AND expiry_date < CURDATE();

    -- Handler order: CONTINUE/EXIT handlers must follow variables and cursors
    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_err_msg = MESSAGE_TEXT;
        ROLLBACK;
        SELECT CONCAT('Error: ', v_err_msg) AS status_message;
    END;

    START TRANSACTION;

    OPEN cur_expired;

    read_loop: LOOP
        FETCH cur_expired INTO v_unit_id;
        IF v_done = 1 THEN
            LEAVE read_loop;
        END IF;

        UPDATE Blood_Unit
        SET status = 'expired'
        WHERE unit_id = v_unit_id;

        SET v_count = v_count + 1;
    END LOOP read_loop;

    CLOSE cur_expired;

    COMMIT;

    SELECT CONCAT(v_count, ' expired blood unit(s) updated successfully.') AS status_message;
END //

DELIMITER ;


-- ============================================================================
-- 2. CURSOR 2: check_low_blood_stock(IN p_min_limit INT)
-- Validates the minimum threshold, counts non-expired 'available' units per
-- blood group via a cursor, stores results in a temporary table, and reports
-- stock status ('LOW STOCK' vs 'SUFFICIENT').
-- Note: The final SELECT and DROP TEMPORARY TABLE statements complete the tail
-- that was cut off after CLOSE cur_stock; in the Phase 4 PDF.
-- ============================================================================
DROP PROCEDURE IF EXISTS check_low_blood_stock;

DELIMITER //

CREATE PROCEDURE check_low_blood_stock(IN p_min_limit INT)
BEGIN
    DECLARE v_group_name VARCHAR(3);
    DECLARE v_available_count INT DEFAULT 0;
    DECLARE v_stock_status VARCHAR(20);
    DECLARE v_done INT DEFAULT 0;
    DECLARE v_sqlstate CHAR(5);
    DECLARE v_err_msg TEXT;

    -- Cursor over all blood groups with non-expired available unit counts
    DECLARE cur_stock CURSOR FOR
        SELECT bg.blood_group_name,
               COUNT(bu.unit_id) AS available_units
        FROM Blood_Group bg
        LEFT JOIN Blood_Unit bu
               ON bg.blood_group_id = bu.blood_group_id
              AND bu.status = 'available'
              AND bu.expiry_date >= CURDATE()
        GROUP BY bg.blood_group_id, bg.blood_group_name
        ORDER BY bg.blood_group_id;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE,
            v_err_msg = MESSAGE_TEXT;
        DROP TEMPORARY TABLE IF EXISTS temp_stock_alert;
        SELECT CONCAT('Error [', v_sqlstate, ']: ', v_err_msg) AS error_message;
    END;

    -- Input validation
    IF p_min_limit IS NULL OR p_min_limit < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Minimum stock limit must be a non-negative integer.';
    END IF;

    DROP TEMPORARY TABLE IF EXISTS temp_stock_alert;
    CREATE TEMPORARY TABLE temp_stock_alert (
        blood_group VARCHAR(3) NOT NULL,
        available_units INT NOT NULL,
        stock_status VARCHAR(20) NOT NULL
    );

    OPEN cur_stock;

    stock_loop: LOOP
        FETCH cur_stock INTO v_group_name, v_available_count;
        IF v_done = 1 THEN
            LEAVE stock_loop;
        END IF;

        IF v_available_count < p_min_limit THEN
            SET v_stock_status = 'LOW STOCK';
        ELSE
            SET v_stock_status = 'SUFFICIENT';
        END IF;

        INSERT INTO temp_stock_alert (blood_group, available_units, stock_status)
        VALUES (v_group_name, v_available_count, v_stock_status);
    END LOOP stock_loop;

    CLOSE cur_stock;

    -- Completed tail (cut off after CLOSE cur_stock; in Phase 4 PDF)
    SELECT blood_group, available_units, stock_status
    FROM temp_stock_alert;

    DROP TEMPORARY TABLE IF EXISTS temp_stock_alert;
END //

DELIMITER ;


-- ============================================================================
-- 3. PROCEDURE 1: add_donation_and_unit(...)
-- Validates donor, bank, quantity, and 90-day donation cooldown. Atomically
-- inserts a Donation record and a linked 'quarantined' Blood_Unit expiring
-- 42 days after collection.
-- ============================================================================
DROP PROCEDURE IF EXISTS add_donation_and_unit;

DELIMITER //

CREATE PROCEDURE add_donation_and_unit(
    IN  p_donor_id    INT,
    IN  p_bank_id     INT,
    IN  p_quantity_ml DECIMAL(7,2),
    OUT p_new_unit_id INT,
    OUT p_message     VARCHAR(150)
)
BEGIN
    DECLARE v_donor_age INT;
    DECLARE v_blood_group_id INT;
    DECLARE v_bank_exists INT DEFAULT 0;
    DECLARE v_last_donation DATE;
    DECLARE v_new_donation_id INT;
    DECLARE v_err_msg TEXT;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_donor_age = NULL;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_err_msg = MESSAGE_TEXT;
        ROLLBACK;
        SET p_new_unit_id = NULL;
        SET p_message = CONCAT('Failed: ', v_err_msg);
    END;

    -- Validate quantity
    IF p_quantity_ml IS NULL OR p_quantity_ml <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Donation quantity must be greater than 0 ml.';
    END IF;

    -- Validate donor existence and fetch age / blood group
    SELECT age, blood_group_id
      INTO v_donor_age, v_blood_group_id
    FROM Donor
    WHERE donor_id = p_donor_id;

    IF v_donor_age IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Donor ID does not exist.';
    END IF;

    -- Validate donor age limit (18 to 65)
    IF v_donor_age < 18 OR v_donor_age > 65 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Donor is not eligible due to age limit (18-65 required).';
    END IF;

    -- Validate blood bank existence
    SELECT COUNT(*)
      INTO v_bank_exists
    FROM Blood_Bank
    WHERE bank_id = p_bank_id;

    IF v_bank_exists = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood bank ID does not exist.';
    END IF;

    -- Validate 90-day waiting period since last donation
    SELECT MAX(donation_date)
      INTO v_last_donation
    FROM Donation
    WHERE donor_id = p_donor_id;

    IF v_last_donation IS NOT NULL AND DATEDIFF(CURDATE(), v_last_donation) < 90 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Donor must wait at least 90 days between donations.';
    END IF;

    START TRANSACTION;

    INSERT INTO Donation (donor_id, bank_id, donation_date, quantity_ml)
    VALUES (p_donor_id, p_bank_id, CURDATE(), p_quantity_ml);

    SET v_new_donation_id = LAST_INSERT_ID();

    INSERT INTO Blood_Unit (donation_id, blood_group_id, collection_date, expiry_date, status)
    VALUES (
        v_new_donation_id,
        v_blood_group_id,
        CURDATE(),
        DATE_ADD(CURDATE(), INTERVAL 42 DAY),
        'quarantined'
    );

    SET p_new_unit_id = LAST_INSERT_ID();

    COMMIT;

    SET p_message = 'Donation and quarantined blood unit recorded successfully.';
END //

DELIMITER ;


-- ============================================================================
-- 4. PROCEDURE 2: issue_blood_unit(...)
-- Validates request, unit, blood group match, lab test pass status, expiry,
-- and non-duplicate issuance. Atomically updates Request_Unit, Blood_Unit,
-- and Blood_Request status.
-- Note: The tail after the blood-group compatibility IF block completes the
-- section that was cut off in the Phase 4 PDF.
-- ============================================================================
DROP PROCEDURE IF EXISTS issue_blood_unit;

DELIMITER //

CREATE PROCEDURE issue_blood_unit(
    IN  p_request_id INT,
    IN  p_unit_id    INT,
    OUT p_result_msg VARCHAR(150)
)
BEGIN
    DECLARE v_req_bg INT;
    DECLARE v_req_qty INT;
    DECLARE v_req_status VARCHAR(24);
    DECLARE v_unit_bg INT;
    DECLARE v_unit_status VARCHAR(20);
    DECLARE v_unit_expiry DATE;
    DECLARE v_pass_count INT DEFAULT 0;
    DECLARE v_already_issued INT DEFAULT 0;
    DECLARE v_issued_count INT DEFAULT 0;
    DECLARE v_err_msg TEXT;

    DECLARE CONTINUE HANDLER FOR NOT FOUND BEGIN END;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1 v_err_msg = MESSAGE_TEXT;
        ROLLBACK;
        SET p_result_msg = CONCAT('Issue failed: ', v_err_msg);
    END;

    -- Fetch and validate blood request
    SELECT blood_group_id, quantity, status
      INTO v_req_bg, v_req_qty, v_req_status
    FROM Blood_Request
    WHERE request_id = p_request_id;

    IF v_req_bg IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood request ID does not exist.';
    END IF;

    IF v_req_status IN ('fulfilled', 'cancelled') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood request is already fulfilled or cancelled.';
    END IF;

    -- Fetch and validate blood unit
    SELECT blood_group_id, status, expiry_date
      INTO v_unit_bg, v_unit_status, v_unit_expiry
    FROM Blood_Unit
    WHERE unit_id = p_unit_id;

    IF v_unit_bg IS NULL THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood unit ID does not exist.';
    END IF;

    IF v_unit_status NOT IN ('available', 'reserved') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood unit is not available or reserved for issuing.';
    END IF;

    IF v_unit_expiry < CURDATE() THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood unit is expired and cannot be issued.';
    END IF;

    -- Check blood group match
    IF v_req_bg <> v_unit_bg THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood group mismatch between request and blood unit.';
    END IF;

    -- Completed tail (cut off after blood-group check IF block in Phase 4 PDF)
    -- Verify the unit has at least one passed laboratory test
    SELECT COUNT(*)
      INTO v_pass_count
    FROM Test
    WHERE unit_id = p_unit_id
      AND result = 'pass';

    IF v_pass_count = 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood unit cannot be issued without a passed lab test.';
    END IF;

    -- Ensure the unit has not already been issued in Request_Unit
    SELECT COUNT(*)
      INTO v_already_issued
    FROM Request_Unit
    WHERE unit_id = p_unit_id
      AND allocation_status = 'issued';

    IF v_already_issued > 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Blood unit has already been issued to a request.';
    END IF;

    START TRANSACTION;

    INSERT INTO Request_Unit (request_id, unit_id, allocation_status, allocated_date, issued_date)
    VALUES (p_request_id, p_unit_id, 'issued', CURDATE(), CURDATE())
    ON DUPLICATE KEY UPDATE
        allocation_status = 'issued',
        issued_date = CURDATE();

    UPDATE Blood_Unit
    SET status = 'issued'
    WHERE unit_id = p_unit_id;

    SELECT COUNT(*)
      INTO v_issued_count
    FROM Request_Unit
    WHERE request_id = p_request_id
      AND allocation_status = 'issued';

    UPDATE Blood_Request
    SET status = IF(v_issued_count >= v_req_qty, 'fulfilled', 'partially_fulfilled')
    WHERE request_id = p_request_id;

    COMMIT;

    SET p_result_msg = 'Blood unit issued and request status updated.';
END //

DELIMITER ;


-- ============================================================================
-- 5. FUNCTION 1: get_available_stock(p_blood_group VARCHAR(3))
-- Returns count of non-expired 'available' units for the given blood group,
-- or -1 if the blood group name does not exist.
-- ============================================================================
DROP FUNCTION IF EXISTS get_available_stock;

DELIMITER //

CREATE FUNCTION get_available_stock(p_blood_group VARCHAR(3))
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_group_id INT DEFAULT NULL;
    DECLARE v_stock INT DEFAULT 0;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_group_id = NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN -1;

    SELECT blood_group_id
      INTO v_group_id
    FROM Blood_Group
    WHERE blood_group_name = p_blood_group
    LIMIT 1;

    IF v_group_id IS NULL THEN
        RETURN -1;
    END IF;

    SELECT COUNT(*)
      INTO v_stock
    FROM Blood_Unit
    WHERE blood_group_id = v_group_id
      AND status = 'available'
      AND expiry_date >= CURDATE();

    RETURN v_stock;
END //

DELIMITER ;


-- ============================================================================
-- 6. FUNCTION 2: check_donor_eligibility(p_donor_id INT)
-- Returns eligibility status string for a donor based on existence, age
-- (18-65), and 90-day waiting period since last donation.
-- ============================================================================
DROP FUNCTION IF EXISTS check_donor_eligibility;

DELIMITER //

CREATE FUNCTION check_donor_eligibility(p_donor_id INT)
RETURNS VARCHAR(50)
READS SQL DATA
BEGIN
    DECLARE v_age INT DEFAULT NULL;
    DECLARE v_last_donation DATE DEFAULT NULL;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_age = NULL;
    DECLARE EXIT HANDLER FOR SQLEXCEPTION RETURN 'Error checking eligibility';

    SELECT age
      INTO v_age
    FROM Donor
    WHERE donor_id = p_donor_id
    LIMIT 1;

    IF v_age IS NULL THEN
        RETURN 'Donor Not Found';
    END IF;

    IF v_age < 18 OR v_age > 65 THEN
        RETURN 'Not Eligible (Age Limit)';
    END IF;

    SELECT MAX(donation_date)
      INTO v_last_donation
    FROM Donation
    WHERE donor_id = p_donor_id;

    IF v_last_donation IS NOT NULL AND DATEDIFF(CURDATE(), v_last_donation) < 90 THEN
        RETURN 'Not Eligible (90-Day Wait)';
    END IF;

    RETURN 'Eligible';
END //

DELIMITER ;


-- ============================================================================
-- 7. TRIGGER 1: trg_update_unit_after_test (AFTER INSERT ON Test)
-- Automatically updates Blood_Unit status after a lab test result is logged:
--   'pass'                     -> 'available'
--   'fail'                     -> 'discarded'
--   'pending' / 'inconclusive' -> 'quarantined'
-- Blocks updating already issued, discarded, or expired units.
-- ============================================================================
DROP TRIGGER IF EXISTS trg_update_unit_after_test;

DELIMITER //

CREATE TRIGGER trg_update_unit_after_test
AFTER INSERT ON Test
FOR EACH ROW
BEGIN
    DECLARE v_current_status VARCHAR(20);
    DECLARE v_expiry DATE;

    SELECT status, expiry_date
      INTO v_current_status, v_expiry
    FROM Blood_Unit
    WHERE unit_id = NEW.unit_id;

    IF v_current_status IN ('issued', 'discarded', 'expired') THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot record test result for an issued, discarded, or expired blood unit.';
    END IF;

    IF NEW.result = 'pass' THEN
        IF v_expiry < CURDATE() THEN
            UPDATE Blood_Unit
            SET status = 'expired'
            WHERE unit_id = NEW.unit_id;
        ELSE
            UPDATE Blood_Unit
            SET status = 'available'
            WHERE unit_id = NEW.unit_id;
        END IF;
    ELSEIF NEW.result = 'fail' THEN
        UPDATE Blood_Unit
        SET status = 'discarded'
        WHERE unit_id = NEW.unit_id;
    ELSE
        UPDATE Blood_Unit
        SET status = 'quarantined'
        WHERE unit_id = NEW.unit_id;
    END IF;
END //

DELIMITER ;


-- ============================================================================
-- 8. TRIGGER 2: trg_validate_unit_status_update (BEFORE UPDATE ON Blood_Unit)
-- Enforces blood unit lifecycle rules at the table level:
--   - Prevents reverting 'issued' or 'discarded' units to another status.
--   - Prevents setting status to 'issued' if the unit is expired or lacks a
--     passed laboratory test.
-- ============================================================================
DROP TRIGGER IF EXISTS trg_validate_unit_status_update;

DELIMITER //

CREATE TRIGGER trg_validate_unit_status_update
BEFORE UPDATE ON Blood_Unit
FOR EACH ROW
BEGIN
    DECLARE v_pass_count INT DEFAULT 0;

    -- Prevent reverting already issued units
    IF OLD.status = 'issued' AND NEW.status <> 'issued' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot change status of an already issued blood unit.';
    END IF;

    -- Prevent reverting already discarded units
    IF OLD.status = 'discarded' AND NEW.status <> 'discarded' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot change status of an already discarded blood unit.';
    END IF;

    -- Validate requirements before allowing status = 'issued'
    IF NEW.status = 'issued' THEN
        IF NEW.expiry_date < CURDATE() THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Cannot issue an expired blood unit.';
        END IF;

        SELECT COUNT(*)
          INTO v_pass_count
        FROM Test
        WHERE unit_id = NEW.unit_id
          AND result = 'pass';

        IF v_pass_count = 0 THEN
            SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'Cannot issue a blood unit without a passed lab test.';
        END IF;
    END IF;
END //

DELIMITER ;
