-- Topic: Outer Joins, Anti-Joins, and Orphan Record Cleanup
-- Concepts: LEFT JOIN, RIGHT JOIN, Left Anti-Join (IS NULL), Emulated FULL OUTER JOIN,
--           ALTER, Outer-Join UPDATE, Anti-Join DELETE, Audit Table Persistence

CREATE DATABASE IF NOT EXISTS uni_mysql_joins;
USE uni_mysql_joins;

DROP TABLE IF EXISTS orphan_audit_log;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS customers;

-- 1. Create tables (nullable cust_id allows demonstrating unmatched guest orders)
CREATE TABLE customers (
    cust_id INT PRIMARY KEY,
    cust_name VARCHAR(60) NOT NULL,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE orders (
    order_id INT PRIMARY KEY,
    cust_id INT NULL,
    order_date DATE NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_order_customer
        FOREIGN KEY (cust_id) REFERENCES customers(cust_id)
        ON DELETE SET NULL
) ENGINE=InnoDB;

INSERT INTO customers (cust_id, cust_name, city) VALUES
    (1, 'Aditi Sharma', 'Pune'),
    (2, 'Ankit Rao', 'Mumbai'),
    (3, 'Omkar Patil', 'Pune'),
    (4, 'Priya Joshi', 'Nashik'),
    (5, 'Ishan Mehta', 'Nagpur'),
    (6, 'Kunal Shah', 'Satara');

INSERT INTO orders (order_id, cust_id, order_date, amount) VALUES
    (501, 1, '2026-10-01', 3200.00),
    (502, 1, '2026-10-08', 1800.00),
    (503, 2, '2026-10-10', 5400.00),
    (504, 4, '2026-10-14', 2100.00),
    (505, NULL, '2026-10-16', 950.00),
    (506, NULL, '2026-10-19', 1250.00);

-- 2. ALTER customers to add an activity status flag
ALTER TABLE customers
    ADD COLUMN status ENUM('ACTIVE', 'DORMANT') NOT NULL DEFAULT 'ACTIVE';

-- 3. LEFT JOIN: list all customers along with their orders (NULL when no orders exist)
SELECT c.cust_id, c.cust_name, o.order_id, COALESCE(o.amount, 0.00) AS order_amount
FROM customers c
LEFT JOIN orders o ON c.cust_id = o.cust_id
ORDER BY c.cust_id, o.order_id;

-- 4. Left Anti-Join: identify customers who have never placed an order
SELECT c.cust_id, c.cust_name, c.city
FROM customers c
LEFT JOIN orders o ON c.cust_id = o.cust_id
WHERE o.order_id IS NULL;

-- 5. RIGHT JOIN: list all orders including guest orders with no customer profile
SELECT o.order_id, o.order_date, o.amount, COALESCE(c.cust_name, 'Guest Checkout') AS buyer
FROM customers c
RIGHT JOIN orders o ON c.cust_id = o.cust_id
ORDER BY o.order_id;

-- 6. Emulated FULL OUTER JOIN (MySQL has no native FULL OUTER JOIN keyword)
-- Combines LEFT JOIN with unmatched rows from RIGHT JOIN via UNION ALL
SELECT c.cust_id, c.cust_name, o.order_id, o.amount
FROM customers c
LEFT JOIN orders o ON c.cust_id = o.cust_id
UNION ALL
SELECT c.cust_id, c.cust_name, o.order_id, o.amount
FROM customers c
RIGHT JOIN orders o ON c.cust_id = o.cust_id
WHERE c.cust_id IS NULL;

-- 7. Outer-Join UPDATE: mark customers with zero orders as DORMANT
UPDATE customers c
LEFT JOIN orders o ON c.cust_id = o.cust_id
SET c.status = 'DORMANT'
WHERE o.order_id IS NULL;

SELECT * FROM customers;

-- 8. Archive unmatched guest orders into an audit table before cleanup
CREATE TABLE orphan_audit_log (
    order_id INT PRIMARY KEY,
    order_date DATE NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    logged_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO orphan_audit_log (order_id, order_date, amount)
SELECT o.order_id, o.order_date, o.amount
FROM orders o
LEFT JOIN customers c ON o.cust_id = c.cust_id
WHERE c.cust_id IS NULL;

-- 9. Anti-Join DELETE: remove dormant customers and archived orphan guest orders
DELETE c
FROM customers c
LEFT JOIN orders o ON c.cust_id = o.cust_id
WHERE o.order_id IS NULL;

DELETE o
FROM orders o
LEFT JOIN customers c ON o.cust_id = c.cust_id
WHERE c.cust_id IS NULL;

-- 10. Verify cleaned tables and audit trail
SELECT * FROM customers;
SELECT * FROM orders;
SELECT * FROM orphan_audit_log;
