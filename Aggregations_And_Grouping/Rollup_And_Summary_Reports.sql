-- Topic: Hierarchical Summaries with WITH ROLLUP and Report Maintenance
-- Concepts: WITH ROLLUP, GROUPING(), Subtotal and Grand Total Labeling,
--           ALTER, UPDATE, Report Persistence, TRUNCATE and Reload, DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_aggregations;
USE uni_mysql_aggregations;

DROP TABLE IF EXISTS expense_rollup_report;
DROP TABLE IF EXISTS department_expenses;

-- 1. Create table and insert 6 sample expense records
CREATE TABLE department_expenses (
    expense_id INT PRIMARY KEY,
    department VARCHAR(30) NOT NULL,
    expense_type VARCHAR(30) NOT NULL,
    quarter_code CHAR(2) NOT NULL,
    amount DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO department_expenses (expense_id, department, expense_type, quarter_code, amount) VALUES
    (1, 'Engineering', 'Cloud', 'Q1', 45000.00),
    (2, 'Engineering', 'Hardware', 'Q1', 60000.00),
    (3, 'Engineering', 'Cloud', 'Q2', 52000.00),
    (4, 'Operations', 'Logistics', 'Q1', 28000.00),
    (5, 'Operations', 'Utilities', 'Q2', 19500.00),
    (6, 'Research', 'Hardware', 'Q2', 41000.00);

-- 2. ALTER schema to add approval flag and UPDATE one record to unapproved
ALTER TABLE department_expenses
    ADD COLUMN is_approved BOOLEAN NOT NULL DEFAULT TRUE AFTER amount;

UPDATE department_expenses
SET is_approved = FALSE
WHERE expense_id = 5;

-- 3. Basic WITH ROLLUP (produces NULL in rolled-up subtotal and grand total rows)
SELECT
    department,
    expense_type,
    SUM(amount) AS total_spend
FROM department_expenses
WHERE is_approved = TRUE
GROUP BY department, expense_type WITH ROLLUP;

-- 4. Clean summary report using GROUPING() to distinguish super-aggregates from real NULLs
SELECT
    IF(GROUPING(department), 'ALL DEPARTMENTS', department) AS department_label,
    IF(GROUPING(expense_type), 'DEPARTMENT SUBTOTAL', expense_type) AS category_label,
    COUNT(*) AS line_items,
    SUM(amount) AS total_spend
FROM department_expenses
WHERE is_approved = TRUE
GROUP BY department, expense_type WITH ROLLUP;

-- 5. Create persistent report table and load rollup output
CREATE TABLE expense_rollup_report (
    report_id INT AUTO_INCREMENT PRIMARY KEY,
    department_label VARCHAR(40) NOT NULL,
    category_label VARCHAR(40) NOT NULL,
    row_level ENUM('DETAIL', 'SUBTOTAL', 'GRAND_TOTAL') NOT NULL,
    total_spend DECIMAL(12, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO expense_rollup_report (department_label, category_label, row_level, total_spend)
SELECT
    IF(GROUPING(department), 'ALL DEPARTMENTS', department),
    IF(GROUPING(expense_type), IF(GROUPING(department), 'GRAND TOTAL', 'SUBTOTAL'), expense_type),
    CASE
        WHEN GROUPING(department) = 1 AND GROUPING(expense_type) = 1 THEN 'GRAND_TOTAL'
        WHEN GROUPING(expense_type) = 1 THEN 'SUBTOTAL'
        ELSE 'DETAIL'
    END,
    SUM(amount)
FROM department_expenses
WHERE is_approved = TRUE
GROUP BY department, expense_type WITH ROLLUP;

SELECT * FROM expense_rollup_report;

-- 6. Remove unapproved draft records from source, then TRUNCATE and refresh report
DELETE FROM department_expenses
WHERE is_approved = FALSE;

UPDATE department_expenses
SET amount = amount + 5000.00
WHERE department = 'Research' AND expense_type = 'Hardware';

TRUNCATE TABLE expense_rollup_report;

INSERT INTO expense_rollup_report (department_label, category_label, row_level, total_spend)
SELECT
    IF(GROUPING(department), 'ALL DEPARTMENTS', department),
    IF(GROUPING(expense_type), IF(GROUPING(department), 'GRAND TOTAL', 'SUBTOTAL'), expense_type),
    CASE
        WHEN GROUPING(department) = 1 AND GROUPING(expense_type) = 1 THEN 'GRAND_TOTAL'
        WHEN GROUPING(expense_type) = 1 THEN 'SUBTOTAL'
        ELSE 'DETAIL'
    END,
    SUM(amount)
FROM department_expenses
GROUP BY department, expense_type WITH ROLLUP;

-- 7. Final report verification
SELECT * FROM expense_rollup_report;
