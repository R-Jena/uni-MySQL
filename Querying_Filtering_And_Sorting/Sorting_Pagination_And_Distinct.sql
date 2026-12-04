-- Topic: Sorting, Deduplication, and Pagination
-- Concepts: DISTINCT, Multi-Column DISTINCT, ORDER BY (ASC and DESC),
--           Custom Sort Order (FIELD), LIMIT, OFFSET Pagination

CREATE DATABASE IF NOT EXISTS uni_mysql_querying;
USE uni_mysql_querying;

DROP TABLE IF EXISTS products;

-- 1. Create table and insert sample records
CREATE TABLE products (
    product_id INT PRIMARY KEY,
    product_name VARCHAR(60) NOT NULL,
    category VARCHAR(30) NOT NULL,
    brand VARCHAR(30) NOT NULL,
    price DECIMAL(10, 2) NOT NULL,
    stock_status ENUM('IN_STOCK', 'LOW_STOCK', 'OUT_OF_STOCK') NOT NULL
) ENGINE=InnoDB;

INSERT INTO products (product_id, product_name, category, brand, price, stock_status) VALUES
    (1, 'Mechanical Keyboard', 'Peripherals', 'Keychron', 6500.00, 'IN_STOCK'),
    (2, 'Wireless Mouse', 'Peripherals', 'Logitech', 2400.00, 'LOW_STOCK'),
    (3, '27-Inch IPS Monitor', 'Displays', 'LG', 19500.00, 'IN_STOCK'),
    (4, 'USB-C Docking Hub', 'Accessories', 'Anker', 3200.00, 'OUT_OF_STOCK'),
    (5, 'Gaming Mousepad', 'Peripherals', 'Logitech', 1200.00, 'IN_STOCK'),
    (6, '24-Inch FHD Monitor', 'Displays', 'Dell', 12500.00, 'LOW_STOCK');

-- 2. Remove duplicates on a single column
SELECT DISTINCT category
FROM products;

-- 3. Remove duplicates across a combination of columns
SELECT DISTINCT category, brand
FROM products
ORDER BY category ASC, brand ASC;

-- 4. Multi-column ORDER BY (category ascending, highest price first within each category)
SELECT product_name, category, price
FROM products
ORDER BY category ASC, price DESC;

-- 5. Custom sort priority using FIELD()
SELECT product_name, stock_status, price
FROM products
ORDER BY FIELD(stock_status, 'OUT_OF_STOCK', 'LOW_STOCK', 'IN_STOCK'), price DESC;

-- 6. Top-N retrieval using ORDER BY with LIMIT
SELECT product_name, price
FROM products
ORDER BY price DESC
LIMIT 3;

-- 7. Offset-based pagination (page size = 2)
-- Page 1
SELECT product_id, product_name, price
FROM products
ORDER BY product_id ASC
LIMIT 2 OFFSET 0;

-- Page 2
SELECT product_id, product_name, price
FROM products
ORDER BY product_id ASC
LIMIT 2 OFFSET 2;

-- Page 3
SELECT product_id, product_name, price
FROM products
ORDER BY product_id ASC
LIMIT 2 OFFSET 4;
