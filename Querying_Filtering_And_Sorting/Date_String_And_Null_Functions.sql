-- Topic: Built-in Date, String, and NULL Handling Functions
-- Concepts: IS NULL, COALESCE, IFNULL, NULLIF, TRIM, CONCAT, SUBSTRING,
--           UPPER, LOWER, DATEDIFF, DATE_ADD, DATE_FORMAT, STR_TO_DATE

CREATE DATABASE IF NOT EXISTS uni_mysql_querying;
USE uni_mysql_querying;

DROP TABLE IF EXISTS orders;

-- 1. Create table and insert sample records (includes intentional NULLs and whitespace)
CREATE TABLE orders (
    order_id INT PRIMARY KEY,
    customer_name VARCHAR(60) NOT NULL,
    primary_phone VARCHAR(15) NULL,
    backup_phone VARCHAR(15) NULL,
    order_date DATE NOT NULL,
    delivery_date DATE NULL,
    items_count INT NOT NULL,
    total_amount DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO orders (order_id, customer_name, primary_phone, backup_phone, order_date, delivery_date, items_count, total_amount) VALUES
    (501, '  aarav kulkarni  ', '9876543210', '9111222333', '2026-10-01', '2026-10-04', 3, 4500.00),
    (502, 'Sneha Patil', NULL, '9222333444', '2026-10-05', '2026-10-09', 2, 2800.00),
    (503, 'rohan deshmukh ', NULL, NULL, '2026-10-10', NULL, 1, 1500.00),
    (504, '  Kavya Nair', '9888777666', NULL, '2026-10-12', '2026-10-13', 5, 7500.00),
    (505, 'Siddharth Verma', '9777666555', NULL, '2026-10-15', NULL, 0, 0.00),
    (506, 'Meera Iyer', '9666555444', '9555444333', '2026-10-18', '2026-10-22', 4, 6200.00);

-- 2. Checking for NULL values (never use = NULL)
SELECT order_id, customer_name, order_date
FROM orders
WHERE delivery_date IS NULL;

-- 3. COALESCE (multi-level fallback) and IFNULL
SELECT
    order_id,
    TRIM(customer_name) AS clean_name,
    COALESCE(primary_phone, backup_phone, 'Not Provided') AS contact_number,
    IFNULL(CAST(delivery_date AS CHAR), 'Pending Delivery') AS delivery_status
FROM orders;

-- 4. NULLIF to prevent division-by-zero errors safely
SELECT
    order_id,
    items_count,
    total_amount,
    ROUND(total_amount / NULLIF(items_count, 0), 2) AS avg_item_price
FROM orders;

-- 5. String manipulation functions
SELECT
    order_id,
    UPPER(TRIM(customer_name)) AS formatted_name,
    LENGTH(TRIM(customer_name)) AS name_length,
    CONCAT('ORD-', order_id, '-', UPPER(SUBSTRING(TRIM(customer_name), 1, 3))) AS tracking_tag
FROM orders;

-- 6. Date arithmetic and formatting functions
SELECT
    order_id,
    DATE_FORMAT(order_date, '%d-%b-%Y') AS formatted_order_date,
    DATE_ADD(order_date, INTERVAL 7 DAY) AS return_window_end,
    DATEDIFF(delivery_date, order_date) AS days_to_deliver
FROM orders;

-- 7. Parsing a formatted date string into a MySQL DATE value
SELECT
    STR_TO_DATE('04-12-2026', '%d-%m-%Y') AS parsed_date,
    YEAR(STR_TO_DATE('04-12-2026', '%d-%m-%Y')) AS parsed_year;
