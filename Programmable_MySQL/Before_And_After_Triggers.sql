-- Topic: BEFORE and AFTER Triggers for Validation and Audit Logging
-- Concepts: BEFORE INSERT, BEFORE UPDATE, AFTER UPDATE, AFTER DELETE,
--           NEW and OLD Row Accessors, SIGNAL SQLSTATE '45000',
--           ALTER, Upsert Trigger Firing, SHOW TRIGGERS, DROP TRIGGER

CREATE DATABASE IF NOT EXISTS uni_mysql_programmable;
USE uni_mysql_programmable;

DROP TRIGGER IF EXISTS trg_inventory_temp_check;
DROP TRIGGER IF EXISTS trg_inventory_after_delete;
DROP TRIGGER IF EXISTS trg_inventory_after_update;
DROP TRIGGER IF EXISTS trg_inventory_before_update;
DROP TRIGGER IF EXISTS trg_inventory_before_insert;
DROP TABLE IF EXISTS inventory_audit_log;
DROP TABLE IF EXISTS inventory;

-- 1. Create base inventory table and audit trail table
CREATE TABLE inventory (
    item_id INT PRIMARY KEY,
    sku VARCHAR(15) NOT NULL UNIQUE,
    item_name VARCHAR(60) NOT NULL,
    stock_qty INT NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE inventory_audit_log (
    audit_id INT AUTO_INCREMENT PRIMARY KEY,
    item_id INT NOT NULL,
    action_type ENUM('UPDATE', 'DELETE') NOT NULL,
    old_qty INT NULL,
    new_qty INT NULL,
    old_price DECIMAL(10, 2) NULL,
    new_price DECIMAL(10, 2) NULL,
    logged_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 2. ALTER inventory to add a trigger-maintained stock status column
ALTER TABLE inventory
    ADD COLUMN stock_status ENUM('IN_STOCK', 'LOW_STOCK', 'OUT_OF_STOCK') NOT NULL DEFAULT 'IN_STOCK';

DELIMITER //

-- 3. BEFORE INSERT trigger: normalize SKU, validate values, and auto-derive stock_status
CREATE TRIGGER trg_inventory_before_insert
BEFORE INSERT ON inventory
FOR EACH ROW
BEGIN
    SET NEW.sku = UPPER(TRIM(NEW.sku));

    IF NEW.stock_qty < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Stock quantity cannot be negative on insert';
    END IF;

    IF NEW.unit_price <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Unit price must be greater than zero';
    END IF;

    SET NEW.stock_status = CASE
        WHEN NEW.stock_qty = 0 THEN 'OUT_OF_STOCK'
        WHEN NEW.stock_qty <= 5 THEN 'LOW_STOCK'
        ELSE 'IN_STOCK'
    END;
END //

-- 4. BEFORE UPDATE trigger: guard invariants and synchronize stock_status automatically
CREATE TRIGGER trg_inventory_before_update
BEFORE UPDATE ON inventory
FOR EACH ROW
BEGIN
    IF NEW.stock_qty < 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Stock quantity cannot drop below zero';
    END IF;

    IF NEW.unit_price <= 0 THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Unit price must remain positive';
    END IF;

    SET NEW.stock_status = CASE
        WHEN NEW.stock_qty = 0 THEN 'OUT_OF_STOCK'
        WHEN NEW.stock_qty <= 5 THEN 'LOW_STOCK'
        ELSE 'IN_STOCK'
    END;
END //

-- 5. AFTER UPDATE trigger: log quantity or price changes into audit table
CREATE TRIGGER trg_inventory_after_update
AFTER UPDATE ON inventory
FOR EACH ROW
BEGIN
    IF OLD.stock_qty <> NEW.stock_qty OR OLD.unit_price <> NEW.unit_price THEN
        INSERT INTO inventory_audit_log (
            item_id, action_type, old_qty, new_qty, old_price, new_price
        ) VALUES (
            NEW.item_id, 'UPDATE', OLD.stock_qty, NEW.stock_qty, OLD.unit_price, NEW.unit_price
        );
    END IF;
END //

-- 6. AFTER DELETE trigger: preserve snapshot of deleted items in audit table
CREATE TRIGGER trg_inventory_after_delete
AFTER DELETE ON inventory
FOR EACH ROW
BEGIN
    INSERT INTO inventory_audit_log (
        item_id, action_type, old_qty, new_qty, old_price, new_price
    ) VALUES (
        OLD.item_id, 'DELETE', OLD.stock_qty, NULL, OLD.unit_price, NULL
    );
END //

DELIMITER ;

-- 7. Seed 6 items (BEFORE INSERT normalizes lowercase SKUs and sets stock_status)
INSERT INTO inventory (item_id, sku, item_name, stock_qty, unit_price) VALUES
    (1, '  kb-101 ', 'Mechanical Keyboard', 14, 6200.00),
    (2, 'ms-102', 'Wireless Mouse', 4, 2100.00),
    (3, 'mn-103', '27-Inch IPS Monitor', 0, 18500.00),
    (4, 'hb-104', 'USB-C Hub', 22, 1800.00),
    (5, 'sd-105', '1TB NVMe SSD', 8, 7200.00),
    (6, 'cb-106', 'Braided Cable', 3, 550.00);

SELECT * FROM inventory ORDER BY item_id;

-- 8. Trigger UPDATE and Upsert paths (both fire BEFORE UPDATE + AFTER UPDATE)
UPDATE inventory
SET stock_qty = 0, unit_price = 2250.00
WHERE item_id = 2;

INSERT INTO inventory (item_id, sku, item_name, stock_qty, unit_price)
VALUES (3, 'mn-103', '27-Inch IPS Monitor', 10, 18900.00) AS incoming
ON DUPLICATE KEY UPDATE
    stock_qty = inventory.stock_qty + incoming.stock_qty,
    unit_price = incoming.unit_price;

-- 9. Trigger AFTER DELETE audit capture
DELETE FROM inventory WHERE item_id = 6;

-- Validation guard test (uncomment to observe SIGNAL SQLSTATE '45000' error)
-- UPDATE inventory SET stock_qty = -5 WHERE item_id = 1;

-- 10. Inspect active triggers, inventory state, and audit trail
SHOW TRIGGERS FROM uni_mysql_programmable LIKE 'inventory';
SELECT * FROM inventory ORDER BY item_id;
SELECT * FROM inventory_audit_log ORDER BY audit_id;
