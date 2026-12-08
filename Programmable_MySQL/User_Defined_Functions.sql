-- Topic: User-Defined Functions (UDFs) in Queries and DML
-- Concepts: CREATE FUNCTION, DETERMINISTIC, NO SQL, READS SQL DATA,
--           Inline Query Evaluation, ALTER, UPDATE, Upsert, DELETE, DROP FUNCTION

CREATE DATABASE IF NOT EXISTS uni_mysql_programmable;
USE uni_mysql_programmable;

DROP FUNCTION IF EXISTS fn_temp_annualize;
DROP FUNCTION IF EXISTS fn_dept_headcount;
DROP FUNCTION IF EXISTS fn_salary_band;
DROP FUNCTION IF EXISTS fn_calculate_tax;
DROP TABLE IF EXISTS payroll_ledger;
DROP TABLE IF EXISTS employees;

-- 1. Create tables and seed 6 employee records
CREATE TABLE employees (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    department VARCHAR(30) NOT NULL,
    monthly_salary DECIMAL(10, 2) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE
) ENGINE=InnoDB;

CREATE TABLE payroll_ledger (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    annual_gross DECIMAL(12, 2) NOT NULL,
    annual_tax DECIMAL(12, 2) NOT NULL,
    pay_band VARCHAR(15) NOT NULL
) ENGINE=InnoDB;

INSERT INTO employees (emp_id, emp_name, department, monthly_salary, is_active) VALUES
    (1, 'Aarav Kulkarni', 'Engineering', 75000.00, TRUE),
    (2, 'Sneha Patil', 'Data', 110000.00, TRUE),
    (3, 'Rohan Deshmukh', 'Engineering', 52000.00, TRUE),
    (4, 'Kavya Nair', 'Security', 135000.00, TRUE),
    (5, 'Siddharth Verma', 'Support', 34000.00, TRUE),
    (6, 'Meera Iyer', 'Support', 28000.00, FALSE);

-- 2. ALTER employees to persist derived salary band
ALTER TABLE employees
    ADD COLUMN pay_band VARCHAR(15) NOT NULL DEFAULT 'UNASSIGNED';

DELIMITER //

-- 3. Pure deterministic function (NO SQL): slab-based annual tax computation
CREATE FUNCTION fn_calculate_tax(p_annual_income DECIMAL(12, 2))
RETURNS DECIMAL(12, 2)
DETERMINISTIC
NO SQL
BEGIN
    DECLARE v_tax DECIMAL(12, 2) DEFAULT 0.00;

    IF p_annual_income <= 500000.00 THEN
        SET v_tax = 0.00;
    ELSEIF p_annual_income <= 1000000.00 THEN
        SET v_tax = (p_annual_income - 500000.00) * 0.10;
    ELSE
        SET v_tax = 50000.00 + (p_annual_income - 1000000.00) * 0.20;
    END IF;

    RETURN ROUND(v_tax, 2);
END //

-- 4. Pure deterministic function (NO SQL): categorize monthly pay band
CREATE FUNCTION fn_salary_band(p_monthly_salary DECIMAL(10, 2))
RETURNS VARCHAR(15)
DETERMINISTIC
NO SQL
BEGIN
    RETURN CASE
        WHEN p_monthly_salary >= 100000.00 THEN 'SENIOR'
        WHEN p_monthly_salary >= 60000.00  THEN 'MID_LEVEL'
        ELSE 'JUNIOR'
    END;
END //

-- 5. Function reading table data (READS SQL DATA): count active staff in a department
CREATE FUNCTION fn_dept_headcount(p_dept VARCHAR(30))
RETURNS INT
READS SQL DATA
BEGIN
    DECLARE v_count INT DEFAULT 0;

    SELECT COUNT(*) INTO v_count
    FROM employees
    WHERE department = p_dept AND is_active = TRUE;

    RETURN v_count;
END //

-- Temporary helper function to demonstrate DROP FUNCTION
CREATE FUNCTION fn_temp_annualize(p_monthly DECIMAL(10, 2))
RETURNS DECIMAL(12, 2)
DETERMINISTIC
NO SQL
BEGIN
    RETURN p_monthly * 12;
END //

DELIMITER ;

-- 6. Use UDFs directly in SELECT and WHERE clauses
SELECT
    emp_id,
    emp_name,
    department,
    fn_dept_headcount(department) AS active_dept_size,
    fn_temp_annualize(monthly_salary) AS annual_gross,
    fn_calculate_tax(monthly_salary * 12) AS annual_tax,
    fn_salary_band(monthly_salary) AS computed_band
FROM employees
WHERE is_active = TRUE
  AND fn_calculate_tax(monthly_salary * 12) > 0.00
ORDER BY annual_tax DESC;

-- 7. Use UDF inside UPDATE to backfill pay_band
UPDATE employees
SET pay_band = fn_salary_band(monthly_salary);

-- 8. Populate payroll_ledger using UDFs and refresh via Upsert after a raise
INSERT INTO payroll_ledger (emp_id, emp_name, annual_gross, annual_tax, pay_band)
SELECT
    emp_id,
    emp_name,
    monthly_salary * 12,
    fn_calculate_tax(monthly_salary * 12),
    pay_band
FROM employees
WHERE is_active = TRUE;

UPDATE employees
SET monthly_salary = monthly_salary + 10000.00,
    pay_band = fn_salary_band(monthly_salary + 10000.00)
WHERE emp_id = 3;

INSERT INTO payroll_ledger (emp_id, emp_name, annual_gross, annual_tax, pay_band)
SELECT emp_id, emp_name, annual_gross, annual_tax, pay_band
FROM (
    SELECT
        emp_id,
        emp_name,
        monthly_salary * 12 AS annual_gross,
        fn_calculate_tax(monthly_salary * 12) AS annual_tax,
        pay_band
    FROM employees
    WHERE is_active = TRUE
) AS revised
ON DUPLICATE KEY UPDATE
    annual_gross = revised.annual_gross,
    annual_tax = revised.annual_tax,
    pay_band = revised.pay_band;

-- 9. DELETE inactive employee and drop temporary function
DELETE FROM employees WHERE is_active = FALSE;
DROP FUNCTION IF EXISTS fn_temp_annualize;

-- 10. Inspect UDF metadata and final ledger
SELECT ROUTINE_NAME, ROUTINE_TYPE, DATA_TYPE, IS_DETERMINISTIC, SQL_DATA_ACCESS
FROM INFORMATION_SCHEMA.ROUTINES
WHERE ROUTINE_SCHEMA = 'uni_mysql_programmable'
  AND ROUTINE_TYPE = 'FUNCTION';

SELECT * FROM payroll_ledger ORDER BY annual_gross DESC;
