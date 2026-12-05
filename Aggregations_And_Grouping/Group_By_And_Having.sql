-- Topic: Grouping, Group Filtering, and Summary Table Synchronization
-- Concepts: GROUP BY, Multi-Column GROUP BY, WHERE vs HAVING, Conditional Aggregation,
--           ALTER, UPDATE, Materialized Summary Table, Upsert Merge, DELETE, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_aggregations;
USE uni_mysql_aggregations;

DROP TABLE IF EXISTS regional_sales_archive;
DROP TABLE IF EXISTS regional_sales_summary;
DROP TABLE IF EXISTS sales_records;

-- 1. Create sales table and seed 6 transactions
CREATE TABLE sales_records (
    sale_id INT PRIMARY KEY,
    region VARCHAR(20) NOT NULL,
    category VARCHAR(30) NOT NULL,
    units_sold INT NOT NULL,
    unit_price DECIMAL(10, 2) NOT NULL,
    order_status ENUM('COMPLETED', 'CANCELLED', 'REFUNDED') NOT NULL DEFAULT 'COMPLETED'
) ENGINE=InnoDB;

INSERT INTO sales_records (sale_id, region, category, units_sold, unit_price, order_status) VALUES
    (101, 'West', 'Hardware', 4, 3500.00, 'COMPLETED'),
    (102, 'West', 'Software', 10, 1200.00, 'COMPLETED'),
    (103, 'North', 'Hardware', 2, 4200.00, 'COMPLETED'),
    (104, 'North', 'Hardware', 3, 4000.00, 'CANCELLED'),
    (105, 'South', 'Software', 8, 1500.00, 'COMPLETED'),
    (106, 'West', 'Hardware', 5, 3400.00, 'COMPLETED');

-- 2. ALTER table to track discount percentage and UPDATE targeted records
ALTER TABLE sales_records
    ADD COLUMN discount_pct DECIMAL(4, 2) NOT NULL DEFAULT 0.00 AFTER unit_price;

UPDATE sales_records
SET discount_pct = 10.00
WHERE units_sold >= 5 AND order_status = 'COMPLETED';

-- 3. Single-column GROUP BY with WHERE (row filter) vs HAVING (group filter)
SELECT
    region,
    COUNT(*) AS completed_orders,
    SUM(units_sold) AS total_units,
    ROUND(SUM(units_sold * unit_price * (1 - discount_pct / 100)), 2) AS net_revenue
FROM sales_records
WHERE order_status = 'COMPLETED'
GROUP BY region
HAVING net_revenue >= 10000.00
ORDER BY net_revenue DESC;

-- 4. Multi-column GROUP BY with conditional aggregation
SELECT
    region,
    category,
    COUNT(*) AS total_orders,
    SUM(CASE WHEN order_status = 'COMPLETED' THEN 1 ELSE 0 END) AS fulfilled_orders,
    SUM(CASE WHEN order_status <> 'COMPLETED' THEN 1 ELSE 0 END) AS non_fulfilled_orders,
    SUM(CASE WHEN order_status = 'COMPLETED' THEN units_sold * unit_price ELSE 0 END) AS gross_revenue
FROM sales_records
GROUP BY region, category
ORDER BY region ASC, gross_revenue DESC;

-- 5. Materialize grouped results into a summary table and add a PRIMARY KEY via ALTER
CREATE TABLE regional_sales_summary AS
SELECT
    region,
    COUNT(*) AS order_count,
    SUM(units_sold) AS total_units,
    ROUND(SUM(units_sold * unit_price * (1 - discount_pct / 100)), 2) AS net_revenue
FROM sales_records
WHERE order_status = 'COMPLETED'
GROUP BY region;

ALTER TABLE regional_sales_summary
    ADD PRIMARY KEY (region);

SELECT * FROM regional_sales_summary;

-- 6. Clean out cancelled orders and add a new completed sale, then merge into summary
DELETE FROM sales_records
WHERE order_status = 'CANCELLED';

INSERT INTO sales_records (sale_id, region, category, units_sold, unit_price, discount_pct, order_status)
VALUES (107, 'East', 'Software', 6, 2000.00, 10.00, 'COMPLETED');

INSERT INTO regional_sales_summary (region, order_count, total_units, net_revenue)
SELECT region, order_count, total_units, net_revenue
FROM (
    SELECT
        region,
        COUNT(*) AS order_count,
        SUM(units_sold) AS total_units,
        ROUND(SUM(units_sold * unit_price * (1 - discount_pct / 100)), 2) AS net_revenue
    FROM sales_records
    WHERE order_status = 'COMPLETED'
    GROUP BY region
) AS updated_totals
ON DUPLICATE KEY UPDATE
    order_count = updated_totals.order_count,
    total_units = updated_totals.total_units,
    net_revenue = updated_totals.net_revenue;

-- 7. Archive and drop temporary backup cleanly
CREATE TABLE regional_sales_archive LIKE regional_sales_summary;
INSERT INTO regional_sales_archive SELECT * FROM regional_sales_summary;

SELECT * FROM regional_sales_summary ORDER BY net_revenue DESC;
DROP TABLE IF EXISTS regional_sales_archive;
