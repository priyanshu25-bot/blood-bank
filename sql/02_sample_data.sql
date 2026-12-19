-- ============================================================================
-- Blood Bank Management System — Sample Data (MySQL 8.0+)
-- Uses relative dates (CURDATE()) so expiry & donor eligibility tests never
-- go stale. Designed to match all Phase 3 & Phase 4 demo test cases.
-- ============================================================================

USE blood_bank_management;

-- ----------------------------------------------------------------------------
-- 1. Blood_Group (IDs 1..8)
-- ----------------------------------------------------------------------------
INSERT INTO Blood_Group (blood_group_id, blood_group_name) VALUES
    (1, 'A+'),
    (2, 'A-'),
    (3, 'B+'),
    (4, 'B-'),
    (5, 'AB+'),
    (6, 'AB-'),
    (7, 'O+'),
    (8, 'O-');

-- ----------------------------------------------------------------------------
-- 2. Blood_Bank (IDs 1..2)
-- ----------------------------------------------------------------------------
INSERT INTO Blood_Bank (bank_id, bank_name, location, contact_no) VALUES
    (1, 'City Central Blood Bank',   'Sector 17, Chandigarh', '0172-2701122'),
    (2, 'Metro Lifeline Blood Bank', 'Phase 7, Mohali',       '0172-2223344');

-- ----------------------------------------------------------------------------
-- 3. Donor (IDs 1..9)
--    1 = Rahul Sharma (O+, donated 30d ago  -> Not Eligible (90-Day Wait))
--    2 = Neha Verma   (A+, donated 120d ago -> Eligible)
--    3 = Aman Gill    (B+, age 17, no donations -> Not Eligible (Age Limit))
--    9 = Rohan Kapoor (B+, adult donor supplying B+ units 5, 6, 15)
-- ----------------------------------------------------------------------------
INSERT INTO Donor (donor_id, name, age, gender, phone, address, blood_group_id) VALUES
    (1, 'Rahul Sharma', 24, 'Male',   '9815011001', 'Sector 22, Chandigarh', 7),
    (2, 'Neha Verma',   29, 'Female', '9815011002', 'Sector 35, Chandigarh', 1),
    (3, 'Aman Gill',    17, 'Male',   '9815011003', 'Phase 3B2, Mohali',     3),
    (4, 'Priya Nair',   31, 'Female', '9815011004', 'Sector 15, Panchkula',  2),
    (5, 'Vikram Rao',   27, 'Male',   '9815011005', 'Sector 44, Chandigarh', 5),
    (6, 'Ananya Sen',   26, 'Female', '9815011006', 'Sector 11, Chandigarh', 8),
    (7, 'Karan Mehta',  34, 'Male',   '9815011007', 'Phase 10, Mohali',      1),
    (8, 'Sneha Iyer',   28, 'Female', '9815011008', 'Sector 20, Panchkula',  7),
    (9, 'Rohan Kapoor', 30, 'Male',   '9815011009', 'Sector 8, Chandigarh',  3);

-- ----------------------------------------------------------------------------
-- 4. Donation (IDs 1..12)
--    Donor 1 latest: 30d ago | Donor 2 latest: 120d ago | Donor 3: none
--    Every blood unit below matches its donation's donor blood group.
-- ----------------------------------------------------------------------------
INSERT INTO Donation (donation_id, donor_id, bank_id, donation_date, quantity_ml) VALUES
    (1,  7, 1, DATE_SUB(CURDATE(), INTERVAL 10 DAY),  450.00), -- A+  -> units 1, 2, 3
    (2,  4, 1, DATE_SUB(CURDATE(), INTERVAL 10 DAY),  450.00), -- A-  -> unit 4
    (3,  5, 2, DATE_SUB(CURDATE(), INTERVAL 10 DAY),  450.00), -- AB+ -> unit 7
    (4,  8, 1, DATE_SUB(CURDATE(), INTERVAL 10 DAY),  450.00), -- O+  -> units 8, 9, 10, 11
    (5,  6, 2, DATE_SUB(CURDATE(), INTERVAL 10 DAY),  450.00), -- O-  -> unit 12
    (6,  8, 2, DATE_SUB(CURDATE(), INTERVAL 50 DAY),  450.00), -- O+  -> unit 13 (expired)
    (7,  7, 2, DATE_SUB(CURDATE(), INTERVAL 50 DAY),  450.00), -- A+  -> unit 14 (expired)
    (8,  1, 1, DATE_SUB(CURDATE(), INTERVAL 30 DAY),  450.00), -- O+  -> donor 1 wait check
    (9,  2, 1, DATE_SUB(CURDATE(), INTERVAL 120 DAY), 450.00), -- A+  -> donor 2 eligible check
    (10, 7, 1, DATE_SUB(CURDATE(), INTERVAL 2 DAY),   450.00), -- A+  -> unit 16 (quarantined)
    (11, 9, 2, DATE_SUB(CURDATE(), INTERVAL 10 DAY),  450.00), -- B+  -> units 5, 6
    (12, 9, 1, DATE_SUB(CURDATE(), INTERVAL 2 DAY),   450.00); -- B+  -> unit 15 (quarantined)

-- ----------------------------------------------------------------------------
-- 5. Blood_Unit (IDs 1..16)
--    1..12  : available, non-expired (A+:3, A-:1, B+:2, B-:0, AB+:1, AB-:0, O+:4, O-:1)
--    13..14 : expired-but-still-'available' (for mark_expired_blood_units())
--    15     : quarantined, no test (for Trigger 1 pass test)
--    16     : quarantined, no test (for Trigger 2 blocked-issue test)
-- ----------------------------------------------------------------------------
INSERT INTO Blood_Unit (unit_id, donation_id, blood_group_id, collection_date, expiry_date, status) VALUES
    (1,  1,  1, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (2,  1,  1, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (3,  1,  1, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (4,  2,  2, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (5,  11, 3, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (6,  11, 3, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (7,  3,  5, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (8,  4,  7, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (9,  4,  7, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (10, 4,  7, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (11, 4,  7, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (12, 5,  8, DATE_SUB(CURDATE(), INTERVAL 10 DAY), DATE_ADD(CURDATE(), INTERVAL 32 DAY), 'available'),
    (13, 6,  7, DATE_SUB(CURDATE(), INTERVAL 50 DAY), DATE_SUB(CURDATE(), INTERVAL 8 DAY),  'available'),
    (14, 7,  1, DATE_SUB(CURDATE(), INTERVAL 50 DAY), DATE_SUB(CURDATE(), INTERVAL 8 DAY),  'available'),
    (15, 12, 3, DATE_SUB(CURDATE(), INTERVAL 2 DAY),  DATE_ADD(CURDATE(), INTERVAL 40 DAY), 'quarantined'),
    (16, 10, 1, DATE_SUB(CURDATE(), INTERVAL 2 DAY),  DATE_ADD(CURDATE(), INTERVAL 40 DAY), 'quarantined');

-- ----------------------------------------------------------------------------
-- 6. Patient (IDs 1..4)
-- ----------------------------------------------------------------------------
INSERT INTO Patient (patient_id, name, age, gender, blood_group_id) VALUES
    (1, 'Riya Kapoor',    27, 'Female', 1), -- A+
    (2, 'Arjun Malhotra', 45, 'Male',   3), -- B+
    (3, 'Meera Joshi',    36, 'Female', 7), -- O+
    (4, 'Dev Patel',      52, 'Male',   2); -- A-

-- ----------------------------------------------------------------------------
-- 7. Hospital (IDs 1..3)
-- ----------------------------------------------------------------------------
INSERT INTO Hospital (hospital_id, hospital_name, location, contact_no) VALUES
    (1, 'PGIMER Hospital',               'Sector 12, Chandigarh', '0172-2747585'),
    (2, 'Fortis Hospital',               'Sector 62, Mohali',     '0172-4692222'),
    (3, 'Max Super Speciality Hospital', 'Phase 6, Mohali',       '0172-5212000');

-- ----------------------------------------------------------------------------
-- 8. Blood_Request (IDs 1..4)
--    Request 1 (patient 1, hospital 1, A+, qty 1, pending) is used by Procedure 2
-- ----------------------------------------------------------------------------
INSERT INTO Blood_Request (request_id, patient_id, hospital_id, blood_group_id, quantity, request_date, status) VALUES
    (1, 1, 1, 1, 1, DATE_SUB(CURDATE(), INTERVAL 1 DAY), 'pending'),
    (2, 2, 2, 3, 2, DATE_SUB(CURDATE(), INTERVAL 2 DAY), 'approved'),
    (3, 3, 3, 7, 2, DATE_SUB(CURDATE(), INTERVAL 3 DAY), 'approved'),
    (4, 4, 1, 2, 1, DATE_SUB(CURDATE(), INTERVAL 4 DAY), 'pending');

-- ----------------------------------------------------------------------------
-- 9. Staff (IDs 1..4)
-- ----------------------------------------------------------------------------
INSERT INTO Staff (staff_id, name, role, phone, bank_id) VALUES
    (1, 'Dr. Sunita Verma', 'Medical Officer',    '9876011001', 1),
    (2, 'Rajesh Kumar',     'Lab Technician',     '9876011002', 1),
    (3, 'Pooja Sharma',     'Blood Bank Manager', '9876011003', 2),
    (4, 'Amit Singh',       'Lab Technician',     '9876011004', 2);

-- ----------------------------------------------------------------------------
-- 10. Test (IDs 1..12)
--     Passed lab tests for units 1..12. NO rows for quarantined units 15 & 16.
-- ----------------------------------------------------------------------------
INSERT INTO Test (test_id, unit_id, test_date, result) VALUES
    (1,  1,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (2,  2,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (3,  3,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (4,  4,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (5,  5,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (6,  6,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (7,  7,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (8,  8,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (9,  9,  DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (10, 10, DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (11, 11, DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass'),
    (12, 12, DATE_SUB(CURDATE(), INTERVAL 9 DAY), 'pass');

-- ----------------------------------------------------------------------------
-- 11. Request_Unit (2 sample allocation rows; request 1 & unit 2 untouched)
-- ----------------------------------------------------------------------------
INSERT INTO Request_Unit (request_id, unit_id, allocation_status, allocated_date, issued_date) VALUES
    (2, 5, 'considered', DATE_SUB(CURDATE(), INTERVAL 1 DAY), NULL),
    (3, 8, 'reserved',   DATE_SUB(CURDATE(), INTERVAL 2 DAY), NULL);
