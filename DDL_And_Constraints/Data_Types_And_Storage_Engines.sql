-- Topic: MySQL Data Types, Character Sets, and Storage Engines
-- Concepts: INT/TINYINT UNSIGNED, DECIMAL vs FLOAT, CHAR vs VARCHAR vs TEXT,
--                  ENUM, BOOLEAN, DATE/DATETIME/TIMESTAMP, InnoDB vs MyISAM, utf8mb4


CREATE DATABASE IF NOT EXISTS uni_mysql_ddl;
USE uni_mysql_ddl;

DROP TABLE IF EXISTS product_catalog;
DROP TABLE IF EXISTS legacy_audit_log;

-- 1. Demonstrating core data types with InnoDB (default transactional engine)
-- Note: Use DECIMAL for financial amounts to avoid binary floating-point rounding errors.
CREATE TABLE product_catalog (
    product_id INT UNSIGNED AUTO_INCREMENT PRIMARY KEY,
    sku CHAR(10) NOT NULL,                              -- Fixed-length code
    product_name VARCHAR(100) NOT NULL,                 -- Variable-length text
    description TEXT,                                   -- Large text block
    stock_qty SMALLINT UNSIGNED NOT NULL DEFAULT 0,
    unit_price DECIMAL(10, 2) NOT NULL,                 -- Exact precision for currency
    approx_weight_kg FLOAT,                             -- Approximate precision acceptable for measurements
    status ENUM('ACTIVE', 'DISCONTINUED', 'OUT_OF_STOCK') NOT NULL DEFAULT 'ACTIVE',
    is_featured BOOLEAN NOT NULL DEFAULT FALSE,         -- Stored internally as TINYINT(1)
    launch_date DATE,                                   -- YYYY-MM-DD (no timezone)
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB
  DEFAULT CHARSET=utf8mb4
  COLLATE=utf8mb4_0900_ai_ci;

-- 2. Storage Engine comparison: MyISAM (legacy, non-transactional, no FK enforcement)
CREATE TABLE legacy_audit_log (
    log_id INT AUTO_INCREMENT PRIMARY KEY,
    event_message VARCHAR(200) NOT NULL,
    logged_at DATETIME DEFAULT CURRENT_TIMESTAMP
) ENGINE=MyISAM
  DEFAULT CHARSET=utf8mb4;

-- 3. Insert sample data
INSERT INTO product_catalog (
    sku, product_name, description, stock_qty, unit_price, approx_weight_kg, status, is_featured, launch_date
) VALUES
    ('SKU-000101', 'Mechanical Keyboard', 'Tactile switches with USB-C cable', 45, 3499.50, 0.85, 'ACTIVE', TRUE, '2025-08-15'),
    ('SKU-000102', 'USB-C Hub', '7-in-1 aluminum adapter', 0, 1899.00, 0.12, 'OUT_OF_STOCK', FALSE, '2025-10-01');

INSERT INTO legacy_audit_log (event_message) VALUES
    ('Initial catalog seed completed');

-- 4. Verify stored data and floating-point vs DECIMAL behavior
SELECT product_id, sku, product_name, unit_price, status, is_featured, created_at
FROM product_catalog;

-- Precision comparison check: DECIMAL stays exact, FLOAT can introduce drift
SELECT
    CAST(0.1 AS DECIMAL(10,2)) + CAST(0.2 AS DECIMAL(10,2)) AS exact_decimal_sum,
    CAST(0.1 AS FLOAT) + CAST(0.2 AS FLOAT) AS approx_float_sum;

-- 5. Inspect storage engines and character sets
SHOW TABLE STATUS WHERE Name IN ('product_catalog', 'legacy_audit_log');
