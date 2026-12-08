-- Topic: Non-Recursive Common Table Expressions (CTEs)
-- Concepts: WITH Clause, Chained Multi-CTEs, CTE-Driven UPDATE and DELETE,
--           ALTER, Materialized Summary Table, Upsert Merge, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_window_cte;
USE uni_mysql_window_cte;

DROP TABLE IF EXISTS dept_performance_summary;
DROP TABLE IF EXISTS sales_orders;
DROP TABLE IF EXISTS sales_reps;

-- 1. Create normalized tables and seed 5-6 sample records each
CREATE TABLE sales_reps (
    rep_id INT PRIMARY KEY,
    rep_name VARCHAR(60) NOT NULL,
    region VARCHAR(20) NOT NULL,
    monthly_target DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE sales_orders (
    order_id INT PRIMARY KEY,
    rep_id INT NOT NULL,
    order_date DATE NOT NULL,
    amount DECIMAL(10, 2) NOT NULL,
    status ENUM('COMPLETED', 'CANCELLED') NOT NULL DEFAULT 'COMPLETED',
    CONSTRAINT fk_so_rep
        FOREIGN KEY (rep_id) REFERENCES sales_reps(rep_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO sales_reps (rep_id, rep_name, region, monthly_target) VALUES
    (1, 'Aarav Kulkarni', 'West', 50000.00),
    (2, 'Sneha Patil', 'West', 45000.00),
    (3, 'Rohan Deshmukh', 'North', 40000.00),
    (4, 'Kavya Nair', 'South', 55000.00),
    (5, 'Siddharth Verma', 'North', 35000.00);

INSERT INTO sales_orders (order_id, rep_id, order_date, amount, status) VALUES
    (1001, 1, '2026-11-02', 34000.00, 'COMPLETED'),
    (1002, 1, '2026-11-10', 26000.00, 'COMPLETED'),
    (1003, 2, '2026-11-05', 48000.00, 'COMPLETED'),
    (1004, 3, '2026-11-08', 22000.00, 'COMPLETED'),
    (1005, 4, '2026-11-12', 61000.00, 'COMPLETED'),
    (1006, 5, '2026-11-15', 15000.00, 'CANCELLED');

-- 2. ALTER sales_reps to track performance status
ALTER TABLE sales_reps
    ADD COLUMN tier ENUM('STANDARD', 'TARGET_MET') NOT NULL DEFAULT 'STANDARD';

-- 3. Chained CTEs: compute rep totals, then compare against regional averages
WITH rep_totals AS (
    SELECT
        r.rep_id,
        r.rep_name,
        r.region,
        r.monthly_target,
        COALESCE(SUM(CASE WHEN o.status = 'COMPLETED' THEN o.amount ELSE 0 END), 0.00) AS total_sales
    FROM sales_reps r
    LEFT JOIN sales_orders o ON r.rep_id = o.rep_id
    GROUP BY r.rep_id, r.rep_name, r.region, r.monthly_target
),
regional_benchmarks AS (
    SELECT
        region,
        ROUND(AVG(total_sales), 2) AS avg_region_sales
    FROM rep_totals
    GROUP BY region
)
SELECT
    rt.rep_name,
    rt.region,
    rt.total_sales,
    rt.monthly_target,
    rb.avg_region_sales,
    ROUND(rt.total_sales - rt.monthly_target, 2) AS target_variance
FROM rep_totals rt
INNER JOIN regional_benchmarks rb ON rt.region = rb.region
ORDER BY rt.total_sales DESC;

-- 4. CTE-driven UPDATE: promote reps who met or exceeded their monthly target
WITH qualified_reps AS (
    SELECT r.rep_id
    FROM sales_reps r
    INNER JOIN sales_orders o ON r.rep_id = o.rep_id
    WHERE o.status = 'COMPLETED'
    GROUP BY r.rep_id, r.monthly_target
    HAVING SUM(o.amount) >= r.monthly_target
)
UPDATE sales_reps r
INNER JOIN qualified_reps q ON r.rep_id = q.rep_id
SET r.tier = 'TARGET_MET';

SELECT * FROM sales_reps ORDER BY rep_id;

-- 5. Persist CTE output into a summary table and refresh via Upsert
CREATE TABLE dept_performance_summary (
    region VARCHAR(20) PRIMARY KEY,
    active_reps INT NOT NULL,
    total_revenue DECIMAL(12, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO dept_performance_summary (region, active_reps, total_revenue)
SELECT region, active_reps, total_revenue
FROM (
    WITH completed_sales AS (
        SELECT rep_id, amount
        FROM sales_orders
        WHERE status = 'COMPLETED'
    )
    SELECT
        r.region,
        COUNT(DISTINCT r.rep_id) AS active_reps,
        COALESCE(SUM(cs.amount), 0.00) AS total_revenue
    FROM sales_reps r
    LEFT JOIN completed_sales cs ON r.rep_id = cs.rep_id
    GROUP BY r.region
) AS fresh
ON DUPLICATE KEY UPDATE
    active_reps = fresh.active_reps,
    total_revenue = fresh.total_revenue;

-- 6. CTE-driven DELETE: purge cancelled orders cleanly
WITH cancelled_orders AS (
    SELECT order_id
    FROM sales_orders
    WHERE status = 'CANCELLED'
)
DELETE o
FROM sales_orders o
INNER JOIN cancelled_orders c ON o.order_id = c.order_id;

-- 7. Verify final state
SELECT * FROM sales_orders ORDER BY order_id;
SELECT * FROM dept_performance_summary ORDER BY total_revenue DESC;
