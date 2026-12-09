-- Topic: End-to-End E-Commerce Order Fulfillment Case Study
-- Concepts: Normalized 5-Table Schema, CTE + Window Customer Spend Ranking,
--           ALTER, Join Stock Deduction UPDATE, Loyalty Tier Upgrade,
--           Inventory Upsert Restock, Cascade DELETE, Fulfillment View

CREATE DATABASE IF NOT EXISTS uni_mysql_case_online_orders;
USE uni_mysql_case_online_orders;

DROP VIEW IF EXISTS vw_order_fulfillment_board;
DROP TABLE IF EXISTS shipments;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS orders;
DROP TABLE IF EXISTS products;
DROP TABLE IF EXISTS customers;

-- 1. Create normalized 5-table e-commerce schema
CREATE TABLE customers (
    cust_id INT PRIMARY KEY,
    cust_name VARCHAR(60) NOT NULL,
    email VARCHAR(80) NOT NULL UNIQUE,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE products (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(60) NOT NULL,
    category VARCHAR(30) NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    stock_qty INT NOT NULL,
    CONSTRAINT chk_ord_stock CHECK (stock_qty >= 0)
) ENGINE=InnoDB;

CREATE TABLE orders (
    order_id INT PRIMARY KEY,
    cust_id INT NOT NULL,
    order_date DATE NOT NULL,
    order_status ENUM('PLACED', 'PACKED', 'DELIVERED', 'CANCELLED') NOT NULL DEFAULT 'PLACED',
    CONSTRAINT fk_oo_cust
        FOREIGN KEY (cust_id) REFERENCES customers(cust_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE order_items (
    order_id INT NOT NULL,
    product_id INT NOT NULL,
    quantity INT NOT NULL,
    sale_price DECIMAL(10, 2) NOT NULL,
    PRIMARY KEY (order_id, product_id),
    CONSTRAINT chk_oo_qty CHECK (quantity > 0),
    CONSTRAINT fk_ooi_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_ooi_prod
        FOREIGN KEY (product_id) REFERENCES products(product_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE shipments (
    shipment_id INT PRIMARY KEY,
    order_id INT NOT NULL UNIQUE,
    carrier VARCHAR(30) NOT NULL,
    shipped_on DATE NOT NULL,
    delivered_on DATE NULL,
    CONSTRAINT fk_ship_order
        FOREIGN KEY (order_id) REFERENCES orders(order_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 2. Seed 5-6 sample records per table
INSERT INTO customers VALUES
    (1, 'Aarav Kulkarni', 'aarav@orders.in', 'Pune'),
    (2, 'Sneha Patil', 'sneha@orders.in', 'Mumbai'),
    (3, 'Rohan Deshmukh', 'rohan@orders.in', 'Pune'),
    (4, 'Kavya Nair', 'kavya@orders.in', 'Bengaluru'),
    (5, 'Siddharth Verma', 'siddharth@orders.in', 'Nagpur');

INSERT INTO products VALUES
    (101, 'Mechanical Keyboard', 'Peripherals', 6200.00, 25),
    (102, 'Wireless Mouse', 'Peripherals', 2200.00, 40),
    (103, '27-Inch IPS Monitor', 'Displays', 18500.00, 14),
    (104, '1TB NVMe SSD', 'Storage', 7400.00, 20),
    (105, 'USB-C Docking Hub', 'Accessories', 3100.00, 30),
    (106, 'Wi-Fi 6 Router', 'Networking', 4800.00, 16);

INSERT INTO orders VALUES
    (9001, 1, '2026-11-02', 'DELIVERED'),
    (9002, 2, '2026-11-05', 'DELIVERED'),
    (9003, 1, '2026-11-10', 'DELIVERED'),
    (9004, 3, '2026-11-12', 'PACKED'),
    (9005, 4, '2026-11-14', 'CANCELLED'),
    (9006, 5, '2026-11-18', 'PLACED');

INSERT INTO order_items VALUES
    (9001, 101, 1, 6200.00),
    (9001, 102, 2, 2200.00),
    (9002, 103, 1, 18500.00),
    (9003, 104, 2, 7400.00),
    (9004, 105, 2, 3100.00),
    (9005, 106, 1, 4800.00);

INSERT INTO shipments VALUES
    (301, 9001, 'BlueDart', '2026-11-03', '2026-11-05'),
    (302, 9002, 'Delhivery', '2026-11-06', '2026-11-09'),
    (303, 9003, 'BlueDart', '2026-11-11', '2026-11-13'),
    (304, 9004, 'DTDC', '2026-11-13', NULL),
    (305, 9006, 'Delhivery', '2026-11-19', NULL);

-- 3. ALTER customers to add loyalty tier column
ALTER TABLE customers
    ADD COLUMN loyalty_tier ENUM('BRONZE', 'SILVER', 'GOLD') NOT NULL DEFAULT 'BRONZE';

-- 4. Join UPDATE: deduct stock for non-cancelled orders and upgrade customer loyalty tiers
UPDATE products p
INNER JOIN (
    SELECT oi.product_id, SUM(oi.quantity) AS ordered_qty
    FROM order_items oi
    INNER JOIN orders o ON oi.order_id = o.order_id
    WHERE o.order_status <> 'CANCELLED'
    GROUP BY oi.product_id
) AS demand ON p.product_id = demand.product_id
SET p.stock_qty = p.stock_qty - demand.ordered_qty;

WITH customer_spend AS (
    SELECT
        o.cust_id,
        SUM(oi.quantity * oi.sale_price) AS total_spent
    FROM orders o
    INNER JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'DELIVERED'
    GROUP BY o.cust_id
)
UPDATE customers c
INNER JOIN customer_spend cs ON c.cust_id = cs.cust_id
SET c.loyalty_tier = CASE
    WHEN cs.total_spent >= 20000.00 THEN 'GOLD'
    WHEN cs.total_spent >= 10000.00 THEN 'SILVER'
    ELSE 'BRONZE'
END;

-- 5. Upsert: restock popular peripherals and introduce a new accessory SKU
INSERT INTO products (product_id, product_name, category, unit_price, stock_qty) VALUES
    (103, '27-Inch IPS Monitor', 'Displays', 18900.00, 8),
    (107, 'Ergonomic Laptop Stand', 'Accessories', 1750.00, 35) AS incoming
ON DUPLICATE KEY UPDATE
    unit_price = incoming.unit_price,
    stock_qty = products.stock_qty + incoming.stock_qty;

-- 6. Cascade DELETE cancelled order #9005 (automatically clears order_items)
DELETE FROM orders
WHERE order_status = 'CANCELLED';

-- 7. Operational fulfillment view
CREATE OR REPLACE VIEW vw_order_fulfillment_board AS
SELECT
    o.order_id,
    c.cust_name,
    c.loyalty_tier,
    o.order_date,
    o.order_status,
    COALESCE(s.carrier, 'Unassigned') AS carrier,
    DATEDIFF(s.delivered_on, s.shipped_on) AS transit_days,
    COALESCE(SUM(oi.quantity * oi.sale_price), 0.00) AS order_total
FROM orders o
INNER JOIN customers c ON o.cust_id = c.cust_id
LEFT JOIN order_items oi ON o.order_id = oi.order_id
LEFT JOIN shipments s ON o.order_id = s.order_id
GROUP BY o.order_id, c.cust_name, c.loyalty_tier, o.order_date, o.order_status, s.carrier, transit_days;

SELECT * FROM vw_order_fulfillment_board ORDER BY order_total DESC;

-- 8. CTE + Window Function: rank customers by delivered spend with cumulative share
WITH delivered_totals AS (
    SELECT
        c.cust_id,
        c.cust_name,
        c.loyalty_tier,
        SUM(oi.quantity * oi.sale_price) AS lifetime_spend
    FROM customers c
    INNER JOIN orders o ON c.cust_id = o.cust_id
    INNER JOIN order_items oi ON o.order_id = oi.order_id
    WHERE o.order_status = 'DELIVERED'
    GROUP BY c.cust_id, c.cust_name, c.loyalty_tier
)
SELECT
    cust_name,
    loyalty_tier,
    lifetime_spend,
    DENSE_RANK() OVER (ORDER BY lifetime_spend DESC) AS spend_rank,
    SUM(lifetime_spend) OVER (
        ORDER BY lifetime_spend DESC
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_revenue
FROM delivered_totals
ORDER BY spend_rank;
