-- Topic: Native JSON Storage, Manipulation, and Relational Flattening
-- Concepts: JSON Data Type, JSON_OBJECT, JSON_ARRAY, -> and ->> Operators,
--           JSON_CONTAINS, JSON_SET, JSON_REPLACE, JSON_REMOVE, JSON_MERGE_PATCH,
--           JSON_TABLE, Multi-Valued Indexes, ALTER, UPDATE, Upsert, DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_modern;
USE uni_mysql_modern;

DROP TABLE IF EXISTS product_specs;

-- 1. Create table with native JSON column and seed 6 hardware items
CREATE TABLE product_specs (
    product_id INT PRIMARY KEY,
    sku VARCHAR(15) NOT NULL UNIQUE,
    product_name VARCHAR(60) NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    metadata JSON NOT NULL
) ENGINE=InnoDB;

INSERT INTO product_specs (product_id, sku, product_name, unit_price, metadata) VALUES
    (1, 'KB-101', 'Mechanical Keyboard', 6500.00,
     JSON_OBJECT('brand', 'Keychron', 'warranty_yrs', 2, 'wireless', TRUE, 'tags', JSON_ARRAY('peripherals', 'tactile', 'usb-c'))),
    (2, 'MS-102', 'Wireless Mouse', 2400.00,
     JSON_OBJECT('brand', 'Logitech', 'warranty_yrs', 1, 'wireless', TRUE, 'tags', JSON_ARRAY('peripherals', 'ergonomic'))),
    (3, 'MN-103', '27-Inch IPS Monitor', 19500.00,
     JSON_OBJECT('brand', 'LG', 'warranty_yrs', 3, 'wireless', FALSE, 'tags', JSON_ARRAY('displays', '144hz', 'usb-c'))),
    (4, 'SD-104', '1TB NVMe SSD', 7400.00,
     JSON_OBJECT('brand', 'Samsung', 'warranty_yrs', 5, 'wireless', FALSE, 'tags', JSON_ARRAY('storage', 'pcie4'))),
    (5, 'HB-105', 'USB-C Docking Hub', 3200.00,
     JSON_OBJECT('brand', 'Anker', 'warranty_yrs', 2, 'wireless', FALSE, 'tags', JSON_ARRAY('accessories', 'usb-c'))),
    (6, 'CB-106', 'Legacy VGA Adapter', 450.00,
     JSON_OBJECT('brand', 'Generic', 'warranty_yrs', 1, 'wireless', FALSE, 'tags', JSON_ARRAY('legacy', 'deprecated')));

-- 2. ALTER table to add status and a Multi-Valued Index on JSON tags array (MySQL 8.0.17+)
ALTER TABLE product_specs
    ADD COLUMN is_active BOOLEAN NOT NULL DEFAULT TRUE,
    ADD INDEX idx_metadata_tags ((CAST(metadata->'$.tags' AS CHAR(30) ARRAY)));

ANALYZE TABLE product_specs;

-- 3. Query JSON fields using -> (JSON quoted) and ->> (unquoted string)
SELECT
    sku,
    product_name,
    metadata->>'$.brand' AS brand,
    CAST(metadata->>'$.warranty_yrs' AS UNSIGNED) AS warranty_yrs,
    metadata->'$.tags' AS tags_json
FROM product_specs
WHERE CAST(metadata->>'$.warranty_yrs' AS UNSIGNED) >= 2
ORDER BY warranty_yrs DESC, unit_price DESC;

-- 4. Filter JSON array using MEMBER OF() to leverage the Multi-Valued Index
EXPLAIN
SELECT sku, product_name, unit_price
FROM product_specs
WHERE 'usb-c' MEMBER OF (metadata->'$.tags');

SELECT sku, product_name, metadata->>'$.brand' AS brand
FROM product_specs
WHERE JSON_CONTAINS(metadata->'$.tags', '"peripherals"');

-- 5. Flatten nested JSON arrays into relational rows using JSON_TABLE
SELECT
    p.sku,
    p.product_name,
    jt.tag_name
FROM product_specs p
CROSS JOIN JSON_TABLE(
    p.metadata,
    '$.tags[*]' COLUMNS (
        tag_name VARCHAR(30) PATH '$'
    )
) AS jt
ORDER BY p.sku, jt.tag_name;

-- 6. In-place JSON updates: JSON_SET, JSON_REPLACE, JSON_ARRAY_APPEND, and JSON_REMOVE
UPDATE product_specs
SET metadata = JSON_SET(metadata, '$.warranty_yrs', 3, '$.origin', 'Japan')
WHERE sku = 'KB-101';

UPDATE product_specs
SET metadata = JSON_ARRAY_APPEND(metadata, '$.tags', 'bluetooth')
WHERE sku = 'MS-102';

UPDATE product_specs
SET metadata = JSON_REMOVE(metadata, '$.wireless')
WHERE sku = 'SD-104';

-- 7. Upsert with JSON_MERGE_PATCH (RFC 7396 partial merge on existing key)
INSERT INTO product_specs (product_id, sku, product_name, unit_price, metadata) VALUES
    (3, 'MN-103', '27-Inch IPS Monitor', 18900.00, JSON_OBJECT('hdr_supported', TRUE, 'warranty_yrs', 4)),
    (7, 'RT-107', 'Wi-Fi 6 Router', 4900.00,
     JSON_OBJECT('brand', 'TP-Link', 'warranty_yrs', 3, 'tags', JSON_ARRAY('networking', 'wifi6'))) AS incoming
ON DUPLICATE KEY UPDATE
    unit_price = incoming.unit_price,
    metadata = JSON_MERGE_PATCH(product_specs.metadata, incoming.metadata);

-- 8. DELETE deprecated items by inspecting JSON tags and drop test index if unneeded
DELETE FROM product_specs
WHERE JSON_CONTAINS(metadata->'$.tags', '"deprecated"');

SELECT product_id, sku, product_name, unit_price, metadata
FROM product_specs
ORDER BY product_id;
