-- Topic: Scalar, Multi-Row, and Derived-Table Subqueries
-- Concepts: Scalar Subquery, IN, NOT IN, ANY, ALL, Derived Tables,
--           ALTER, Subquery UPDATE and DELETE, Summary Upsert, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_subqueries_views;
USE uni_mysql_subqueries_views;

DROP TABLE IF EXISTS bonus_payouts;
DROP TABLE IF EXISTS employees;
DROP TABLE IF EXISTS departments;

-- 1. Create normalized tables and seed 5-6 sample records
CREATE TABLE departments (
    dept_id INT PRIMARY KEY,
    dept_name VARCHAR(40) NOT NULL UNIQUE,
    location VARCHAR(30) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE
) ENGINE=InnoDB;

CREATE TABLE employees (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    dept_id INT NOT NULL,
    salary DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_sq_emp_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

INSERT INTO departments (dept_id, dept_name, location, is_active) VALUES
    (10, 'Engineering', 'Pune', TRUE),
    (20, 'Data Science', 'Mumbai', TRUE),
    (30, 'Security', 'Bengaluru', TRUE),
    (40, 'Operations', 'Pune', TRUE),
    (50, 'Legacy Ops', 'Nagpur', FALSE);

INSERT INTO employees (emp_id, emp_name, dept_id, salary) VALUES
    (101, 'Aarav Kulkarni', 10, 78000.00),
    (102, 'Sneha Patil', 20, 94000.00),
    (103, 'Rohan Deshmukh', 10, 62000.00),
    (104, 'Kavya Nair', 30, 88000.00),
    (105, 'Siddharth Verma', 40, 46000.00),
    (106, 'Meera Iyer', 50, 38000.00);

-- 2. ALTER employees to track compensation tiers
ALTER TABLE employees
    ADD COLUMN pay_band ENUM('STANDARD', 'ABOVE_AVG') NOT NULL DEFAULT 'STANDARD';

-- 3. Scalar subquery in WHERE and SELECT: employees earning above company average
SELECT
    emp_name,
    salary,
    ROUND(salary - (SELECT AVG(salary) FROM employees), 2) AS diff_from_avg
FROM employees
WHERE salary > (SELECT AVG(salary) FROM employees)
ORDER BY salary DESC;

-- 4. Multi-row subquery with IN and NOT IN
SELECT emp_name, salary
FROM employees
WHERE dept_id IN (
    SELECT dept_id
    FROM departments
    WHERE location = 'Pune' AND is_active = TRUE
);

SELECT dept_name, location
FROM departments
WHERE dept_id NOT IN (
    SELECT DISTINCT dept_id
    FROM employees
    WHERE salary >= 80000.00
);

-- 5. Multi-row comparison using ANY and ALL
-- Employees earning more than ANY employee in Engineering (greater than Engineering minimum)
SELECT emp_name, dept_id, salary
FROM employees
WHERE dept_id <> 10
  AND salary > ANY (SELECT salary FROM employees WHERE dept_id = 10);

-- Employees earning more than ALL employees in Engineering (greater than Engineering maximum)
SELECT emp_name, dept_id, salary
FROM employees
WHERE dept_id <> 10
  AND salary > ALL (SELECT salary FROM employees WHERE dept_id = 10);

-- 6. Derived table (subquery in FROM): compare employee salary against department average
SELECT
    e.emp_name,
    e.salary,
    dept_stats.avg_dept_salary
FROM employees e
INNER JOIN (
    SELECT dept_id, ROUND(AVG(salary), 2) AS avg_dept_salary
    FROM employees
    GROUP BY dept_id
) AS dept_stats ON e.dept_id = dept_stats.dept_id
WHERE e.salary >= dept_stats.avg_dept_salary;

-- 7. Subquery-driven UPDATE (wrapped in derived table to satisfy MySQL same-table rule)
UPDATE employees
SET pay_band = 'ABOVE_AVG'
WHERE salary > (
    SELECT avg_sal
    FROM (SELECT AVG(salary) AS avg_sal FROM employees) AS company_avg
);

-- 8. Persist bonus payouts from subquery and merge updated values via Upsert
CREATE TABLE bonus_payouts (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    bonus_amount DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO bonus_payouts (emp_id, emp_name, bonus_amount)
SELECT emp_id, emp_name, ROUND(salary * 0.10, 2)
FROM employees
WHERE pay_band = 'ABOVE_AVG';

-- Apply a 5% raise to Pune employees and refresh bonus_payouts via ON DUPLICATE KEY UPDATE
UPDATE employees
SET salary = ROUND(salary * 1.05, 2)
WHERE dept_id IN (SELECT dept_id FROM departments WHERE location = 'Pune');

INSERT INTO bonus_payouts (emp_id, emp_name, bonus_amount)
SELECT emp_id, emp_name, bonus_amount
FROM (
    SELECT emp_id, emp_name, ROUND(salary * 0.10, 2) AS bonus_amount
    FROM employees
    WHERE pay_band = 'ABOVE_AVG'
) AS revised
ON DUPLICATE KEY UPDATE
    bonus_amount = revised.bonus_amount;

-- 9. Subquery-based DELETE: remove employees assigned to inactive departments
DELETE FROM employees
WHERE dept_id IN (
    SELECT dept_id FROM departments WHERE is_active = FALSE
);

SELECT * FROM employees ORDER BY emp_id;
SELECT * FROM bonus_payouts ORDER BY bonus_amount DESC;
