-- Topic: BakeryDB Practical — Joins, Subqueries, Set Operations, and Views
-- Concepts: Multi-Table Joins, Scalar and Correlated Subqueries, UNION,
--           INTERSECT, EXCEPT, Updatable Views with CHECK OPTION,
--           ALTER, Join UPDATE, Upsert Menu Pricing, DELETE, DROP VIEW

CREATE DATABASE IF NOT EXISTS uni_mysql_bakery;
USE uni_mysql_bakery;

DROP VIEW IF EXISTS vw_temp_low_stock;
DROP VIEW IF EXISTS vw_bakery_sales_summary;
DROP VIEW IF EXISTS vw_premium_items;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS bakery_orders;
DROP TABLE IF EXISTS bakery_items;
DROP TABLE IF EXISTS online_subscribers;
DROP TABLE IF EXISTS walkin_customers;

-- 1. Create normalized BakeryDB schema
CREATE TABLE walkin_customers (
    cust_id INT PRIMARY KEY,
    cust_name VARCHAR(60) NOT NULL,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE online_subscribers (
    cust_id INT PRIMARY KEY,
    cust_name VARCHAR(60) NOT NULL,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE bakery_items (
    item_id INT PRIMARY KEY,
    item_name VARCHAR(60) NOT NULL,
    category ENUM('CAKE', 'PASTRY', 'BREAD', 'COOKIE') NOT NULL,
    unit_price DECIMAL(8, 2) NOT NULL,
    stock_qty INT NOT NULL,
    CONSTRAINT chk_bakery_price CHECK (unit_price > 0)
) ENGINE=InnoDB;

CREATE TABLE bakery_orders (
    order_id INT PRIMARY KEY,
    cust_id INT NOT NULL,
    order_date DATE NOT NULL,
    status ENUM('COMPLETED', 'PENDING', 'CANCELLED') NOT NULL DEFAULT 'COMPLETED',
    CONSTRAINT fk_bo_cust
        FOREIGN KEY (cust_id) REFERENCES walkin_customers(cust_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE order_items (
    order_id INT NOT NULL,
    item_id INT NOT NULL,
    quantity INT NOT NULL,
    PRIMARY KEY (order_id, item_id),
    CONSTRAINT fk_boi_order
        FOREIGN KEY (order_id) REFERENCES bakery_orders(order_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_boi_item
        FOREIGN KEY (item_id) REFERENCES bakery_items(item_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- 2. Seed 5-6 sample records per table
INSERT INTO walkin_customers VALUES
    (1, 'Aarav Kulkarni', 'Pune'),
    (2, 'Sneha Patil', 'Pune'),
    (3, 'Rohan Deshmukh', 'Mumbai'),
    (4, 'Kavya Nair', 'Pune'),
    (5, 'Siddharth Verma', 'Nashik');

INSERT INTO online_subscribers VALUES
    (2, 'Sneha Patil', 'Pune'),
    (4, 'Kavya Nair', 'Pune'),
    (6, 'Meera Iyer', 'Pune'),
    (7, 'Omkar Joshi', 'Mumbai'),
    (8, 'Diya Shah', 'Nagpur');

INSERT INTO bakery_items VALUES
    (101, 'Belgian Chocolate Cake', 'CAKE', 650.00, 12),
    (102, 'Butter Croissant', 'PASTRY', 140.00, 25),
    (103, 'Sourdough Loaf', 'BREAD', 220.00, 15),
    (104, 'Red Velvet Pastry', 'PASTRY', 180.00, 20),
    (105, 'Oatmeal Raisin Cookie Pack', 'COOKIE', 120.00, 30),
    (106, 'Blueberry Cheesecake', 'CAKE', 780.00, 8);

INSERT INTO bakery_orders VALUES
    (501, 1, '2026-11-10', 'COMPLETED'),
    (502, 2, '2026-11-11', 'COMPLETED'),
    (503, 3, '2026-11-12', 'COMPLETED'),
    (504, 4, '2026-11-13', 'CANCELLED'),
    (505, 1, '2026-11-15', 'COMPLETED');

INSERT INTO order_items VALUES
    (501, 101, 1),
    (501, 102, 3),
    (502, 106, 1),
    (503, 103, 2),
    (504, 105, 4),
    (505, 104, 2);

-- 3. ALTER bakery_items to track freshness flag
ALTER TABLE bakery_items
    ADD COLUMN is_available BOOLEAN NOT NULL DEFAULT TRUE;

-- 4. Multi-table Join: order invoice breakdown
SELECT
    o.order_id,
    c.cust_name,
    bi.item_name,
    oi.quantity,
    bi.unit_price,
    (oi.quantity * bi.unit_price) AS line_total
FROM bakery_orders o
INNER JOIN walkin_customers c ON o.cust_id = c.cust_id
INNER JOIN order_items oi ON o.order_id = oi.order_id
INNER JOIN bakery_items bi ON oi.item_id = bi.item_id
WHERE o.status = 'COMPLETED'
ORDER BY o.order_id, line_total DESC;

-- 5. Subqueries: items priced above average and items never ordered
SELECT item_id, item_name, category, unit_price
FROM bakery_items
WHERE unit_price > (SELECT AVG(unit_price) FROM bakery_items)
ORDER BY unit_price DESC;

SELECT bi.item_id, bi.item_name, bi.category
FROM bakery_items bi
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items oi
    INNER JOIN bakery_orders o ON oi.order_id = o.order_id
    WHERE oi.item_id = bi.item_id AND o.status = 'COMPLETED'
);

-- 6. Set Operations across walk-in and online customer channels (MySQL 8.0.31+)
-- All distinct customers across both channels
SELECT cust_id, cust_name, city FROM walkin_customers
UNION
SELECT cust_id, cust_name, city FROM online_subscribers
ORDER BY cust_id;

-- Customers active in BOTH walk-in and online channels
SELECT cust_id, cust_name, city FROM walkin_customers
INTERSECT
SELECT cust_id, cust_name, city FROM online_subscribers;

-- Walk-in customers who are NOT subscribed online
SELECT cust_id, cust_name, city FROM walkin_customers
EXCEPT
SELECT cust_id, cust_name, city FROM online_subscribers;

-- 7. Views: updatable view with CHECK OPTION + read-only sales summary view
CREATE OR REPLACE VIEW vw_premium_items AS
SELECT item_id, item_name, category, unit_price, stock_qty
FROM bakery_items
WHERE unit_price >= 200.00
WITH CHECK OPTION;

CREATE OR REPLACE VIEW vw_bakery_sales_summary AS
SELECT
    bi.category,
    SUM(oi.quantity) AS total_units_sold,
    SUM(oi.quantity * bi.unit_price) AS total_revenue
FROM bakery_items bi
INNER JOIN order_items oi ON bi.item_id = oi.item_id
INNER JOIN bakery_orders o ON oi.order_id = o.order_id
WHERE o.status = 'COMPLETED'
GROUP BY bi.category;

-- Mutate base data through the updatable view
UPDATE vw_premium_items
SET unit_price = 680.00
WHERE item_id = 101;

-- 8. Upsert menu price refresh, deduct sold stock via Join UPDATE, and DELETE cancelled orders
INSERT INTO bakery_items (item_id, item_name, category, unit_price, stock_qty, is_available) VALUES
    (102, 'Butter Croissant', 'PASTRY', 150.00, 10, TRUE),
    (107, 'Almond Biscotti Pack', 'COOKIE', 240.00, 18, TRUE) AS incoming
ON DUPLICATE KEY UPDATE
    unit_price = incoming.unit_price,
    stock_qty = bakery_items.stock_qty + incoming.stock_qty;

UPDATE bakery_items bi
INNER JOIN (
    SELECT oi.item_id, SUM(oi.quantity) AS sold_units
    FROM order_items oi
    INNER JOIN bakery_orders o ON oi.order_id = o.order_id
    WHERE o.status = 'COMPLETED'
    GROUP BY oi.item_id
) AS sold ON bi.item_id = sold.item_id
SET bi.stock_qty = bi.stock_qty - sold.sold_units;

DELETE FROM bakery_orders WHERE status = 'CANCELLED';

-- 9. Create and drop a temporary stock alert view, then verify reports
CREATE VIEW vw_temp_low_stock AS
SELECT item_id, item_name, stock_qty FROM bakery_items WHERE stock_qty <= 12;

SELECT * FROM vw_temp_low_stock;
DROP VIEW IF EXISTS vw_temp_low_stock;

SELECT * FROM vw_premium_items ORDER BY unit_price DESC;
SELECT * FROM vw_bakery_sales_summary ORDER BY total_revenue DESC;
