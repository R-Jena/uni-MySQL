-- Topic: View Security and Data Integrity Using WITH CHECK OPTION
-- Concepts: WITH CHECK OPTION, LOCAL vs CASCADED Check Option, Chained Views,
--           Boundary-Enforced INSERT/UPDATE/DELETE, ALTER VIEW, DROP VIEW

CREATE DATABASE IF NOT EXISTS uni_mysql_subqueries_views;
USE uni_mysql_subqueries_views;

DROP VIEW IF EXISTS vw_high_value_cascaded;
DROP VIEW IF EXISTS vw_high_value_local;
DROP VIEW IF EXISTS vw_active_accounts;
DROP TABLE IF EXISTS bank_accounts;

-- 1. Create base table and insert 6 sample accounts
CREATE TABLE bank_accounts (
    account_id INT PRIMARY KEY,
    holder_name VARCHAR(60) NOT NULL,
    account_type ENUM('SAVINGS', 'CURRENT') NOT NULL,
    balance DECIMAL(12, 2) NOT NULL,
    status ENUM('ACTIVE', 'FROZEN', 'CLOSED') NOT NULL DEFAULT 'ACTIVE'
) ENGINE=InnoDB;

INSERT INTO bank_accounts (account_id, holder_name, account_type, balance, status) VALUES
    (201, 'Aarav Kulkarni', 'SAVINGS', 85000.00, 'ACTIVE'),
    (202, 'Sneha Patil', 'CURRENT', 145000.00, 'ACTIVE'),
    (203, 'Rohan Deshmukh', 'SAVINGS', 22000.00, 'ACTIVE'),
    (204, 'Kavya Nair', 'SAVINGS', 64000.00, 'FROZEN'),
    (205, 'Siddharth Verma', 'CURRENT', 52000.00, 'ACTIVE'),
    (206, 'Meera Iyer', 'SAVINGS', 15000.00, 'CLOSED');

-- 2. Base view WITHOUT WITH CHECK OPTION
CREATE OR REPLACE VIEW vw_active_accounts AS
SELECT account_id, holder_name, account_type, balance, status
FROM bank_accounts
WHERE status = 'ACTIVE';

-- 3. Chained view with WITH LOCAL CHECK OPTION
-- Enforces only THIS view's WHERE clause (balance >= 50000), NOT the parent view's predicate
-- because vw_active_accounts itself has no CHECK OPTION.
CREATE OR REPLACE VIEW vw_high_value_local AS
SELECT account_id, holder_name, account_type, balance, status
FROM vw_active_accounts
WHERE balance >= 50000.00
WITH LOCAL CHECK OPTION;

-- 4. Chained view with WITH CASCADED CHECK OPTION (default when keyword is omitted)
-- Enforces BOTH this view's condition (balance >= 50000) AND all underlying view conditions (status = 'ACTIVE').
CREATE OR REPLACE VIEW vw_high_value_cascaded AS
SELECT account_id, holder_name, account_type, balance, status
FROM vw_active_accounts
WHERE balance >= 50000.00
WITH CASCADED CHECK OPTION;

SELECT * FROM vw_high_value_cascaded ORDER BY balance DESC;

-- 5. Valid INSERT and UPDATE through vw_high_value_cascaded (satisfies both predicates)
INSERT INTO vw_high_value_cascaded (account_id, holder_name, account_type, balance, status)
VALUES (207, 'Omkar Joshi', 'SAVINGS', 90000.00, 'ACTIVE');

UPDATE vw_high_value_cascaded
SET balance = balance + 10000.00
WHERE account_id = 205;

-- 6. Demonstrating LOCAL vs CASCADED difference:
-- Succeeds via LOCAL: satisfies balance >= 50000 even though status = 'FROZEN' violates vw_active_accounts
INSERT INTO vw_high_value_local (account_id, holder_name, account_type, balance, status)
VALUES (208, 'Nikhil Pawar', 'SAVINGS', 75000.00, 'FROZEN');

-- Row 208 exists in bank_accounts, but is invisible through vw_high_value_local
SELECT * FROM bank_accounts WHERE account_id = 208;
SELECT * FROM vw_high_value_local WHERE account_id = 208;

-- 7. Rejected operations under CASCADED (uncomment to observe Error 1369: CHECK OPTION failed)
-- Fails parent view condition (status <> 'ACTIVE')
-- INSERT INTO vw_high_value_cascaded (account_id, holder_name, account_type, balance, status)
-- VALUES (209, 'Riya Shah', 'SAVINGS', 80000.00, 'FROZEN');

-- Fails current view condition (balance drops below 50000)
-- UPDATE vw_high_value_cascaded SET balance = 10000.00 WHERE account_id = 201;

-- 8. Tighten the parent view using ALTER VIEW and clean up test data via DELETE
ALTER VIEW vw_active_accounts AS
SELECT account_id, holder_name, account_type, balance, status
FROM bank_accounts
WHERE status = 'ACTIVE'
WITH CHECK OPTION;

-- Delete test row inserted via LOCAL bypass and one closed account
DELETE FROM bank_accounts WHERE account_id IN (206, 208);

-- Delete via view (removes only if row is visible in the view)
DELETE FROM vw_high_value_cascaded WHERE account_id = 207;

-- 9. Inspect CHECK_OPTION metadata and drop redundant LOCAL view
SELECT TABLE_NAME AS view_name, IS_UPDATABLE, CHECK_OPTION
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = 'uni_mysql_subqueries_views'
  AND TABLE_NAME LIKE 'vw_%account%' OR TABLE_NAME LIKE 'vw_high_value%';

DROP VIEW IF EXISTS vw_high_value_local;

SELECT * FROM vw_high_value_cascaded ORDER BY account_id;
