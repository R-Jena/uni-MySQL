-- Topic: Blood Bank Management Case Study
-- Concepts: Normalized Relational Schema, CHECK and FK Constraints,
--           Transactional Blood Issue, ALTER, Conditional UPDATE,
--           Inventory Upsert, Expiration DELETE, Views, Analytics

CREATE DATABASE IF NOT EXISTS uni_mysql_case_blood_bank;
USE uni_mysql_case_blood_bank;

DROP VIEW IF EXISTS vw_temp_critical_stock;
DROP VIEW IF EXISTS vw_blood_availability;
DROP TABLE IF EXISTS blood_requests;
DROP TABLE IF EXISTS blood_inventory;
DROP TABLE IF EXISTS hospitals;
DROP TABLE IF EXISTS blood_donors;

-- 1. Create normalized schema
CREATE TABLE blood_donors (
    donor_id INT PRIMARY KEY,
    donor_name VARCHAR(60) NOT NULL,
    blood_group ENUM('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-') NOT NULL,
    age TINYINT NOT NULL,
    city VARCHAR(30) NOT NULL,
    last_donated_on DATE NULL,
    CONSTRAINT chk_donor_age CHECK (age BETWEEN 18 AND 65)
) ENGINE=InnoDB;

CREATE TABLE blood_inventory (
    blood_group ENUM('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-') PRIMARY KEY,
    units_available INT NOT NULL DEFAULT 0,
    last_updated DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    CONSTRAINT chk_units_non_neg CHECK (units_available >= 0)
) ENGINE=InnoDB;

CREATE TABLE hospitals (
    hospital_id INT PRIMARY KEY,
    hospital_name VARCHAR(70) NOT NULL UNIQUE,
    city VARCHAR(30) NOT NULL,
    contact_phone CHAR(10) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE blood_requests (
    request_id INT PRIMARY KEY,
    hospital_id INT NOT NULL,
    blood_group ENUM('A+', 'A-', 'B+', 'B-', 'AB+', 'AB-', 'O+', 'O-') NOT NULL,
    units_requested INT NOT NULL,
    urgency ENUM('ROUTINE', 'URGENT', 'CRITICAL') NOT NULL DEFAULT 'ROUTINE',
    status ENUM('PENDING', 'FULFILLED', 'REJECTED') NOT NULL DEFAULT 'PENDING',
    requested_on DATE NOT NULL,
    CONSTRAINT chk_req_units CHECK (units_requested > 0),
    CONSTRAINT fk_req_hospital
        FOREIGN KEY (hospital_id) REFERENCES hospitals(hospital_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_req_group
        FOREIGN KEY (blood_group) REFERENCES blood_inventory(blood_group)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 2. Seed 5-6 sample records per table
INSERT INTO blood_donors VALUES
    (1, 'Aarav Kulkarni', 'O+', 22, 'Pune', '2026-07-10'),
    (2, 'Sneha Patil', 'A+', 25, 'Pune', '2026-10-15'),
    (3, 'Rohan Deshmukh', 'B+', 29, 'Mumbai', '2026-06-20'),
    (4, 'Kavya Nair', 'O-', 24, 'Pune', '2026-08-05'),
    (5, 'Siddharth Verma', 'AB+', 31, 'Nagpur', '2026-11-25'),
    (6, 'Meera Iyer', 'B-', 27, 'Pune', '2026-05-12');

INSERT INTO blood_inventory (blood_group, units_available) VALUES
    ('O+', 18),
    ('O-', 6),
    ('A+', 14),
    ('B+', 12),
    ('AB+', 5),
    ('B-', 4);

INSERT INTO hospitals VALUES
    (101, 'Sahyadri Super Specialty', 'Pune', '9822011223'),
    (102, 'Ruby Hall Clinic', 'Pune', '9822044556'),
    (103, 'Deenanath Mangeshkar Hospital', 'Pune', '9822077889'),
    (104, 'Kokilaben Medical Centre', 'Mumbai', '9820012345'),
    (105, 'Orange City Care Hospital', 'Nagpur', '9823098765');

INSERT INTO blood_requests VALUES
    (501, 101, 'O-', 3, 'CRITICAL', 'PENDING', '2026-12-05'),
    (502, 102, 'A+', 4, 'URGENT', 'PENDING', '2026-12-06'),
    (503, 103, 'B+', 5, 'ROUTINE', 'FULFILLED', '2026-12-01'),
    (504, 104, 'O+', 6, 'URGENT', 'FULFILLED', '2026-12-03'),
    (505, 105, 'B-', 8, 'ROUTINE', 'REJECTED', '2026-11-28'),
    (506, 101, 'AB+', 2, 'ROUTINE', 'PENDING', '2026-12-07');

-- 3. ALTER blood_donors to track eligibility (90-day donation cooldown rule)
ALTER TABLE blood_donors
    ADD COLUMN is_eligible BOOLEAN NOT NULL DEFAULT TRUE;

UPDATE blood_donors
SET is_eligible = IF(DATEDIFF('2026-12-08', last_donated_on) >= 90, TRUE, FALSE);

-- 4. Atomic fulfillment of critical request #501 using row-level lock
START TRANSACTION;

SELECT blood_group, units_available
FROM blood_inventory
WHERE blood_group = 'O-'
FOR UPDATE;

UPDATE blood_inventory
SET units_available = units_available - 3
WHERE blood_group = 'O-' AND units_available >= 3;

UPDATE blood_requests
SET status = 'FULFILLED'
WHERE request_id = 501;

COMMIT;

-- 5. Upsert incoming blood donation camp stock into blood_inventory
INSERT INTO blood_inventory (blood_group, units_available) VALUES
    ('O-', 4),
    ('A-', 7) AS incoming
ON DUPLICATE KEY UPDATE
    units_available = blood_inventory.units_available + incoming.units_available;

-- 6. Remove old rejected requests cleanly via DELETE
DELETE FROM blood_requests
WHERE status = 'REJECTED';

-- 7. Views for operational stock visibility and temporary critical stock alert
CREATE OR REPLACE VIEW vw_blood_availability AS
SELECT
    bi.blood_group,
    bi.units_available,
    COUNT(bd.donor_id) AS eligible_donors,
    CASE
        WHEN bi.units_available <= 5 THEN 'LOW'
        WHEN bi.units_available <= 10 THEN 'MODERATE'
        ELSE 'HEALTHY'
    END AS stock_status
FROM blood_inventory bi
LEFT JOIN blood_donors bd
    ON bi.blood_group = bd.blood_group AND bd.is_eligible = TRUE
GROUP BY bi.blood_group, bi.units_available;

CREATE VIEW vw_temp_critical_stock AS
SELECT blood_group, units_available FROM blood_inventory WHERE units_available <= 6;

SELECT * FROM vw_temp_critical_stock;
DROP VIEW IF EXISTS vw_temp_critical_stock;

-- 8. Analytical reporting
SELECT * FROM vw_blood_availability ORDER BY units_available ASC;

SELECT
    h.hospital_name,
    COUNT(br.request_id) AS total_requests,
    SUM(CASE WHEN br.status = 'FULFILLED' THEN br.units_requested ELSE 0 END) AS units_supplied
FROM hospitals h
LEFT JOIN blood_requests br ON h.hospital_id = br.hospital_id
GROUP BY h.hospital_name
ORDER BY units_supplied DESC;
