-- ============================================================================
-- Blood Bank Management System — Phase 3 Verification Queries (MySQL 8.0+)
-- Confirms table creation, row counts, normalized JOIN reconstruction, and
-- foreign-key referential integrity.
-- ============================================================================

USE blood_bank_management;

-- ----------------------------------------------------------------------------
-- 1. List all tables in the database (expect 11 tables)
-- ----------------------------------------------------------------------------
SHOW TABLES;

-- ----------------------------------------------------------------------------
-- 2. Row count summary across all 11 tables
-- ----------------------------------------------------------------------------
SELECT 'Blood_Group'   AS table_name, COUNT(*) AS row_count FROM Blood_Group
UNION ALL SELECT 'Blood_Bank',    COUNT(*) FROM Blood_Bank
UNION ALL SELECT 'Donor',         COUNT(*) FROM Donor
UNION ALL SELECT 'Donation',      COUNT(*) FROM Donation
UNION ALL SELECT 'Blood_Unit',    COUNT(*) FROM Blood_Unit
UNION ALL SELECT 'Patient',       COUNT(*) FROM Patient
UNION ALL SELECT 'Hospital',      COUNT(*) FROM Hospital
UNION ALL SELECT 'Blood_Request', COUNT(*) FROM Blood_Request
UNION ALL SELECT 'Staff',         COUNT(*) FROM Staff
UNION ALL SELECT 'Test',          COUNT(*) FROM Test
UNION ALL SELECT 'Request_Unit',  COUNT(*) FROM Request_Unit;

-- ----------------------------------------------------------------------------
-- 3. JOIN Query 1: Donor and donation details
-- ----------------------------------------------------------------------------
SELECT
    dn.donation_id,
    d.donor_id,
    d.name AS donor_name,
    bg.blood_group_name,
    bb.bank_name,
    dn.donation_date,
    dn.quantity_ml
FROM Donation dn
INNER JOIN Donor d        ON dn.donor_id = d.donor_id
INNER JOIN Blood_Group bg ON d.blood_group_id = bg.blood_group_id
INNER JOIN Blood_Bank bb  ON dn.bank_id = bb.bank_id
ORDER BY dn.donation_date DESC, dn.donation_id;

-- ----------------------------------------------------------------------------
-- 4. JOIN Query 2: Blood unit testing and status details
-- ----------------------------------------------------------------------------
SELECT
    bu.unit_id,
    bu.donation_id,
    bg.blood_group_name,
    bu.collection_date,
    bu.expiry_date,
    bu.status AS unit_status,
    t.test_id,
    t.test_date,
    COALESCE(t.result, 'not tested') AS test_result
FROM Blood_Unit bu
INNER JOIN Blood_Group bg ON bu.blood_group_id = bg.blood_group_id
INNER JOIN Donation dn    ON bu.donation_id = dn.donation_id
LEFT JOIN Test t          ON bu.unit_id = t.unit_id
ORDER BY bu.unit_id;

-- ----------------------------------------------------------------------------
-- 5. JOIN Query 3: Hospital blood requests and unit allocations
-- ----------------------------------------------------------------------------
SELECT
    br.request_id,
    p.name AS patient_name,
    h.hospital_name,
    bg.blood_group_name AS requested_group,
    br.quantity,
    br.request_date,
    br.status AS request_status,
    ru.unit_id,
    ru.allocation_status,
    ru.allocated_date,
    ru.issued_date
FROM Blood_Request br
INNER JOIN Patient p       ON br.patient_id = p.patient_id
INNER JOIN Hospital h      ON br.hospital_id = h.hospital_id
INNER JOIN Blood_Group bg  ON br.blood_group_id = bg.blood_group_id
LEFT JOIN Request_Unit ru  ON br.request_id = ru.request_id
LEFT JOIN Blood_Unit bu    ON ru.unit_id = bu.unit_id
ORDER BY br.request_id, ru.unit_id;

-- ----------------------------------------------------------------------------
-- 6. Referential Integrity (FK) Error Test (commented out so script finishes)
--    Uncomment and run individually to verify FK enforcement:
--    Expected Error Code: 1452 — Cannot add or update a child row
-- ----------------------------------------------------------------------------
-- INSERT INTO Donation (donor_id, bank_id, donation_date, quantity_ml)
-- VALUES (9999, 1, CURDATE(), 450.00);
