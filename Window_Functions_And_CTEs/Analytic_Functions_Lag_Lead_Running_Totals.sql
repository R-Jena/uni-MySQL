-- Topic: Analytic Window Functions, Moving Averages, and Running Totals
-- Concepts: LAG, LEAD, FIRST_VALUE, LAST_VALUE, Window Frame Clause (ROWS BETWEEN),
--           Cumulative Running Totals, MoM Growth, ALTER, UPDATE, Upsert, DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_window_cte;
USE uni_mysql_window_cte;

DROP TABLE IF EXISTS monthly_growth_report;
DROP TABLE IF EXISTS monthly_revenue;

-- 1. Create monthly revenue ledger and seed 6 chronological periods
CREATE TABLE monthly_revenue (
    rev_month DATE PRIMARY KEY,
    gross_revenue DECIMAL(12, 2) NOT NULL,
    operating_cost DECIMAL(12, 2) NOT NULL,
    is_finalized BOOLEAN NOT NULL DEFAULT TRUE
) ENGINE=InnoDB;

INSERT INTO monthly_revenue (rev_month, gross_revenue, operating_cost, is_finalized) VALUES
    ('2026-06-01', 120000.00, 75000.00, TRUE),
    ('2026-07-01', 138000.00, 78000.00, TRUE),
    ('2026-08-01', 132000.00, 77000.00, TRUE),
    ('2026-09-01', 156000.00, 82000.00, TRUE),
    ('2026-10-01', 174000.00, 86000.00, TRUE),
    ('2026-11-01', 190000.00, 90000.00, FALSE);

-- 2. ALTER table to track month-over-month trend direction
ALTER TABLE monthly_revenue
    ADD COLUMN trend_flag ENUM('BASELINE', 'GROWTH', 'DIP') NOT NULL DEFAULT 'BASELINE';

-- 3. LAG and LEAD: month-over-month delta, percentage growth, and next-month lookahead
SELECT
    rev_month,
    gross_revenue,
    LAG(gross_revenue, 1) OVER (ORDER BY rev_month) AS prev_month_rev,
    LEAD(gross_revenue, 1) OVER (ORDER BY rev_month) AS next_month_rev,
    ROUND(gross_revenue - LAG(gross_revenue, 1) OVER (ORDER BY rev_month), 2) AS mom_delta,
    ROUND(
        ((gross_revenue - LAG(gross_revenue, 1) OVER (ORDER BY rev_month))
         / NULLIF(LAG(gross_revenue, 1) OVER (ORDER BY rev_month), 0)) * 100,
        2
    ) AS mom_growth_pct
FROM monthly_revenue
ORDER BY rev_month;

-- 4. Running totals, 3-month moving average, and FIRST_VALUE / LAST_VALUE with explicit frames
-- Note: LAST_VALUE requires UNBOUNDED FOLLOWING to evaluate across the full partition.
SELECT
    rev_month,
    gross_revenue,
    SUM(gross_revenue) OVER (
        ORDER BY rev_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS cumulative_revenue,
    ROUND(AVG(gross_revenue) OVER (
        ORDER BY rev_month
        ROWS BETWEEN 2 PRECEDING AND CURRENT ROW
    ), 2) AS moving_avg_3m,
    FIRST_VALUE(gross_revenue) OVER (ORDER BY rev_month) AS opening_month_rev,
    LAST_VALUE(gross_revenue) OVER (
        ORDER BY rev_month
        ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING
    ) AS latest_month_rev
FROM monthly_revenue
ORDER BY rev_month;

-- 5. Analytic CTE-driven UPDATE: classify each month as BASELINE, GROWTH, or DIP
WITH mom_calc AS (
    SELECT
        rev_month,
        gross_revenue,
        LAG(gross_revenue, 1) OVER (ORDER BY rev_month) AS prev_rev
    FROM monthly_revenue
)
UPDATE monthly_revenue mr
INNER JOIN mom_calc mc ON mr.rev_month = mc.rev_month
SET mr.trend_flag = CASE
    WHEN mc.prev_rev IS NULL THEN 'BASELINE'
    WHEN mc.gross_revenue >= mc.prev_rev THEN 'GROWTH'
    ELSE 'DIP'
END;

-- 6. Materialize finalized monthly metrics into a report table via Upsert
CREATE TABLE monthly_growth_report (
    rev_month DATE PRIMARY KEY,
    net_profit DECIMAL(12, 2) NOT NULL,
    cumulative_profit DECIMAL(12, 2) NOT NULL,
    trend_flag ENUM('BASELINE', 'GROWTH', 'DIP') NOT NULL
) ENGINE=InnoDB;

INSERT INTO monthly_growth_report (rev_month, net_profit, cumulative_profit, trend_flag)
SELECT rev_month, net_profit, cumulative_profit, trend_flag
FROM (
    SELECT
        rev_month,
        (gross_revenue - operating_cost) AS net_profit,
        SUM(gross_revenue - operating_cost) OVER (
            ORDER BY rev_month
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_profit,
        trend_flag
    FROM monthly_revenue
    WHERE is_finalized = TRUE
) AS computed
ON DUPLICATE KEY UPDATE
    net_profit = computed.net_profit,
    cumulative_profit = computed.cumulative_profit,
    trend_flag = computed.trend_flag;

-- 7. Remove unfinalized draft period cleanly via DELETE
DELETE FROM monthly_revenue
WHERE is_finalized = FALSE;

-- 8. Verify finalized ledger and growth report
SELECT * FROM monthly_revenue ORDER BY rev_month;
SELECT * FROM monthly_growth_report ORDER BY rev_month;
