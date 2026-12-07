-- Topic: Transaction Savepoints and Partial Rollback Workflows
-- Concepts: SAVEPOINT, ROLLBACK TO SAVEPOINT, RELEASE SAVEPOINT,
--           Multi-Step Order Checkout, ALTER, Upsert, DELETE, Final COMMIT

CREATE DATABASE IF NOT EXISTS uni_mysql_transactions;
USE uni_mysql_transactions;

DROP TABLE IF EXISTS checkout_items;
DROP TABLE IF EXISTS checkout_orders;
DROP TABLE IF EXISTS warehouse_stock;

-- 1. Create tables and seed 6 inventory items
CREATE TABLE warehouse_stock (
    sku VARCHAR(12) PRIMARY KEY,
    item_name VARCHAR(60) NOT NULL,
    available_qty INT NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    CONSTRAINT chk_wh_qty CHECK (available_qty >= 0)
) ENGINE=InnoDB;

CREATE TABLE checkout_orders (
    order_id INT PRIMARY KEY,
    customer_name VARCHAR(60) NOT NULL,
    order_total DECIMAL(12, 2) NOT NULL DEFAULT 0.00,
    status ENUM('DRAFT', 'CONFIRMED', 'CANCELLED') NOT NULL DEFAULT 'DRAFT'
) ENGINE=InnoDB;

CREATE TABLE checkout_items (
    order_id INT NOT NULL,
    sku VARCHAR(12) NOT NULL,
    qty INT NOT NULL,
    line_total DECIMAL(10, 2) NOT NULL,
    PRIMARY KEY (order_id, sku),
    CONSTRAINT fk_ci_order
        FOREIGN KEY (order_id) REFERENCES checkout_orders(order_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_ci_sku
        FOREIGN KEY (sku) REFERENCES warehouse_stock(sku)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

INSERT INTO warehouse_stock (sku, item_name, available_qty, unit_price) VALUES
    ('KB-101', 'Mechanical Keyboard', 15, 6000.00),
    ('MS-102', 'Wireless Mouse', 25, 2200.00),
    ('MN-103', '27-Inch IPS Monitor', 2, 18500.00),
    ('HB-104', 'USB-C Hub', 30, 1800.00),
    ('SD-105', '1TB NVMe SSD', 10, 7200.00),
    ('CB-106', 'Braided USB-C Cable', 50, 650.00);

-- 2. ALTER warehouse_stock to track reserved units
ALTER TABLE warehouse_stock
    ADD COLUMN reserved_qty INT NOT NULL DEFAULT 0 AFTER available_qty;

-- 3. Multi-stage transaction using SAVEPOINTs
START TRANSACTION;

-- Step A: Create order header
INSERT INTO checkout_orders (order_id, customer_name, status)
VALUES (9001, 'Aarav Kulkarni', 'DRAFT');

SAVEPOINT sp_order_created;

-- Step B: Reserve valid items (Keyboard x1, Mouse x2)
UPDATE warehouse_stock
SET available_qty = available_qty - 1,
    reserved_qty = reserved_qty + 1
WHERE sku = 'KB-101';

UPDATE warehouse_stock
SET available_qty = available_qty - 2,
    reserved_qty = reserved_qty + 2
WHERE sku = 'MS-102';

INSERT INTO checkout_items (order_id, sku, qty, line_total) VALUES
    (9001, 'KB-101', 1, 6000.00),
    (9001, 'MS-102', 2, 4400.00);

SAVEPOINT sp_core_items_added;

-- Step C: Tentatively add an optional accessory and bulk monitor request
UPDATE warehouse_stock
SET available_qty = available_qty - 2,
    reserved_qty = reserved_qty + 2
WHERE sku = 'MN-103';

INSERT INTO checkout_items (order_id, sku, qty, line_total)
VALUES (9001, 'MN-103', 2, 37000.00);

-- Customer exceeds budget and removes the tentative monitor stage:
-- Roll back ONLY Step C while keeping Step A and Step B intact
ROLLBACK TO SAVEPOINT sp_core_items_added;

-- Step D: Add a smaller replacement item via Upsert and finalize order total
UPDATE warehouse_stock
SET available_qty = available_qty - 1,
    reserved_qty = reserved_qty + 1
WHERE sku = 'HB-104';

INSERT INTO checkout_items (order_id, sku, qty, line_total) VALUES
    (9001, 'HB-104', 1, 1800.00),
    (9001, 'MS-102', 1, 2200.00) AS incoming
ON DUPLICATE KEY UPDATE
    qty = checkout_items.qty + incoming.qty,
    line_total = checkout_items.line_total + incoming.line_total;

UPDATE warehouse_stock
SET available_qty = available_qty - 1,
    reserved_qty = reserved_qty + 1
WHERE sku = 'MS-102';

UPDATE checkout_orders
SET order_total = (SELECT SUM(line_total) FROM checkout_items WHERE order_id = 9001),
    status = 'CONFIRMED'
WHERE order_id = 9001;

-- Release savepoints once no longer needed (frees savepoint memory markers)
RELEASE SAVEPOINT sp_core_items_added;
RELEASE SAVEPOINT sp_order_created;

COMMIT;

-- 4. Clean up an unreferenced low-cost cable SKU outside the checkout transaction
DELETE FROM warehouse_stock
WHERE sku = 'CB-106' AND reserved_qty = 0;

-- 5. Verify final stock, order header, and line items
SELECT * FROM warehouse_stock ORDER BY sku;
SELECT * FROM checkout_orders;
SELECT * FROM checkout_items ORDER BY sku;
