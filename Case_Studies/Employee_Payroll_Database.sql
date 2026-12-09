-- Topic: Employee Payroll and Attendance Settlement Case Study
-- Concepts: Generated Columns, Multi-Table Joins, Window Ranking (DENSE_RANK),
--           WITH ROLLUP Department Totals, ALTER, Join UPDATE, Payroll Upsert, DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_case_payroll;
USE uni_mysql_case_payroll;

DROP VIEW IF EXISTS vw_payroll_register;
DROP TABLE IF EXISTS payroll_slips;
DROP TABLE IF EXISTS attendance_summary;
DROP TABLE IF EXISTS employees;
DROP TABLE IF EXISTS departments;

-- 1. Create normalized payroll schema
CREATE TABLE departments (
    dept_id INT PRIMARY KEY,
    dept_name VARCHAR(40) NOT NULL UNIQUE,
    cost_center VARCHAR(15) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE employees (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    dept_id INT NOT NULL,
    basic_salary DECIMAL(10, 2) NOT NULL,
    hra_pct DECIMAL(4, 2) NOT NULL DEFAULT 20.00,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    CONSTRAINT fk_pr_emp_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE attendance_summary (
    emp_id INT NOT NULL,
    pay_month CHAR(7) NOT NULL,
    days_worked TINYINT NOT NULL,
    overtime_hours DECIMAL(4, 1) NOT NULL DEFAULT 0.0,
    PRIMARY KEY (emp_id, pay_month),
    CONSTRAINT chk_days_range CHECK (days_worked BETWEEN 0 AND 31),
    CONSTRAINT fk_att_emp
        FOREIGN KEY (emp_id) REFERENCES employees(emp_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- Payroll slips with STORED generated net_salary column
CREATE TABLE payroll_slips (
    emp_id INT NOT NULL,
    pay_month CHAR(7) NOT NULL,
    gross_earnings DECIMAL(12, 2) NOT NULL,
    overtime_pay DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    tax_deduction DECIMAL(10, 2) NOT NULL,
    net_salary DECIMAL(12, 2)
        GENERATED ALWAYS AS (ROUND(gross_earnings + overtime_pay - tax_deduction, 2)) STORED,
    PRIMARY KEY (emp_id, pay_month),
    CONSTRAINT fk_slip_emp
        FOREIGN KEY (emp_id) REFERENCES employees(emp_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 2. Seed 5-6 sample records per table
INSERT INTO departments VALUES
    (10, 'Engineering', 'CC-ENG'),
    (20, 'Data Science', 'CC-DAT'),
    (30, 'Security', 'CC-SEC'),
    (40, 'Operations', 'CC-OPS'),
    (50, 'Support', 'CC-SUP');

INSERT INTO employees VALUES
    (101, 'Aarav Kulkarni', 10, 65000.00, 20.00, TRUE),
    (102, 'Sneha Patil', 20, 78000.00, 20.00, TRUE),
    (103, 'Rohan Deshmukh', 10, 54000.00, 20.00, TRUE),
    (104, 'Kavya Nair', 30, 82000.00, 25.00, TRUE),
    (105, 'Siddharth Verma', 40, 42000.00, 15.00, TRUE),
    (106, 'Meera Iyer', 50, 32000.00, 15.00, FALSE);

INSERT INTO attendance_summary VALUES
    (101, '2026-11', 22, 6.0),
    (102, '2026-11', 21, 4.0),
    (103, '2026-11', 20, 8.5),
    (104, '2026-11', 22, 2.0),
    (105, '2026-11', 19, 0.0),
    (106, '2026-11', 0, 0.0);

-- 3. ALTER employees to add tax_slab_pct and populate via UPDATE
ALTER TABLE employees
    ADD COLUMN tax_slab_pct DECIMAL(4, 2) NOT NULL DEFAULT 10.00 AFTER hra_pct;

UPDATE employees
SET tax_slab_pct = CASE
    WHEN basic_salary >= 75000.00 THEN 15.00
    WHEN basic_salary >= 50000.00 THEN 10.00
    ELSE 5.00
END;

-- 4. Generate November 2026 payroll slips via INSERT ... SELECT + Upsert
INSERT INTO payroll_slips (emp_id, pay_month, gross_earnings, overtime_pay, tax_deduction)
SELECT
    e.emp_id,
    a.pay_month,
    ROUND((e.basic_salary * (1 + e.hra_pct / 100)) * (a.days_worked / 22), 2) AS gross_earnings,
    ROUND(a.overtime_hours * 450.00, 2) AS overtime_pay,
    ROUND(((e.basic_salary * (1 + e.hra_pct / 100)) * (a.days_worked / 22)) * (e.tax_slab_pct / 100), 2) AS tax_deduction
FROM employees e
INNER JOIN attendance_summary a ON e.emp_id = a.emp_id
WHERE e.is_active = TRUE;

-- Revise overtime for emp 103 and merge updated payroll slip via ON DUPLICATE KEY UPDATE
UPDATE attendance_summary
SET overtime_hours = 12.0
WHERE emp_id = 103 AND pay_month = '2026-11';

INSERT INTO payroll_slips (emp_id, pay_month, gross_earnings, overtime_pay, tax_deduction)
SELECT emp_id, pay_month, gross_earnings, overtime_pay, tax_deduction
FROM (
    SELECT
        e.emp_id,
        a.pay_month,
        ROUND((e.basic_salary * (1 + e.hra_pct / 100)) * (a.days_worked / 22), 2) AS gross_earnings,
        ROUND(a.overtime_hours * 450.00, 2) AS overtime_pay,
        ROUND(((e.basic_salary * (1 + e.hra_pct / 100)) * (a.days_worked / 22)) * (e.tax_slab_pct / 100), 2) AS tax_deduction
    FROM employees e
    INNER JOIN attendance_summary a ON e.emp_id = a.emp_id
    WHERE e.emp_id = 103 AND a.pay_month = '2026-11'
) AS revised
ON DUPLICATE KEY UPDATE
    gross_earnings = revised.gross_earnings,
    overtime_pay = revised.overtime_pay,
    tax_deduction = revised.tax_deduction;

-- 5. Delete zero-attendance inactive record cleanly
DELETE FROM attendance_summary
WHERE days_worked = 0;

-- 6. Create payroll register view with window ranking
CREATE OR REPLACE VIEW vw_payroll_register AS
SELECT
    d.dept_name,
    e.emp_id,
    e.emp_name,
    ps.pay_month,
    ps.gross_earnings,
    ps.overtime_pay,
    ps.tax_deduction,
    ps.net_salary,
    DENSE_RANK() OVER (PARTITION BY d.dept_name ORDER BY ps.net_salary DESC) AS dept_pay_rank
FROM payroll_slips ps
INNER JOIN employees e ON ps.emp_id = e.emp_id
INNER JOIN departments d ON e.dept_id = d.dept_id;

SELECT * FROM vw_payroll_register ORDER BY dept_name, dept_pay_rank;

-- 7. Department payroll cost summary with grand total via WITH ROLLUP
SELECT
    IF(GROUPING(d.dept_name), 'COMPANY TOTAL', d.dept_name) AS department,
    COUNT(ps.emp_id) AS paid_employees,
    SUM(ps.gross_earnings) AS total_gross,
    SUM(ps.tax_deduction) AS total_tax,
    SUM(ps.net_salary) AS total_net_payout
FROM payroll_slips ps
INNER JOIN employees e ON ps.emp_id = e.emp_id
INNER JOIN departments d ON e.dept_id = d.dept_id
GROUP BY d.dept_name WITH ROLLUP;
