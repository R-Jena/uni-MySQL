-- Topic: ACID Transactions, COMMIT, ROLLBACK, and Autocommit Control
-- Concepts: START TRANSACTION, COMMIT, ROLLBACK, SET autocommit,
--           DDL Implicit Commit Trap, ALTER, Upsert Ledger Sync, DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_transactions;
USE uni_mysql_transactions;

DROP TABLE IF EXISTS transfer_audit_log;
DROP TABLE IF EXISTS bank_accounts;

-- 1. Create InnoDB tables (transactions require a transactional storage engine)
CREATE TABLE bank_accounts (
    account_id INT PRIMARY KEY,
    holder_name VARCHAR(60) NOT NULL,
    balance DECIMAL(12, 2) NOT NULL,
    status ENUM('ACTIVE', 'FROZEN', 'CLOSED') NOT NULL DEFAULT 'ACTIVE',
    CONSTRAINT chk_non_negative_balance CHECK (balance >= 0.00)
) ENGINE=InnoDB;

CREATE TABLE transfer_audit_log (
    log_id INT AUTO_INCREMENT PRIMARY KEY,
    from_account INT NULL,
    to_account INT NULL,
    amount DECIMAL(12, 2) NOT NULL,
    outcome ENUM('COMMITTED', 'ADJUSTED') NOT NULL DEFAULT 'COMMITTED',
    logged_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- Seed 6 accounts
INSERT INTO bank_accounts (account_id, holder_name, balance, status) VALUES
    (101, 'Aarav Kulkarni', 50000.00, 'ACTIVE'),
    (102, 'Sneha Patil', 32000.00, 'ACTIVE'),
    (103, 'Rohan Deshmukh', 18500.00, 'ACTIVE'),
    (104, 'Kavya Nair', 74000.00, 'ACTIVE'),
    (105, 'Siddharth Verma', 12000.00, 'FROZEN'),
    (106, 'Meera Iyer', 0.00, 'CLOSED');

-- 2. Inspect default autocommit setting (1 = every statement auto-commits)
SELECT @@autocommit AS default_autocommit;

-- 3. Schema evolution via ALTER before starting transactional workflows
ALTER TABLE bank_accounts
    ADD COLUMN last_txn_note VARCHAR(80) NOT NULL DEFAULT 'Initial Balance';

-- 4. Atomic fund transfer with COMMIT (Account 101 -> Account 102: 7500.00)
START TRANSACTION;

UPDATE bank_accounts
SET balance = balance - 7500.00,
    last_txn_note = 'Debited 7500 to Acc 102'
WHERE account_id = 101 AND status = 'ACTIVE';

UPDATE bank_accounts
SET balance = balance + 7500.00,
    last_txn_note = 'Credited 7500 from Acc 101'
WHERE account_id = 102 AND status = 'ACTIVE';

INSERT INTO transfer_audit_log (from_account, to_account, amount, outcome)
VALUES (101, 102, 7500.00, 'COMMITTED');

COMMIT;

SELECT * FROM bank_accounts WHERE account_id IN (101, 102);

-- 5. Failed/aborted operation undone cleanly with ROLLBACK
START TRANSACTION;

UPDATE bank_accounts
SET balance = balance - 10000.00,
    last_txn_note = 'Pending Debit'
WHERE account_id = 103;

DELETE FROM bank_accounts
WHERE account_id = 106;

-- Preview uncommitted changes inside the current transaction
SELECT account_id, holder_name, balance, last_txn_note FROM bank_accounts WHERE account_id IN (103, 106);

-- Abort and restore exact pre-transaction state
ROLLBACK;

SELECT account_id, holder_name, balance, last_txn_note FROM bank_accounts WHERE account_id IN (103, 106);

-- 6. Manual transaction mode using SET autocommit = 0 (Upsert + DELETE + COMMIT)
SET autocommit = 0;

INSERT INTO bank_accounts (account_id, holder_name, balance, status, last_txn_note) VALUES
    (104, 'Kavya Nair', 79000.00, 'ACTIVE', 'Interest Credit'),
    (107, 'Omkar Joshi', 25000.00, 'ACTIVE', 'New Account Opening') AS incoming
ON DUPLICATE KEY UPDATE
    balance = incoming.balance,
    last_txn_note = incoming.last_txn_note;

-- Permanently remove closed zero-balance account
DELETE FROM bank_accounts
WHERE status = 'CLOSED' AND balance = 0.00;

COMMIT;

-- 7. Demonstrating DDL Implicit Commit behavior
-- In MySQL, DDL commands (ALTER, CREATE, DROP, TRUNCATE) implicitly COMMIT any open transaction.
START TRANSACTION;

UPDATE bank_accounts
SET balance = balance + 500.00,
    last_txn_note = 'Loyalty Bonus'
WHERE account_id = 103;

-- This ALTER triggers an implicit COMMIT; a subsequent ROLLBACK cannot undo the bonus above
ALTER TABLE transfer_audit_log
    ADD COLUMN channel VARCHAR(20) NOT NULL DEFAULT 'ONLINE';

ROLLBACK;

-- Restore autocommit to standard default before exiting
SET autocommit = 1;

-- 8. Verify final committed state
SELECT * FROM bank_accounts ORDER BY account_id;
SELECT * FROM transfer_audit_log;
