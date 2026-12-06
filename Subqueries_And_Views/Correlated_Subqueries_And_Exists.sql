-- Topic: Correlated Subqueries and EXISTS / NOT EXISTS
-- Concepts: Correlated Subquery in WHERE and SELECT, EXISTS, NOT EXISTS,
--           ALTER, Correlated UPDATE, Anti-Match DELETE, Archive Upsert

CREATE DATABASE IF NOT EXISTS uni_mysql_subqueries_views;
USE uni_mysql_subqueries_views;

DROP TABLE IF EXISTS unsold_products_archive;
DROP TABLE IF EXISTS order_items;
DROP TABLE IF EXISTS products;

-- 1. Create tables and seed 6 products and 6 order line items
CREATE TABLE products (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(60) NOT NULL,
    category VARCHAR(30) NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE order_items (
    line_id INT PRIMARY KEY,
    product_id INT NOT NULL,
    quantity INT NOT NULL,
    order_date DATE NOT NULL,
    CONSTRAINT fk_oi_product
        FOREIGN KEY (product_id) REFERENCES products(product_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO products (product_id, product_name, category, unit_price) VALUES
    (1, 'Mechanical Keyboard', 'Peripherals', 6200.00),
    (2, 'Wireless Mouse', 'Peripherals', 2100.00),
    (3, 'USB-C Hub', 'Peripherals', 1800.00),
    (4, '27-Inch IPS Monitor', 'Displays', 19500.00),
    (5, '24-Inch Office Monitor', 'Displays', 11500.00),
    (6, 'Webcam Tripod', 'Accessories', 950.00);

INSERT INTO order_items (line_id, product_id, quantity, order_date) VALUES
    (1, 1, 4, '2026-10-02'),
    (2, 1, 2, '2026-10-10'),
    (3, 2, 5, '2026-10-11'),
    (4, 4, 1, '2026-10-14'),
    (5, 5, 3, '2026-10-18'),
    (6, 2, 2, '2026-10-21');

-- 2. ALTER products to track demand classification
ALTER TABLE products
    ADD COLUMN demand_tier ENUM('NORMAL', 'HIGH_DEMAND', 'UNSOLD') NOT NULL DEFAULT 'NORMAL';

-- 3. Correlated subquery in WHERE: products priced above their own category average
SELECT p1.product_id, p1.product_name, p1.category, p1.unit_price
FROM products p1
WHERE p1.unit_price > (
    SELECT AVG(p2.unit_price)
    FROM products p2
    WHERE p2.category = p1.category
);

-- 4. Correlated subquery in SELECT: inline total units sold per product
SELECT
    p.product_id,
    p.product_name,
    p.category,
    COALESCE((
        SELECT SUM(oi.quantity)
        FROM order_items oi
        WHERE oi.product_id = p.product_id
    ), 0) AS total_units_sold
FROM products p
ORDER BY total_units_sold DESC;

-- 5. EXISTS: find products that have been ordered at least once
SELECT p.product_id, p.product_name, p.unit_price
FROM products p
WHERE EXISTS (
    SELECT 1
    FROM order_items oi
    WHERE oi.product_id = p.product_id
);

-- 6. NOT EXISTS: find products with zero sales (immune to NULL pitfalls unlike NOT IN)
SELECT p.product_id, p.product_name, p.category, p.unit_price
FROM products p
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items oi
    WHERE oi.product_id = p.product_id
);

-- 7. Correlated UPDATE using EXISTS and NOT EXISTS
UPDATE products p
SET p.demand_tier = 'HIGH_DEMAND'
WHERE EXISTS (
    SELECT 1
    FROM order_items oi
    WHERE oi.product_id = p.product_id
    GROUP BY oi.product_id
    HAVING SUM(oi.quantity) >= 5
);

UPDATE products p
SET p.demand_tier = 'UNSOLD'
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items oi
    WHERE oi.product_id = p.product_id
);

SELECT * FROM products;

-- 8. Archive unsold products into an archive table via Upsert before deleting from catalog
CREATE TABLE unsold_products_archive (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(60) NOT NULL,
    category VARCHAR(30) NOT NULL,
    last_price DECIMAL(10, 2) NOT NULL,
    archived_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO unsold_products_archive (product_id, product_name, category, last_price)
SELECT product_id, product_name, category, unit_price
FROM products p
WHERE NOT EXISTS (
    SELECT 1 FROM order_items oi WHERE oi.product_id = p.product_id
)
ON DUPLICATE KEY UPDATE
    last_price = VALUES(last_price);

-- 9. DELETE unsold products cleanly using NOT EXISTS
DELETE FROM products
WHERE NOT EXISTS (
    SELECT 1
    FROM order_items oi
    WHERE oi.product_id = products.product_id
);

SELECT * FROM products ORDER BY product_id;
SELECT * FROM unsold_products_archive ORDER BY product_id;
