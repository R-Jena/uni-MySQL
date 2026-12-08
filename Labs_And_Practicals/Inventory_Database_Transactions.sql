-- Topic: InventoryDB Practical — Transactions, Savepoints, and Stock Recovery
-- Concepts: START TRANSACTION, COMMIT, ROLLBACK, SAVEPOINT, ROLLBACK TO SAVEPOINT,
--           RELEASE SAVEPOINT, FOR UPDATE Row Locking, ALTER, Upsert, DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_inventory_lab;
USE uni_mysql_inventory_lab;

DROP TABLE IF EXISTS stock_movements;
DROP TABLE IF EXISTS inventory_products;

-- 1. Create InnoDB tables with stock invariant constraint
CREATE TABLE inventory_products (
    prod_id INT PRIMARY KEY,
    prod_name VARCHAR(60) NOT NULL,
    category VARCHAR(30) NOT NULL,
    quantity INT NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    CONSTRAINT chk_inv_lab_qty CHECK (quantity >= 0)
) ENGINE=InnoDB;

CREATE TABLE stock_movements (
    move_id INT AUTO_INCREMENT PRIMARY KEY,
    prod_id INT NOT NULL,
    move_type ENUM('IN', 'OUT', 'ADJUST') NOT NULL,
    qty_delta INT NOT NULL,
    remarks VARCHAR(80) NOT NULL,
    moved_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    CONSTRAINT fk_sm_prod
        FOREIGN KEY (prod_id) REFERENCES inventory_products(prod_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 2. Seed 6 inventory products
INSERT INTO inventory_products (prod_id, prod_name, category, quantity, unit_price) VALUES
    (1, 'Mechanical Keyboard', 'Peripherals', 20, 6200.00),
    (2, 'Wireless Mouse', 'Peripherals', 35, 2100.00),
    (3, '27-Inch IPS Monitor', 'Displays', 8, 18500.00),
    (4, '1TB NVMe SSD', 'Storage', 15, 7400.00),
    (5, 'USB-C Hub', 'Accessories', 40, 1800.00),
    (6, 'Obsolete VGA Cable', 'Accessories', 0, 250.00);

-- 3. ALTER inventory_products to add reorder threshold
ALTER TABLE inventory_products
    ADD COLUMN reorder_level INT NOT NULL DEFAULT 10 AFTER quantity;

-- 4. Transaction 1 (COMMIT): dispatch customer order with row-level lock and audit entry
START TRANSACTION;

SELECT prod_id, quantity
FROM inventory_products
WHERE prod_id IN (1, 2)
ORDER BY prod_id ASC
FOR UPDATE;

UPDATE inventory_products
SET quantity = quantity - 4
WHERE prod_id = 1;

UPDATE inventory_products
SET quantity = quantity - 6
WHERE prod_id = 2;

INSERT INTO stock_movements (prod_id, move_type, qty_delta, remarks) VALUES
    (1, 'OUT', -4, 'Dispatched Order #301'),
    (2, 'OUT', -6, 'Dispatched Order #301');

COMMIT;

-- 5. Transaction 2 (ROLLBACK): accidental bulk price drop and deletion undone cleanly
START TRANSACTION;

UPDATE inventory_products
SET unit_price = 100.00
WHERE category = 'Displays';

DELETE FROM inventory_products
WHERE prod_id = 4;

-- Inspect uncommitted state before aborting
SELECT prod_id, prod_name, unit_price FROM inventory_products WHERE prod_id IN (3, 4);

ROLLBACK;

-- Confirm original rows and prices are fully restored
SELECT prod_id, prod_name, unit_price FROM inventory_products WHERE prod_id IN (3, 4);

-- 6. Transaction 3 (SAVEPOINT & Partial Rollback): multi-step restock and catalog merge
START TRANSACTION;

-- Step A: Restock existing displays
UPDATE inventory_products
SET quantity = quantity + 5
WHERE prod_id = 3;

INSERT INTO stock_movements (prod_id, move_type, qty_delta, remarks)
VALUES (3, 'IN', 5, 'Supplier Shipment #S12');

SAVEPOINT sp_restock_done;

-- Step B: Tentative price hike and faulty stock deduction (to be rolled back)
UPDATE inventory_products
SET quantity = quantity - 10,
    unit_price = unit_price + 1500.00
WHERE prod_id = 4;

INSERT INTO stock_movements (prod_id, move_type, qty_delta, remarks)
VALUES (4, 'ADJUST', -10, 'Erroneous adjustment');

-- Undo Step B only while preserving Step A
ROLLBACK TO SAVEPOINT sp_restock_done;

-- Step C: Valid Upsert adding a new SKU and topping up USB-C Hubs, plus removing obsolete SKU
INSERT INTO inventory_products (prod_id, prod_name, category, quantity, reorder_level, unit_price) VALUES
    (5, 'USB-C Hub', 'Accessories', 10, 10, 1750.00),
    (7, 'Wi-Fi 6 Adapter', 'Networking', 18, 5, 2900.00) AS incoming
ON DUPLICATE KEY UPDATE
    quantity = inventory_products.quantity + incoming.quantity,
    unit_price = incoming.unit_price;

DELETE FROM inventory_products
WHERE prod_id = 6 AND quantity = 0;

RELEASE SAVEPOINT sp_restock_done;
COMMIT;

-- 7. Final inventory report and movement audit log
SELECT
    prod_id,
    prod_name,
    category,
    quantity,
    reorder_level,
    IF(quantity <= reorder_level, 'REORDER', 'SUFFICIENT') AS stock_alert,
    unit_price
FROM inventory_products
ORDER BY prod_id;

SELECT * FROM stock_movements ORDER BY move_id;
