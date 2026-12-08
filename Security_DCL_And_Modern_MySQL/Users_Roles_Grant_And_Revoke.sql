-- Topic: Access Control (DCL), Users, Roles, and Least-Privilege Governance
-- Concepts: CREATE USER, CREATE ROLE, GRANT, REVOKE, Column-Level Privileges,
--           SET DEFAULT ROLE, ALTER USER, ACCOUNT LOCK, SHOW GRANTS, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_security;
USE uni_mysql_security;

-- Clean slate for repeatable runs (requires administrative privileges such as root)
DROP USER IF EXISTS 'temp_contractor'@'localhost';
DROP USER IF EXISTS 'app_analyst'@'localhost';
DROP USER IF EXISTS 'app_reader'@'localhost';
DROP ROLE IF EXISTS 'role_auditor';
DROP ROLE IF EXISTS 'role_analyst';
DROP ROLE IF EXISTS 'role_readonly';
DROP TABLE IF EXISTS financial_records;

-- 1. Create sensitive domain table and seed 6 records
CREATE TABLE financial_records (
    record_id INT PRIMARY KEY,
    department VARCHAR(30) NOT NULL,
    budget_code VARCHAR(15) NOT NULL,
    allocated_amount DECIMAL(12, 2) NOT NULL,
    approver_notes VARCHAR(100) NOT NULL,
    fiscal_year YEAR NOT NULL
) ENGINE=InnoDB;

INSERT INTO financial_records (record_id, department, budget_code, allocated_amount, approver_notes, fiscal_year) VALUES
    (1, 'Engineering', 'ENG-2026-Q1', 450000.00, 'Approved for cloud infra', 2026),
    (2, 'Data Science', 'DS-2026-Q1', 380000.00, 'GPU cluster allocation', 2026),
    (3, 'Security', 'SEC-2026-Q1', 260000.00, 'Zero-trust audit budget', 2026),
    (4, 'Operations', 'OPS-2026-Q1', 190000.00, 'Logistics baseline', 2026),
    (5, 'Research', 'RES-2026-Q1', 310000.00, 'Applied systems lab', 2026),
    (6, 'Legacy Ops', 'LEG-2025-Q4', 75000.00, 'Decommission reserve', 2025);

-- 2. ALTER table to track record classification and apply controlled DML
ALTER TABLE financial_records
    ADD COLUMN sensitivity ENUM('INTERNAL', 'CONFIDENTIAL') NOT NULL DEFAULT 'INTERNAL';

UPDATE financial_records
SET sensitivity = 'CONFIDENTIAL'
WHERE allocated_amount >= 300000.00;

-- 3. Create Role Hierarchy (RBAC - MySQL 8.0+)
CREATE ROLE 'role_readonly', 'role_analyst', 'role_auditor';

-- Least privilege: role_readonly gets column-level SELECT (hides approver_notes)
GRANT SELECT (record_id, department, budget_code, allocated_amount, fiscal_year)
    ON uni_mysql_security.financial_records
    TO 'role_readonly';

-- role_analyst can read all columns, insert, and update allocated_amount
GRANT SELECT, INSERT, UPDATE (allocated_amount, approver_notes)
    ON uni_mysql_security.financial_records
    TO 'role_analyst';

-- role_auditor inherits role_readonly and adds full read access across the schema
GRANT 'role_readonly' TO 'role_auditor';
GRANT SELECT ON uni_mysql_security.* TO 'role_auditor';

-- 4. Create Users with explicit password policies and bind Roles
CREATE USER 'app_reader'@'localhost'
    IDENTIFIED BY 'Reader#Pass2026!'
    PASSWORD EXPIRE INTERVAL 90 DAY;

CREATE USER 'app_analyst'@'localhost'
    IDENTIFIED BY 'Analyst#Pass2026!'
    FAILED_LOGIN_ATTEMPTS 5
    PASSWORD_LOCK_TIME 1;

CREATE USER 'temp_contractor'@'localhost'
    IDENTIFIED BY 'Temp#Pass2026!';

GRANT 'role_readonly' TO 'app_reader'@'localhost';
GRANT 'role_analyst' TO 'app_analyst'@'localhost';
GRANT 'role_auditor' TO 'temp_contractor'@'localhost';

-- Activate assigned roles automatically upon login
SET DEFAULT ROLE ALL TO
    'app_reader'@'localhost',
    'app_analyst'@'localhost',
    'temp_contractor'@'localhost';

-- 5. Inspect effective privileges with SHOW GRANTS
SHOW GRANTS FOR 'app_reader'@'localhost' USING 'role_readonly';
SHOW GRANTS FOR 'app_analyst'@'localhost' USING 'role_analyst';

-- 6. Credential rotation, account suspension, and privilege revocation
ALTER USER 'app_analyst'@'localhost'
    IDENTIFIED BY 'Analyst#Rotated2026!';

ALTER USER 'temp_contractor'@'localhost'
    ACCOUNT LOCK;

REVOKE INSERT
    ON uni_mysql_security.financial_records
    FROM 'role_analyst';

SHOW GRANTS FOR 'role_analyst';

-- 7. Upsert budget revision and prune archived 2025 record
INSERT INTO financial_records (record_id, department, budget_code, allocated_amount, approver_notes, fiscal_year, sensitivity) VALUES
    (4, 'Operations', 'OPS-2026-Q1', 210000.00, 'Revised logistics allocation', 2026, 'INTERNAL'),
    (7, 'Platform', 'PLT-2026-Q2', 340000.00, 'Core database migration', 2026, 'CONFIDENTIAL') AS incoming
ON DUPLICATE KEY UPDATE
    allocated_amount = incoming.allocated_amount,
    approver_notes = incoming.approver_notes,
    sensitivity = incoming.sensitivity;

DELETE FROM financial_records
WHERE fiscal_year < 2026;

-- 8. Clean up offboarded contractor account and verify active users/roles
DROP USER IF EXISTS 'temp_contractor'@'localhost';
DROP ROLE IF EXISTS 'role_auditor';

SELECT User, Host, account_locked
FROM mysql.user
WHERE User IN ('app_reader', 'app_analyst', 'role_readonly', 'role_analyst')
ORDER BY User;

SELECT record_id, department, budget_code, allocated_amount, sensitivity
FROM financial_records
ORDER BY record_id;
