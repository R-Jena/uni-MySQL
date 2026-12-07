-- Topic: Transaction Isolation Levels and Concurrency Phenomena
-- Concepts: READ UNCOMMITTED, READ COMMITTED, REPEATABLE READ, SERIALIZABLE,
--           Dirty Read, Non-Repeatable Read, Phantom Read, MVCC Snapshot,
--           ALTER, Transactional UPDATE/Upsert/DELETE, Two-Session Walkthrough

CREATE DATABASE IF NOT EXISTS uni_mysql_transactions;
USE uni_mysql_transactions;

DROP TABLE IF EXISTS isolation_test_log;
DROP TABLE IF EXISTS seat_inventory;

-- 1. Create InnoDB tables and seed 6 event tiers
CREATE TABLE seat_inventory (
    event_id INT PRIMARY KEY,
    event_name VARCHAR(60) NOT NULL,
    seats_left INT NOT NULL,
    ticket_price DECIMAL(8, 2) NOT NULL,
    CONSTRAINT chk_seats_non_neg CHECK (seats_left >= 0)
) ENGINE=InnoDB;

CREATE TABLE isolation_test_log (
    test_id INT AUTO_INCREMENT PRIMARY KEY,
    isolation_level VARCHAR(30) NOT NULL,
    observed_total_seats INT NOT NULL,
    recorded_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO seat_inventory (event_id, event_name, seats_left, ticket_price) VALUES
    (1, 'Systems Summit Pune', 40, 1200.00),
    (2, 'MySQL Internals Workshop', 25, 800.00),
    (3, 'Go Concurrency Bootcamp', 30, 1500.00),
    (4, 'Data Science Colloquium', 50, 950.00),
    (5, 'Kernel Debugging Lab', 15, 1800.00),
    (6, 'Security CTF Finals', 20, 500.00);

-- 2. ALTER schema to add an active flag
ALTER TABLE seat_inventory
    ADD COLUMN is_open BOOLEAN NOT NULL DEFAULT TRUE;

-- 3. Inspect current session and global isolation levels (InnoDB default: REPEATABLE-READ)
SELECT @@transaction_isolation AS session_isolation,
       @@global.transaction_isolation AS global_isolation;

-- 4. Isolation Level 1: READ UNCOMMITTED (permits Dirty, Non-Repeatable, and Phantom Reads)
SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;
START TRANSACTION;
INSERT INTO isolation_test_log (isolation_level, observed_total_seats)
SELECT @@transaction_isolation, SUM(seats_left) FROM seat_inventory WHERE is_open = TRUE;
COMMIT;

-- 5. Isolation Level 2: READ COMMITTED (prevents Dirty Reads; fresh MVCC snapshot per SELECT)
SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED;
START TRANSACTION;

UPDATE seat_inventory
SET seats_left = seats_left - 5
WHERE event_id = 1;

INSERT INTO isolation_test_log (isolation_level, observed_total_seats)
SELECT @@transaction_isolation, SUM(seats_left) FROM seat_inventory WHERE is_open = TRUE;

COMMIT;

-- 6. Isolation Level 3: REPEATABLE READ (InnoDB default; consistent MVCC snapshot + gap locks)
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;
START TRANSACTION;

-- Upsert seat adjustments atomically
INSERT INTO seat_inventory (event_id, event_name, seats_left, ticket_price, is_open) VALUES
    (2, 'MySQL Internals Workshop', 35, 850.00, TRUE),
    (7, 'Distributed Systems Talk', 45, 1100.00, TRUE) AS incoming
ON DUPLICATE KEY UPDATE
    seats_left = incoming.seats_left,
    ticket_price = incoming.ticket_price;

INSERT INTO isolation_test_log (isolation_level, observed_total_seats)
SELECT @@transaction_isolation, SUM(seats_left) FROM seat_inventory WHERE is_open = TRUE;

COMMIT;

-- 7. Isolation Level 4: SERIALIZABLE (strictest; converts plain SELECTs into shared-lock reads)
SET SESSION TRANSACTION ISOLATION LEVEL SERIALIZABLE;
START TRANSACTION;

-- Close and remove completed/low-seat event safely under strict isolation
UPDATE seat_inventory SET is_open = FALSE WHERE event_id = 6;
DELETE FROM seat_inventory WHERE is_open = FALSE;

INSERT INTO isolation_test_log (isolation_level, observed_total_seats)
SELECT @@transaction_isolation, SUM(seats_left) FROM seat_inventory WHERE is_open = TRUE;

COMMIT;

-- 8. Reset session isolation level back to InnoDB default
SET SESSION TRANSACTION ISOLATION LEVEL REPEATABLE READ;

SELECT * FROM seat_inventory ORDER BY event_id;
SELECT * FROM isolation_test_log ORDER BY test_id;

-- 9. Two-Session Concurrency Lab Reference (run across two mysql CLI terminals)
--
-- [Scenario A: Dirty Read under READ UNCOMMITTED]
--   Session A: SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED; START TRANSACTION;
--   Session B: START TRANSACTION; UPDATE seat_inventory SET seats_left = 0 WHERE event_id = 1;
--   Session A: SELECT seats_left FROM seat_inventory WHERE event_id = 1;  -- Sees uncommitted 0
--   Session B: ROLLBACK;                                                    -- Session A read phantom garbage
--   Session A: COMMIT;
--
-- [Scenario B: Non-Repeatable Read under READ COMMITTED vs REPEATABLE READ]
--   Session A: SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED; START TRANSACTION;
--   Session A: SELECT seats_left FROM seat_inventory WHERE event_id = 2;  -- Sees 35
--   Session B: START TRANSACTION; UPDATE seat_inventory SET seats_left = 20 WHERE event_id = 2; COMMIT;
--   Session A: SELECT seats_left FROM seat_inventory WHERE event_id = 2;  -- Sees 20 (changed mid-txn)
--   -- Repeat with REPEATABLE READ: Session A still sees 35 from its first-read MVCC snapshot.
