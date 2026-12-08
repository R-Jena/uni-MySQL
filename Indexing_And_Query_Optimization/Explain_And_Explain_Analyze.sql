-- Topic: Execution Plan Diagnostics with EXPLAIN and EXPLAIN ANALYZE
-- Concepts: EXPLAIN Tabular/TREE/JSON Formats, EXPLAIN ANALYZE (MySQL 8.0.18+),
--           Access Types (ALL vs ref vs range), USE INDEX / IGNORE INDEX Hints,
--           ALTER, Join UPDATE, Upsert, DELETE, DROP INDEX

CREATE DATABASE IF NOT EXISTS uni_mysql_optimization;
USE uni_mysql_optimization;

DROP TABLE IF EXISTS invoices;
DROP TABLE IF EXISTS clients;

-- 1. Create parent-child tables without extra secondary indexes initially
CREATE TABLE clients (
    client_id INT PRIMARY KEY,
    client_name VARCHAR(60) NOT NULL,
    tier ENUM('BASIC', 'PRO', 'ENTERPRISE') NOT NULL,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE invoices (
    invoice_id INT PRIMARY KEY,
    client_id INT NOT NULL,
    invoice_date DATE NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    status ENUM('UNPAID', 'PAID', 'VOID') NOT NULL DEFAULT 'UNPAID',
    CONSTRAINT fk_inv_client
        FOREIGN KEY (client_id) REFERENCES clients(client_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO clients (client_id, client_name, tier, city) VALUES
    (1, 'Apex Systems', 'ENTERPRISE', 'Pune'),
    (2, 'Vertex Labs', 'PRO', 'Mumbai'),
    (3, 'Nimbus Cloud', 'ENTERPRISE', 'Bengaluru'),
    (4, 'Orbit Retail', 'BASIC', 'Nagpur'),
    (5, 'Zenith Media', 'PRO', 'Pune');

INSERT INTO invoices (invoice_id, client_id, invoice_date, amount, status) VALUES
    (901, 1, '2026-10-01', 45000.00, 'PAID'),
    (902, 1, '2026-11-01', 52000.00, 'UNPAID'),
    (903, 2, '2026-10-15', 18000.00, 'PAID'),
    (904, 3, '2026-11-05', 64000.00, 'UNPAID'),
    (905, 4, '2026-09-20', 7500.00, 'VOID'),
    (906, 5, '2026-11-12', 24000.00, 'UNPAID');

-- 2. Baseline execution plans BEFORE adding composite filter index
EXPLAIN
SELECT c.client_name, c.tier, i.invoice_id, i.amount
FROM clients c
INNER JOIN invoices i ON c.client_id = i.client_id
WHERE i.status = 'UNPAID' AND i.amount >= 20000.00
ORDER BY i.amount DESC;

-- EXPLAIN FORMAT=TREE shows estimated cost and nested-loop structure
EXPLAIN FORMAT=TREE
SELECT c.client_name, i.invoice_id, i.amount
FROM clients c
INNER JOIN invoices i ON c.client_id = i.client_id
WHERE i.status = 'UNPAID' AND i.amount >= 20000.00;

-- 3. ALTER schema to add due_date and create composite index for status + amount filtering
ALTER TABLE invoices
    ADD COLUMN due_date DATE NULL AFTER invoice_date,
    ADD INDEX idx_inv_status_amount (status, amount DESC);

UPDATE invoices
SET due_date = DATE_ADD(invoice_date, INTERVAL 30 DAY);

ANALYZE TABLE clients, invoices;

-- 4. Compare plans AFTER indexing using EXPLAIN, JSON format, and live EXPLAIN ANALYZE
-- EXPLAIN ANALYZE executes the query and reports actual row counts and wall-clock timings.
EXPLAIN
SELECT c.client_name, i.invoice_id, i.amount, i.due_date
FROM clients c
INNER JOIN invoices i ON c.client_id = i.client_id
WHERE i.status = 'UNPAID' AND i.amount >= 20000.00
ORDER BY i.amount DESC;

EXPLAIN ANALYZE
SELECT c.client_name, i.invoice_id, i.amount, i.due_date
FROM clients c
INNER JOIN invoices i ON c.client_id = i.client_id
WHERE i.status = 'UNPAID' AND i.amount >= 20000.00
ORDER BY i.amount DESC;

EXPLAIN FORMAT=JSON
SELECT invoice_id, amount
FROM invoices
WHERE status = 'UNPAID' AND amount >= 20000.00;

-- 5. Optimizer index hints for benchmarking (IGNORE INDEX vs FORCE INDEX)
EXPLAIN
SELECT invoice_id, amount
FROM invoices IGNORE INDEX (idx_inv_status_amount)
WHERE status = 'UNPAID' AND amount >= 20000.00;

EXPLAIN
SELECT invoice_id, amount
FROM invoices FORCE INDEX (idx_inv_status_amount)
WHERE status = 'UNPAID' AND amount >= 20000.00;

-- 6. Upsert settlement update, join-based status adjustment, and DELETE void invoices
INSERT INTO invoices (invoice_id, client_id, invoice_date, due_date, amount, status) VALUES
    (902, 1, '2026-11-01', '2026-12-01', 52000.00, 'PAID'),
    (907, 3, '2026-11-25', '2026-12-25', 31000.00, 'UNPAID') AS incoming
ON DUPLICATE KEY UPDATE
    status = incoming.status,
    amount = incoming.amount;

DELETE FROM invoices
WHERE status = 'VOID';

-- 7. Clean verification
SELECT c.client_name, i.invoice_id, i.amount, i.status, i.due_date
FROM clients c
INNER JOIN invoices i ON c.client_id = i.client_id
ORDER BY i.invoice_id;
