-- ============================================================================
-- Blood Bank Management System — Phase 2 Database Schema (MySQL 8.0+)
-- Author  : Priyanshu Singh (Roll No. 2510992629)
-- Database: blood_bank_management
-- Tables  : 11 normalized tables with PKs, UNIQUE, CHECK, and FK constraints
-- ============================================================================

CREATE DATABASE IF NOT EXISTS blood_bank_management
    CHARACTER SET utf8mb4
    COLLATE utf8mb4_0900_ai_ci;

USE blood_bank_management;

-- Optional clean reset (uncomment in reverse dependency order if needed)
-- DROP TABLE IF EXISTS Request_Unit;
-- DROP TABLE IF EXISTS Test;
-- DROP TABLE IF EXISTS Staff;
-- DROP TABLE IF EXISTS Blood_Request;
-- DROP TABLE IF EXISTS Hospital;
-- DROP TABLE IF EXISTS Patient;
-- DROP TABLE IF EXISTS Blood_Unit;
-- DROP TABLE IF EXISTS Donation;
-- DROP TABLE IF EXISTS Donor;
-- DROP TABLE IF EXISTS Blood_Bank;
-- DROP TABLE IF EXISTS Blood_Group;

-- ----------------------------------------------------------------------------
-- 1. Reference & Facility Tables
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS Blood_Group (
    blood_group_id   INT          NOT NULL AUTO_INCREMENT,
    blood_group_name VARCHAR(3)   NOT NULL,
    CONSTRAINT pk_blood_group PRIMARY KEY (blood_group_id),
    CONSTRAINT uq_blood_group_name UNIQUE (blood_group_name),
    CONSTRAINT chk_blood_group_name CHECK (
        blood_group_name IN ('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-')
    )
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Blood_Bank (
    bank_id    INT          NOT NULL AUTO_INCREMENT,
    bank_name  VARCHAR(120) NOT NULL,
    location   VARCHAR(200) NOT NULL,
    contact_no VARCHAR(20)  NOT NULL,
    CONSTRAINT pk_blood_bank PRIMARY KEY (bank_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ----------------------------------------------------------------------------
-- 2. Donor, Donation & Blood Unit Tables
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS Donor (
    donor_id       INT          NOT NULL AUTO_INCREMENT,
    name           VARCHAR(100) NOT NULL,
    age            SMALLINT     NOT NULL,
    gender         VARCHAR(20)  NOT NULL,
    phone          VARCHAR(20)  NOT NULL,
    address        VARCHAR(255) NOT NULL,
    blood_group_id INT          NOT NULL,
    CONSTRAINT pk_donor PRIMARY KEY (donor_id),
    CONSTRAINT chk_donor_age CHECK (age BETWEEN 0 AND 120),
    CONSTRAINT chk_donor_gender CHECK (
        gender IN ('Female', 'Male', 'Other', 'Prefer not to say')
    ),
    CONSTRAINT fk_donor_blood_group
        FOREIGN KEY (blood_group_id) REFERENCES Blood_Group (blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Donation (
    donation_id   INT          NOT NULL AUTO_INCREMENT,
    donor_id      INT          NOT NULL,
    bank_id       INT          NOT NULL,
    donation_date DATE         NOT NULL,
    quantity_ml   DECIMAL(7,2) NOT NULL,
    CONSTRAINT pk_donation PRIMARY KEY (donation_id),
    CONSTRAINT chk_donation_quantity_ml CHECK (quantity_ml > 0),
    CONSTRAINT fk_donation_donor
        FOREIGN KEY (donor_id) REFERENCES Donor (donor_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_donation_bank
        FOREIGN KEY (bank_id) REFERENCES Blood_Bank (bank_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Blood_Unit (
    unit_id         INT         NOT NULL AUTO_INCREMENT,
    donation_id     INT         NOT NULL,
    blood_group_id  INT         NOT NULL,
    collection_date DATE        NOT NULL,
    expiry_date     DATE        NOT NULL,
    status          VARCHAR(20) NOT NULL,
    CONSTRAINT pk_blood_unit PRIMARY KEY (unit_id),
    CONSTRAINT chk_blood_unit_dates CHECK (expiry_date > collection_date),
    CONSTRAINT chk_blood_unit_status CHECK (
        status IN ('available', 'reserved', 'issued', 'discarded', 'expired', 'quarantined')
    ),
    CONSTRAINT fk_blood_unit_donation
        FOREIGN KEY (donation_id) REFERENCES Donation (donation_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_blood_unit_blood_group
        FOREIGN KEY (blood_group_id) REFERENCES Blood_Group (blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ----------------------------------------------------------------------------
-- 3. Patient, Hospital & Blood Request Tables
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS Patient (
    patient_id     INT          NOT NULL AUTO_INCREMENT,
    name           VARCHAR(100) NOT NULL,
    age            SMALLINT     NOT NULL,
    gender         VARCHAR(20)  NOT NULL,
    blood_group_id INT          NOT NULL,
    CONSTRAINT pk_patient PRIMARY KEY (patient_id),
    CONSTRAINT chk_patient_age CHECK (age BETWEEN 0 AND 120),
    CONSTRAINT chk_patient_gender CHECK (
        gender IN ('Female', 'Male', 'Other', 'Prefer not to say')
    ),
    CONSTRAINT fk_patient_blood_group
        FOREIGN KEY (blood_group_id) REFERENCES Blood_Group (blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Hospital (
    hospital_id   INT          NOT NULL AUTO_INCREMENT,
    hospital_name VARCHAR(150) NOT NULL,
    location      VARCHAR(200) NOT NULL,
    contact_no    VARCHAR(20)  NOT NULL,
    CONSTRAINT pk_hospital PRIMARY KEY (hospital_id)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Blood_Request (
    request_id     INT         NOT NULL AUTO_INCREMENT,
    patient_id     INT         NOT NULL,
    hospital_id    INT         NOT NULL,
    blood_group_id INT         NOT NULL,
    quantity       INT         NOT NULL,
    request_date   DATE        NOT NULL,
    status         VARCHAR(24) NOT NULL DEFAULT 'pending',
    CONSTRAINT pk_blood_request PRIMARY KEY (request_id),
    CONSTRAINT chk_blood_request_quantity CHECK (quantity > 0),
    CONSTRAINT chk_blood_request_status CHECK (
        status IN ('pending', 'approved', 'partially_fulfilled', 'fulfilled', 'cancelled')
    ),
    CONSTRAINT fk_blood_request_patient
        FOREIGN KEY (patient_id) REFERENCES Patient (patient_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_blood_request_hospital
        FOREIGN KEY (hospital_id) REFERENCES Hospital (hospital_id)
        ON UPDATE CASCADE ON DELETE RESTRICT,
    CONSTRAINT fk_blood_request_blood_group
        FOREIGN KEY (blood_group_id) REFERENCES Blood_Group (blood_group_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

-- ----------------------------------------------------------------------------
-- 4. Staff, Lab Testing & Request Allocation Tables
-- ----------------------------------------------------------------------------

CREATE TABLE IF NOT EXISTS Staff (
    staff_id INT          NOT NULL AUTO_INCREMENT,
    name     VARCHAR(100) NOT NULL,
    role     VARCHAR(60)  NOT NULL,
    phone    VARCHAR(20)  NOT NULL,
    bank_id  INT          NOT NULL,
    CONSTRAINT pk_staff PRIMARY KEY (staff_id),
    CONSTRAINT fk_staff_bank
        FOREIGN KEY (bank_id) REFERENCES Blood_Bank (bank_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Test (
    test_id   INT         NOT NULL AUTO_INCREMENT,
    unit_id   INT         NOT NULL,
    test_date DATE        NOT NULL,
    result    VARCHAR(20) NOT NULL,
    CONSTRAINT pk_test PRIMARY KEY (test_id),
    CONSTRAINT chk_test_result CHECK (
        result IN ('pass', 'fail', 'pending', 'inconclusive')
    ),
    CONSTRAINT fk_test_unit
        FOREIGN KEY (unit_id) REFERENCES Blood_Unit (unit_id)
        ON UPDATE CASCADE ON DELETE RESTRICT
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;

CREATE TABLE IF NOT EXISTS Request_Unit (
    request_id        INT         NOT NULL,
    unit_id           INT         NOT NULL,
    allocation_status VARCHAR(20) NOT NULL DEFAULT 'considered',
    allocated_date    DATE        NOT NULL,
    issued_date       DATE        NULL,
    CONSTRAINT pk_request_unit PRIMARY KEY (request_id, unit_id),
    CONSTRAINT chk_request_unit_status CHECK (
        allocation_status IN ('considered', 'reserved', 'issued', 'released', 'rejected')
    ),
    CONSTRAINT chk_request_unit_dates CHECK (
        issued_date IS NULL OR issued_date >= allocated_date
    ),
    CONSTRAINT fk_request_unit_request
        FOREIGN KEY (request_id) REFERENCES Blood_Request (request_id)
        ON UPDATE CASCADE ON DELETE CASCADE,
    CONSTRAINT fk_request_unit_unit
        FOREIGN KEY (unit_id) REFERENCES Blood_Unit (unit_id)
        ON UPDATE CASCADE ON DELETE CASCADE
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_0900_ai_ci;
