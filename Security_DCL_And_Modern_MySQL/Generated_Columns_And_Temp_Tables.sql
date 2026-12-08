-- Topic: Generated Columns (VIRTUAL vs STORED) and Session Temporary Tables
-- Concepts: GENERATED ALWAYS AS (...) VIRTUAL, STORED, Indexing Virtual Columns,
--           CREATE TEMPORARY TABLE, Staging Pipeline (UPDATE + Upsert Merge),
--           INFORMATION_SCHEMA.COLUMNS Inspection, ALTER, DELETE, DROP TEMPORARY TABLE

CREATE DATABASE IF NOT EXISTS uni_mysql_modern;
USE uni_mysql_modern;

DROP TEMPORARY TABLE IF EXISTS tmp_price_revisions;
DROP TABLE IF EXISTS invoice_lines;

-- 1. Create table combining VIRTUAL (computed on read) and STORED (persisted on disk) columns
CREATE TABLE invoice_lines (
    line_id INT PRIMARY KEY,
    sku VARCHAR(15) NOT NULL,
    item_name VARCHAR(60) NOT NULL,
    qty INT NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    tax_rate_pct DECIMAL(4, 2) NOT NULL DEFAULT 18.00,

    -- VIRTUAL: consumes no table storage, recalculated dynamically on read (can still be indexed)
    line_subtotal DECIMAL(12, 2)
        GENERATED ALWAYS AS (ROUND(qty * unit_price, 2)) VIRTUAL,

    -- STORED: persisted physically on disk, updated automatically on INSERT or UPDATE
    line_total DECIMAL(12, 2)
        GENERATED ALWAYS AS (ROUND((qty * unit_price) * (1 + tax_rate_pct / 100), 2)) STORED,

    CONSTRAINT chk_il_qty CHECK (qty > 0)
) ENGINE=InnoDB;

-- 2. ALTER table to add a VIRTUAL flag column and create secondary indexes on generated columns
ALTER TABLE invoice_lines
    ADD COLUMN is_high_value BOOLEAN
        GENERATED ALWAYS AS (line_total >= 15000.00) VIRTUAL,
    ADD INDEX idx_il_subtotal (line_subtotal),
    ADD INDEX idx_il_high_value (is_high_value);

-- 3. Seed 6 invoice lines (generated columns cannot be explicitly assigned values)
INSERT INTO invoice_lines (line_id, sku, item_name, qty, unit_price, tax_rate_pct) VALUES
    (1, 'KB-101', 'Mechanical Keyboard', 2, 6200.00, 18.00),
    (2, 'MS-102', 'Wireless Mouse', 3, 2100.00, 18.00),
    (3, 'MN-103', '27-Inch IPS Monitor', 1, 18500.00, 18.00),
    (4, 'SD-104', '1TB NVMe SSD', 2, 7400.00, 18.00),
    (5, 'HB-105', 'USB-C Hub', 4, 1800.00, 18.00),
    (6, 'CB-106', 'Braided Cable', 1, 500.00, 12.00);

SELECT * FROM invoice_lines ORDER BY line_id;

-- Verify secondary index works on VIRTUAL generated column
ANALYZE TABLE invoice_lines;

EXPLAIN
SELECT line_id, sku, line_subtotal, line_total
FROM invoice_lines
WHERE is_high_value = TRUE;

-- 4. Create session-scoped TEMPORARY TABLE for staging batch revisions
-- Temporary tables are visible only to the current connection and auto-drop on disconnect.
CREATE TEMPORARY TABLE tmp_price_revisions (
    line_id INT PRIMARY KEY,
    sku VARCHAR(15) NOT NULL,
    item_name VARCHAR(60) NOT NULL,
    new_qty INT NOT NULL,
    new_unit_price DECIMAL(10, 2) NOT NULL,
    new_tax_rate DECIMAL(4, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO tmp_price_revisions VALUES
    (1, 'KB-101', 'Mechanical Keyboard', 3, 6000.00, 18.00),
    (2, 'MS-102', 'Wireless Mouse', 4, 2000.00, 18.00),
    (5, 'HB-105', 'USB-C Hub', 5, 1750.00, 18.00),
    (7, 'RT-107', 'Wi-Fi 6 Router', 2, 4900.00, 18.00),
    (8, 'ST-108', 'Laptop Stand', 2, 1600.00, 12.00);

-- 5. Merge staged changes into invoice_lines via Upsert (generated columns auto-recalculate)
INSERT INTO invoice_lines (line_id, sku, item_name, qty, unit_price, tax_rate_pct)
SELECT line_id, sku, item_name, new_qty, new_unit_price, new_tax_rate
FROM tmp_price_revisions AS staged
ON DUPLICATE KEY UPDATE
    qty = staged.new_qty,
    unit_price = staged.new_unit_price,
    tax_rate_pct = staged.new_tax_rate;

-- 6. DELETE low-value single-item line using generated column predicate
DELETE FROM invoice_lines
WHERE line_total < 1000.00;

-- 7. Inspect generated column expressions from INFORMATION_SCHEMA.COLUMNS
SELECT COLUMN_NAME, DATA_TYPE, EXTRA, GENERATION_EXPRESSION
FROM INFORMATION_SCHEMA.COLUMNS
WHERE TABLE_SCHEMA = 'uni_mysql_modern'
  AND TABLE_NAME = 'invoice_lines'
  AND GENERATION_EXPRESSION <> ''
ORDER BY ORDINAL_POSITION;

-- 8. Explicitly drop temporary staging table and verify final invoice totals
DROP TEMPORARY TABLE IF EXISTS tmp_price_revisions;

SELECT
    line_id,
    sku,
    qty,
    unit_price,
    line_subtotal,
    line_total,
    is_high_value
FROM invoice_lines
ORDER BY line_total DESC;
