-- Topic: Upsert and Replace Operations
-- Concepts: INSERT ... ON DUPLICATE KEY UPDATE, Row Aliasing (MySQL 8.0+),
--           Batch Upsert, REPLACE INTO Semantics, Auto-Increment Side Effects

CREATE DATABASE IF NOT EXISTS uni_mysql_dml;
USE uni_mysql_dml;

DROP TABLE IF EXISTS inventory_items;

-- 1. Create table with AUTO_INCREMENT PK and UNIQUE business key (sku)
CREATE TABLE inventory_items (
    item_id INT AUTO_INCREMENT PRIMARY KEY,
    sku VARCHAR(15) NOT NULL UNIQUE,
    item_name VARCHAR(80) NOT NULL,
    stock_qty INT NOT NULL DEFAULT 0,
    unit_price DECIMAL(10, 2) NOT NULL,
    supplier_note VARCHAR(100) DEFAULT 'Standard Stock'
) ENGINE=InnoDB;

INSERT INTO inventory_items (sku, item_name, stock_qty, unit_price, supplier_note) VALUES
    ('SKU-101', 'Mechanical Keyboard', 20, 3200.00, 'Direct Vendor'),
    ('SKU-102', 'Wireless Mouse', 35, 1150.00, 'Direct Vendor');

SELECT * FROM inventory_items;

-- 2. Single-row Upsert using MySQL 8.0+ row alias syntax
-- If SKU-102 exists, add incoming stock and refresh unit_price while preserving item_id and supplier_note.
INSERT INTO inventory_items (sku, item_name, stock_qty, unit_price)
VALUES ('SKU-102', 'Wireless Mouse', 15, 1199.00) AS incoming
ON DUPLICATE KEY UPDATE
    stock_qty = inventory_items.stock_qty + incoming.stock_qty,
    unit_price = incoming.unit_price;

-- 3. Batch Upsert: mixes brand-new SKUs (inserted) with existing SKUs (updated)
INSERT INTO inventory_items (sku, item_name, stock_qty, unit_price) VALUES
    ('SKU-101', 'Mechanical Keyboard', 10, 3150.00),
    ('SKU-103', 'USB-C Hub', 50, 1799.00),
    ('SKU-104', '27-Inch Monitor', 12, 18500.00) AS incoming
ON DUPLICATE KEY UPDATE
    stock_qty = inventory_items.stock_qty + incoming.stock_qty,
    unit_price = incoming.unit_price;

SELECT * FROM inventory_items;

-- 4. REPLACE INTO demonstration
-- Internally performs DELETE + INSERT on key collision:
--   a) item_id increments to a new AUTO_INCREMENT value.
--   b) Omitted columns (supplier_note) reset to their DEFAULT value instead of staying intact.
REPLACE INTO inventory_items (sku, item_name, stock_qty, unit_price)
VALUES ('SKU-101', 'Mechanical Keyboard Gen-2', 40, 3499.00);

-- Compare item_id and supplier_note for SKU-101 vs SKU-102
SELECT * FROM inventory_items ORDER BY item_id;
