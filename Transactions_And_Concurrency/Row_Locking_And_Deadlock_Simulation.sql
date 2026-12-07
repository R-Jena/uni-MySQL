-- Topic: InnoDB Row-Level Locking, Queue Skip-Locking, and Deadlock Prevention
-- Concepts: SELECT ... FOR UPDATE, SELECT ... FOR SHARE, NOWAIT, SKIP LOCKED,
--           Consistent Lock Ordering, ALTER, Transactional UPDATE/Upsert/DELETE,
--           INFORMATION_SCHEMA.INNODB_TRX, Two-Session Deadlock Reproduction

CREATE DATABASE IF NOT EXISTS uni_mysql_transactions;
USE uni_mysql_transactions;

DROP TABLE IF EXISTS job_queue;
DROP TABLE IF EXISTS wallet_accounts;

-- 1. Create InnoDB tables and seed 6 wallets and 6 background jobs
CREATE TABLE wallet_accounts (
    wallet_id INT PRIMARY KEY,
    owner_name VARCHAR(60) NOT NULL,
    balance DECIMAL(12, 2) NOT NULL,
    CONSTRAINT chk_wallet_bal CHECK (balance >= 0.00)
) ENGINE=InnoDB;

CREATE TABLE job_queue (
    job_id INT PRIMARY KEY,
    payload VARCHAR(80) NOT NULL,
    status ENUM('PENDING', 'PROCESSING', 'DONE', 'FAILED') NOT NULL DEFAULT 'PENDING',
    worker_id VARCHAR(20) NULL
) ENGINE=InnoDB;

INSERT INTO wallet_accounts (wallet_id, owner_name, balance) VALUES
    (1, 'Aarav Kulkarni', 20000.00),
    (2, 'Sneha Patil', 15000.00),
    (3, 'Rohan Deshmukh', 12000.00),
    (4, 'Kavya Nair', 30000.00),
    (5, 'Siddharth Verma', 8000.00),
    (6, 'Meera Iyer', 5000.00);

INSERT INTO job_queue (job_id, payload, status) VALUES
    (101, 'Generate monthly invoice #101', 'PENDING'),
    (102, 'Send dispatch email #102', 'PENDING'),
    (103, 'Rebuild search index #103', 'PENDING'),
    (104, 'Sync telemetry batch #104', 'PENDING'),
    (105, 'Archive cold logs #105', 'FAILED'),
    (106, 'Verify webhook signature #106', 'PENDING');

-- 2. ALTER wallet_accounts to track revision version for optimistic concurrency support
ALTER TABLE wallet_accounts
    ADD COLUMN version_no INT NOT NULL DEFAULT 1;

-- 3. Shared Lock (FOR SHARE): allows concurrent readers, blocks writers until COMMIT
START TRANSACTION;

SELECT wallet_id, owner_name, balance
FROM wallet_accounts
WHERE wallet_id = 4
FOR SHARE;

COMMIT;

-- 4. Exclusive Lock (FOR UPDATE) with Deadlock-Safe Canonical Ordering
-- Rule: Always lock multiple rows in ascending primary-key order (ORDER BY wallet_id ASC)
-- so two concurrent transfers (1 -> 2 and 2 -> 1) cannot form a circular wait.
START TRANSACTION;

SELECT wallet_id, balance
FROM wallet_accounts
WHERE wallet_id IN (1, 2)
ORDER BY wallet_id ASC
FOR UPDATE;

UPDATE wallet_accounts
SET balance = balance - 3000.00, version_no = version_no + 1
WHERE wallet_id = 1;

UPDATE wallet_accounts
SET balance = balance + 3000.00, version_no = version_no + 1
WHERE wallet_id = 2;

-- Inspect active InnoDB transaction metadata before committing
SELECT trx_id, trx_state, trx_isolation_level, trx_rows_locked, trx_rows_modified
FROM INFORMATION_SCHEMA.INNODB_TRX;

COMMIT;

-- 5. Lock-Free Worker Queue Claim Pattern using FOR UPDATE SKIP LOCKED (MySQL 8.0+)
-- Prevents concurrent workers from contending on or duplicating the same pending job.
START TRANSACTION;

SELECT job_id, payload
FROM job_queue
WHERE status = 'PENDING'
ORDER BY job_id ASC
LIMIT 1
FOR UPDATE SKIP LOCKED;

UPDATE job_queue
SET status = 'PROCESSING', worker_id = 'worker-alpha'
WHERE job_id = 101;

COMMIT;

-- 6. Fail-fast lock acquisition using NOWAIT (raises Error 3572 immediately if row is locked)
START TRANSACTION;

SELECT job_id, status
FROM job_queue
WHERE job_id = 101
FOR UPDATE NOWAIT;

UPDATE job_queue
SET status = 'DONE'
WHERE job_id = 101;

COMMIT;

-- 7. Upsert wallet top-up and prune failed jobs cleanly
INSERT INTO wallet_accounts (wallet_id, owner_name, balance, version_no) VALUES
    (5, 'Siddharth Verma', 2500.00, 1),
    (7, 'Omkar Joshi', 10000.00, 1) AS incoming
ON DUPLICATE KEY UPDATE
    balance = wallet_accounts.balance + incoming.balance,
    version_no = wallet_accounts.version_no + 1;

DELETE FROM job_queue
WHERE status = 'FAILED';

-- 8. Verify final state and check server lock timeout configuration
SELECT @@innodb_lock_wait_timeout AS lock_wait_timeout_sec,
       @@innodb_deadlock_detect AS deadlock_detector_enabled;

SELECT * FROM wallet_accounts ORDER BY wallet_id;
SELECT * FROM job_queue ORDER BY job_id;

-- 9. Two-Session Deadlock Simulation Reference (reproduces Error 1213 in two mysql terminals)
--
--   T1 | Session A: START TRANSACTION;
--   T1 | Session A: SELECT * FROM wallet_accounts WHERE wallet_id = 1 FOR UPDATE;
--   T2 | Session B: START TRANSACTION;
--   T2 | Session B: SELECT * FROM wallet_accounts WHERE wallet_id = 2 FOR UPDATE;
--   T3 | Session A: UPDATE wallet_accounts SET balance = balance + 100 WHERE wallet_id = 2;  -- Waits on B
--   T4 | Session B: UPDATE wallet_accounts SET balance = balance + 100 WHERE wallet_id = 1;  -- Circular wait!
--   Result: InnoDB detects the cycle and aborts the smaller transaction with:
--           ERROR 1213 (40001): Deadlock found when trying to get lock; try restarting transaction
--   Diagnostics: Run `SHOW ENGINE INNODB STATUS\G` to inspect the LATEST DETECTED DEADLOCK section.
