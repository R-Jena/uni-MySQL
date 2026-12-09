-- Topic: Electricity Billing System — Operational Views, Analytics, and KPI Pipeline
-- Concepts: Multi-Table Views, WITH ROLLUP, CTEs, Window Functions (DENSE_RANK, LAG),
--           Collection Efficiency, Materialized KPI Table with Upsert, ALTER, EXPLAIN

USE uni_mysql_electricity_billing;

DROP VIEW IF EXISTS vw_temp_overdue_watchlist;
DROP VIEW IF EXISTS vw_city_revenue_summary;
DROP VIEW IF EXISTS vw_consumer_billing_ledger;
DROP TABLE IF EXISTS monthly_billing_kpi;

-- 1. Operational Ledger View: full consumer billing and balance breakdown
CREATE OR REPLACE VIEW vw_consumer_billing_ledger AS
SELECT
    b.bill_id,
    c.consumer_id,
    c.full_name,
    c.city,
    tp.category AS tariff_category,
    b.billing_month,
    b.units_billed,
    b.total_amount,
    COALESCE(SUM(p.paid_amount), 0.00) AS total_paid,
    ROUND(b.total_amount - COALESCE(SUM(p.paid_amount), 0.00), 2) AS balance_due,
    b.due_date,
    b.bill_status
FROM bills b
INNER JOIN consumers c ON b.consumer_id = c.consumer_id
INNER JOIN tariff_plans tp ON c.tariff_id = tp.tariff_id
LEFT JOIN payments p ON b.bill_id = p.bill_id
GROUP BY
    b.bill_id, c.consumer_id, c.full_name, c.city, tp.category,
    b.billing_month, b.units_billed, b.total_amount, b.due_date, b.bill_status;

-- 2. City & Category Revenue Summary View
CREATE OR REPLACE VIEW vw_city_revenue_summary AS
SELECT
    city,
    tariff_category,
    COUNT(bill_id) AS bills_issued,
    SUM(units_billed) AS total_kwh,
    SUM(total_amount) AS total_billed,
    SUM(total_paid) AS total_collected,
    SUM(balance_due) AS total_outstanding
FROM vw_consumer_billing_ledger
GROUP BY city, tariff_category;

SELECT * FROM vw_consumer_billing_ledger ORDER BY bill_id;

-- 3. Hierarchical Revenue Report with Subtotals and Grand Total (WITH ROLLUP)
SELECT
    IF(GROUPING(city), 'ALL CITIES', city) AS city_label,
    IF(GROUPING(tariff_category), IF(GROUPING(city), 'GRAND TOTAL', 'CITY SUBTOTAL'), tariff_category) AS category_label,
    SUM(units_billed) AS total_kwh,
    SUM(total_amount) AS billed_revenue,
    SUM(total_paid) AS collected_revenue,
    SUM(balance_due) AS outstanding_dues
FROM vw_consumer_billing_ledger
GROUP BY city, tariff_category WITH ROLLUP;

-- 4. Window Function Analysis: top electricity consumers per tariff category
WITH consumer_usage AS (
    SELECT
        consumer_id,
        full_name,
        tariff_category,
        SUM(units_billed) AS total_kwh,
        SUM(total_amount) AS total_billed
    FROM vw_consumer_billing_ledger
    GROUP BY consumer_id, full_name, tariff_category
)
SELECT
    tariff_category,
    full_name,
    total_kwh,
    total_billed,
    DENSE_RANK() OVER (PARTITION BY tariff_category ORDER BY total_kwh DESC) AS category_usage_rank
FROM consumer_usage
ORDER BY tariff_category, category_usage_rank;

-- 5. Month-over-Month (MoM) consumption delta using LAG()
SELECT
    consumer_id,
    full_name,
    billing_month,
    units_billed,
    LAG(units_billed, 1) OVER (PARTITION BY consumer_id ORDER BY billing_month) AS prev_month_kwh,
    units_billed - LAG(units_billed, 1) OVER (PARTITION BY consumer_id ORDER BY billing_month) AS kwh_delta
FROM vw_consumer_billing_ledger
ORDER BY consumer_id, billing_month;

-- 6. Defaulter & Overdue Watchlist (temporary view + index plan verification)
CREATE VIEW vw_temp_overdue_watchlist AS
SELECT bill_id, full_name, city, billing_month, total_amount, total_paid, balance_due, due_date
FROM vw_consumer_billing_ledger
WHERE bill_status = 'OVERDUE';

SELECT * FROM vw_temp_overdue_watchlist ORDER BY balance_due DESC;

EXPLAIN
SELECT bill_id, consumer_id, total_amount, due_date
FROM bills
WHERE bill_status = 'OVERDUE' AND due_date < '2026-12-09';

DROP VIEW IF EXISTS vw_temp_overdue_watchlist;

-- 7. Materialize Monthly Billing KPI Table with ALTER, Upsert, and Collection Efficiency %
CREATE TABLE monthly_billing_kpi (
    billing_month CHAR(7) PRIMARY KEY,
    bills_count INT NOT NULL,
    total_kwh INT NOT NULL,
    total_billed DECIMAL(12, 2) NOT NULL,
    total_collected DECIMAL(12, 2) NOT NULL,
    collection_pct DECIMAL(5, 2) NOT NULL
) ENGINE=InnoDB;

ALTER TABLE monthly_billing_kpi
    ADD COLUMN health_status ENUM('STRONG', 'MODERATE', 'CRITICAL') NOT NULL DEFAULT 'MODERATE';

INSERT INTO monthly_billing_kpi (
    billing_month, bills_count, total_kwh, total_billed, total_collected, collection_pct, health_status
)
SELECT
    billing_month,
    bills_count,
    total_kwh,
    total_billed,
    total_collected,
    collection_pct,
    CASE
        WHEN collection_pct >= 75.00 THEN 'STRONG'
        WHEN collection_pct >= 40.00 THEN 'MODERATE'
        ELSE 'CRITICAL'
    END
FROM (
    SELECT
        billing_month,
        COUNT(*) AS bills_count,
        SUM(units_billed) AS total_kwh,
        SUM(total_amount) AS total_billed,
        SUM(total_paid) AS total_collected,
        ROUND((SUM(total_paid) / NULLIF(SUM(total_amount), 0)) * 100, 2) AS collection_pct
    FROM vw_consumer_billing_ledger
    GROUP BY billing_month
) AS agg
ON DUPLICATE KEY UPDATE
    bills_count = agg.bills_count,
    total_kwh = agg.total_kwh,
    total_billed = agg.total_billed,
    total_collected = agg.total_collected,
    collection_pct = agg.collection_pct;

-- 8. Final KPI verification
SELECT * FROM monthly_billing_kpi ORDER BY billing_month;
SELECT * FROM vw_city_revenue_summary ORDER BY total_billed DESC;
