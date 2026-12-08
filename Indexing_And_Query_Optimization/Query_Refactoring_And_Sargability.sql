-- Topic: Query Refactoring and SARGable Predicates
-- Concepts: SARGability (Search ARGument-able), Avoiding Functions on Indexed Columns,
--           Algebraic Isolation, Leading-Wildcard Avoidance, OR-to-UNION ALL Refactor,
--           ALTER, SARGable UPDATE, Upsert, DELETE, DROP INDEX

CREATE DATABASE IF NOT EXISTS uni_mysql_optimization;
USE uni_mysql_optimization;

DROP TABLE IF EXISTS ledger_transactions;

-- 1. Create indexed ledger table and seed 6 records
CREATE TABLE ledger_transactions (
    txn_id INT PRIMARY KEY,
    account_code VARCHAR(15) NOT NULL,
    txn_date DATETIME NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    category VARCHAR(25) NOT NULL,
    status ENUM('SETTLED', 'PENDING', 'FAILED') NOT NULL DEFAULT 'SETTLED',
    INDEX idx_txn_date (txn_date),
    INDEX idx_txn_account (account_code),
    INDEX idx_txn_amount (amount),
    INDEX idx_txn_cat_status (category, status)
) ENGINE=InnoDB;

INSERT INTO ledger_transactions (txn_id, account_code, txn_date, amount, category, status) VALUES
    (1, 'ACC-101', '2025-12-28 14:20:00', 4200.00, 'CLOUD', 'SETTLED'),
    (2, 'ACC-102', '2026-03-14 09:10:00', 6800.00, 'HARDWARE', 'SETTLED'),
    (3, 'ACC-101', '2026-07-19 16:45:00', 12500.00, 'CLOUD', 'SETTLED'),
    (4, 'ACC-205', '2026-10-05 11:30:00', 3100.00, 'LICENSE', 'PENDING'),
    (5, 'ACC-102', '2026-11-22 18:05:00', 9500.00, 'CLOUD', 'SETTLED'),
    (6, 'ACC-309', '2026-12-01 08:50:00', 1400.00, 'SUPPORT', 'FAILED');

ALTER TABLE ledger_transactions
    ADD COLUMN review_tag VARCHAR(20) NOT NULL DEFAULT 'OK';

ANALYZE TABLE ledger_transactions;

-- 2. Pattern 1: Date function on indexed column
-- Non-SARGable: wrapping txn_date in YEAR() prevents B-Tree range lookup (forces scan)
EXPLAIN
SELECT txn_id, account_code, txn_date, amount
FROM ledger_transactions
WHERE YEAR(txn_date) = 2026;

-- SARGable Refactor: half-open range scan preserves idx_txn_date usage
EXPLAIN
SELECT txn_id, account_code, txn_date, amount
FROM ledger_transactions
WHERE txn_date >= '2026-01-01 00:00:00'
  AND txn_date <  '2027-01-01 00:00:00';

-- 3. Pattern 2: Arithmetic expression on indexed column
-- Non-SARGable: multiplying indexed column disables idx_txn_amount
EXPLAIN
SELECT txn_id, amount
FROM ledger_transactions
WHERE amount * 1.18 > 7000.00;

-- SARGable Refactor: isolate the indexed column on one side of the operator
EXPLAIN
SELECT txn_id, amount
FROM ledger_transactions
WHERE amount > ROUND(7000.00 / 1.18, 2);

-- 4. Pattern 3: Leading wildcard vs Prefix match
-- Non-SARGable: leading '%' forces full scan
EXPLAIN
SELECT txn_id, account_code
FROM ledger_transactions
WHERE account_code LIKE '%102';

-- SARGable Refactor: prefix match allows B-Tree range scan on idx_txn_account
EXPLAIN
SELECT txn_id, account_code
FROM ledger_transactions
WHERE account_code LIKE 'ACC-10%';

-- 5. Pattern 4: Cross-column OR vs UNION ALL
-- Non-SARGable / index-merge fallback
EXPLAIN
SELECT txn_id, account_code, amount
FROM ledger_transactions
WHERE account_code = 'ACC-101' OR amount >= 9000.00;

-- Refactored with UNION (each branch uses its own B-Tree index cleanly)
EXPLAIN
SELECT txn_id, account_code, amount FROM ledger_transactions WHERE account_code = 'ACC-101'
UNION
SELECT txn_id, account_code, amount FROM ledger_transactions WHERE amount >= 9000.00;

-- 6. SARGable UPDATE, Upsert, and DELETE operations
UPDATE ledger_transactions
SET review_tag = 'HIGH_VALUE_2026'
WHERE txn_date >= '2026-01-01 00:00:00'
  AND txn_date <  '2027-01-01 00:00:00'
  AND amount >= 8000.00;

INSERT INTO ledger_transactions (txn_id, account_code, txn_date, amount, category, status, review_tag) VALUES
    (4, 'ACC-205', '2026-10-05 11:30:00', 3100.00, 'LICENSE', 'SETTLED', 'OK'),
    (7, 'ACC-101', '2026-12-04 12:15:00', 11000.00, 'CLOUD', 'SETTLED', 'HIGH_VALUE_2026') AS incoming
ON DUPLICATE KEY UPDATE
    status = incoming.status,
    review_tag = incoming.review_tag;

DELETE FROM ledger_transactions
WHERE category = 'SUPPORT' AND status = 'FAILED';

-- 7. Drop unused secondary index and inspect final rows
DROP INDEX idx_txn_cat_status ON ledger_transactions;
SELECT * FROM ledger_transactions ORDER BY txn_date;
