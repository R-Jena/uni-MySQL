-- Topic: Covering Indexes (Index-Only Scans) and Cardinality Selectivity
-- Concepts: Column Selectivity Ratio, Composite Column Ordering, Covering Index,
--           Extra: Using index, Redundant Index Removal, INFORMATION_SCHEMA.STATISTICS,
--           ALTER, UPDATE, Upsert, DELETE, DROP INDEX

CREATE DATABASE IF NOT EXISTS uni_mysql_optimization;
USE uni_mysql_optimization;

DROP TABLE IF EXISTS orders;

-- 1. Create orders table and seed 6 sample transactions
CREATE TABLE orders (
    order_id INT PRIMARY KEY,
    customer_id INT NOT NULL,
    region VARCHAR(20) NOT NULL,
    status ENUM('PLACED', 'SHIPPED', 'DELIVERED', 'CANCELLED') NOT NULL,
    total_amount DECIMAL(10, 2) NOT NULL,
    order_date DATE NOT NULL
) ENGINE=InnoDB;

INSERT INTO orders (order_id, customer_id, region, status, total_amount, order_date) VALUES
    (1001, 501, 'West', 'DELIVERED', 4800.00, '2026-10-01'),
    (1002, 501, 'West', 'SHIPPED', 2200.00, '2026-10-05'),
    (1003, 502, 'North', 'DELIVERED', 9500.00, '2026-10-08'),
    (1004, 503, 'South', 'PLACED', 3100.00, '2026-10-12'),
    (1005, 504, 'West', 'CANCELLED', 1500.00, '2026-10-14'),
    (1006, 505, 'East', 'DELIVERED', 6400.00, '2026-10-18');

-- 2. ALTER schema to add payment method and backfill via UPDATE
ALTER TABLE orders
    ADD COLUMN payment_mode ENUM('UPI', 'CARD', 'NETBANKING') NOT NULL DEFAULT 'UPI';

UPDATE orders
SET payment_mode = 'CARD'
WHERE total_amount >= 5000.00;

-- 3. Measure column selectivity (closer to 1.0 = higher uniqueness = better leading index key)
SELECT
    COUNT(*) AS total_rows,
    ROUND(COUNT(DISTINCT customer_id) / COUNT(*), 3) AS selectivity_customer_id,
    ROUND(COUNT(DISTINCT order_date)  / COUNT(*), 3) AS selectivity_order_date,
    ROUND(COUNT(DISTINCT region)      / COUNT(*), 3) AS selectivity_region,
    ROUND(COUNT(DISTINCT status)      / COUNT(*), 3) AS selectivity_status
FROM orders;

-- 4. Non-covering single-column index: requires clustered PK lookup to fetch status & total_amount
CREATE INDEX idx_orders_customer ON orders (customer_id);
ANALYZE TABLE orders;

EXPLAIN
SELECT customer_id, status, total_amount
FROM orders
WHERE customer_id = 501 AND status = 'DELIVERED';

-- 5. Covering composite index: contains all filtered and projected columns
-- InnoDB satisfies the query directly from the index leaf nodes (Extra: Using index)
CREATE INDEX idx_orders_cust_status_amt
    ON orders (customer_id, status, total_amount);

ANALYZE TABLE orders;

EXPLAIN
SELECT customer_id, status, total_amount
FROM orders
WHERE customer_id = 501 AND status = 'DELIVERED';

-- 6. Drop redundant leftmost-prefix index (idx_orders_customer is already covered by idx_orders_cust_status_amt)
DROP INDEX idx_orders_customer ON orders;

-- 7. Upsert order revision and prune cancelled rows
INSERT INTO orders (order_id, customer_id, region, status, total_amount, order_date, payment_mode) VALUES
    (1004, 503, 'South', 'DELIVERED', 3100.00, '2026-10-12', 'UPI'),
    (1007, 501, 'West', 'DELIVERED', 7300.00, '2026-10-22', 'CARD') AS incoming
ON DUPLICATE KEY UPDATE
    status = incoming.status,
    total_amount = incoming.total_amount,
    payment_mode = incoming.payment_mode;

DELETE FROM orders
WHERE status = 'CANCELLED';

-- 8. Inspect index cardinality metadata via INFORMATION_SCHEMA.STATISTICS
ANALYZE TABLE orders;

SELECT INDEX_NAME, SEQ_IN_INDEX, COLUMN_NAME, CARDINALITY, NON_UNIQUE
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = 'uni_mysql_optimization'
  AND TABLE_NAME = 'orders'
ORDER BY INDEX_NAME, SEQ_IN_INDEX;

SELECT customer_id, COUNT(*) AS delivered_orders, SUM(total_amount) AS delivered_revenue
FROM orders
WHERE status = 'DELIVERED'
GROUP BY customer_id
ORDER BY delivered_revenue DESC;
