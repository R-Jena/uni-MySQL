-- Topic: Core Retail Banking Case Study
-- Concepts: Branches, Customers, Accounts, Ledger Transactions,
--           ACID Transfer with FOR UPDATE, Rollback Demo, ALTER,
--           Upsert Account Opening/Credit, Dormant DELETE, Branch Analytics

CREATE DATABASE IF NOT EXISTS uni_mysql_case_banking;
USE uni_mysql_case_banking;

DROP VIEW IF EXISTS vw_branch_deposit_summary;
DROP TABLE IF EXISTS ledger_entries;
DROP TABLE IF EXISTS accounts;
DROP TABLE IF EXISTS customers;
DROP TABLE IF EXISTS branches;

-- 1. Create normalized banking schema
CREATE TABLE branches (
    branch_code VARCHAR(10) PRIMARY KEY,
    branch_name VARCHAR(50) NOT NULL,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE customers (
    cust_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    phone CHAR(10) NOT NULL UNIQUE,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE accounts (
    account_no INT PRIMARY KEY,
    cust_id INT NOT NULL,
    branch_code VARCHAR(10) NOT NULL,
    account_type ENUM('SAVINGS', 'CURRENT', 'FD') NOT NULL,
    balance DECIMAL(14, 2) NOT NULL,
    status ENUM('ACTIVE', 'DORMANT', 'CLOSED') NOT NULL DEFAULT 'ACTIVE',
    CONSTRAINT chk_bank_bal CHECK (balance >= 0.00),
    CONSTRAINT fk_acc_cust
        FOREIGN KEY (cust_id) REFERENCES customers(cust_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_acc_branch
        FOREIGN KEY (branch_code) REFERENCES branches(branch_code)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE ledger_entries (
    entry_id INT AUTO_INCREMENT PRIMARY KEY,
    account_no INT NOT NULL,
    txn_type ENUM('DEPOSIT', 'WITHDRAWAL', 'TRANSFER_IN', 'TRANSFER_OUT') NOT NULL,
    amount DECIMAL(12, 2) NOT NULL,
    txn_timestamp DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT chk_entry_amt CHECK (amount > 0.00),
    CONSTRAINT fk_led_acc
        FOREIGN KEY (account_no) REFERENCES accounts(account_no)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 2. Seed 5-6 sample records per table
INSERT INTO branches VALUES
    ('BR-PNQ1', 'Nigdi Pradhikaran', 'Pune'),
    ('BR-PNQ2', 'Shivajinagar Main', 'Pune'),
    ('BR-BOM1', 'Bandra Kurla Complex', 'Mumbai'),
    ('BR-BLR1', 'Indiranagar Hub', 'Bengaluru'),
    ('BR-NGP1', 'Sitabuldi Central', 'Nagpur');

INSERT INTO customers VALUES
    (1, 'Aarav Kulkarni', '9876543210', 'Pune'),
    (2, 'Sneha Patil', '9876543211', 'Pune'),
    (3, 'Rohan Deshmukh', '9876543212', 'Mumbai'),
    (4, 'Kavya Nair', '9876543213', 'Bengaluru'),
    (5, 'Siddharth Verma', '9876543214', 'Nagpur'),
    (6, 'Meera Iyer', '9876543215', 'Pune');

INSERT INTO accounts VALUES
    (1001, 1, 'BR-PNQ1', 'SAVINGS', 85000.00, 'ACTIVE'),
    (1002, 2, 'BR-PNQ1', 'CURRENT', 140000.00, 'ACTIVE'),
    (1003, 3, 'BR-BOM1', 'SAVINGS', 62000.00, 'ACTIVE'),
    (1004, 4, 'BR-BLR1', 'FD', 250000.00, 'ACTIVE'),
    (1005, 5, 'BR-NGP1', 'SAVINGS', 19000.00, 'DORMANT'),
    (1006, 6, 'BR-PNQ2', 'SAVINGS', 0.00, 'CLOSED');

INSERT INTO ledger_entries (account_no, txn_type, amount) VALUES
    (1001, 'DEPOSIT', 85000.00),
    (1002, 'DEPOSIT', 140000.00),
    (1003, 'DEPOSIT', 62000.00),
    (1004, 'DEPOSIT', 250000.00),
    (1005, 'DEPOSIT', 19000.00);

-- 3. ALTER customers to add KYC verification flag
ALTER TABLE customers
    ADD COLUMN kyc_verified BOOLEAN NOT NULL DEFAULT TRUE;

UPDATE customers
SET kyc_verified = FALSE
WHERE cust_id = 5;

-- 4. Atomic inter-account transfer with deadlock-safe ascending lock order
START TRANSACTION;

SELECT account_no, balance
FROM accounts
WHERE account_no IN (1001, 1003)
ORDER BY account_no ASC
FOR UPDATE;

UPDATE accounts SET balance = balance - 12000.00 WHERE account_no = 1001;
UPDATE accounts SET balance = balance + 12000.00 WHERE account_no = 1003;

INSERT INTO ledger_entries (account_no, txn_type, amount) VALUES
    (1001, 'TRANSFER_OUT', 12000.00),
    (1003, 'TRANSFER_IN', 12000.00);

COMMIT;

-- 5. Demonstrate ROLLBACK on aborted overdraft attempt
START TRANSACTION;

UPDATE accounts SET balance = balance - 5000.00 WHERE account_no = 1005;
INSERT INTO ledger_entries (account_no, txn_type, amount) VALUES (1005, 'WITHDRAWAL', 5000.00);

-- Abort because account 1005 is DORMANT and KYC is unverified
ROLLBACK;

-- 6. Upsert: credit interest to existing account 1001 and open new account 1007
INSERT INTO accounts (account_no, cust_id, branch_code, account_type, balance, status) VALUES
    (1001, 1, 'BR-PNQ1', 'SAVINGS', 2500.00, 'ACTIVE'),
    (1007, 6, 'BR-PNQ2', 'SAVINGS', 35000.00, 'ACTIVE') AS incoming
ON DUPLICATE KEY UPDATE
    balance = accounts.balance + incoming.balance;

-- 7. Remove zero-balance closed account cleanly
DELETE FROM accounts
WHERE status = 'CLOSED' AND balance = 0.00;

-- 8. Branch deposit view and subquery comparison against branch average
CREATE OR REPLACE VIEW vw_branch_deposit_summary AS
SELECT
    b.branch_code,
    b.branch_name,
    b.city,
    COUNT(a.account_no) AS active_accounts,
    COALESCE(SUM(a.balance), 0.00) AS total_deposits
FROM branches b
LEFT JOIN accounts a ON b.branch_code = a.branch_code AND a.status = 'ACTIVE'
GROUP BY b.branch_code, b.branch_name, b.city;

SELECT * FROM vw_branch_deposit_summary ORDER BY total_deposits DESC;

-- Accounts holding balances above their own branch average
SELECT a.account_no, c.full_name, a.branch_code, a.balance
FROM accounts a
INNER JOIN customers c ON a.cust_id = c.cust_id
WHERE a.balance > (
    SELECT AVG(a2.balance)
    FROM accounts a2
    WHERE a2.branch_code = a.branch_code
)
ORDER BY a.balance DESC;
