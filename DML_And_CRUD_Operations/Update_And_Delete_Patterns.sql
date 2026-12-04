-- Topic: Controlled Update and Delete Operations
-- Concepts: SELECT Preview Before Mutation, Conditional and Multi-Column UPDATE,
--           UPDATE with ORDER BY and LIMIT, Multi-Table JOIN UPDATE, Soft vs Hard DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_dml;
USE uni_mysql_dml;

DROP TABLE IF EXISTS salary_adjustments;
DROP TABLE IF EXISTS employees;

-- 1. Create tables and seed records
CREATE TABLE employees (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    department VARCHAR(30) NOT NULL,
    salary DECIMAL(10, 2) NOT NULL,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    deleted_at DATETIME NULL
) ENGINE=InnoDB;

CREATE TABLE salary_adjustments (
    emp_id INT PRIMARY KEY,
    new_department VARCHAR(30) NOT NULL,
    bonus_amount DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO employees (emp_id, emp_name, department, salary) VALUES
    (1, 'Karan Mehta', 'Sales', 40000.00),
    (2, 'Priya Sharma', 'Sales', 45000.00),
    (3, 'Amit Deshpande', 'Engineering', 75000.00),
    (4, 'Neha Kulkarni', 'Engineering', 82000.00),
    (5, 'Rahul Pawar', 'Support', 28000.00),
    (6, 'Pooja Rane', 'Support', 30000.00);

INSERT INTO salary_adjustments (emp_id, new_department, bonus_amount) VALUES
    (1, 'Enterprise Sales', 5000.00),
    (5, 'Technical Support', 4000.00);

-- 2. Best practice: preview target rows with SELECT before running UPDATE
SELECT * FROM employees WHERE department = 'Sales';

-- 3. Conditional UPDATE with arithmetic expression (10% hike for Sales)
UPDATE employees
SET salary = salary * 1.10
WHERE department = 'Sales';

-- 4. UPDATE with ORDER BY and LIMIT (flat raise for the 2 lowest-paid active employees)
UPDATE employees
SET salary = salary + 2500.00
WHERE is_active = TRUE
ORDER BY salary ASC
LIMIT 2;

-- 5. Multi-table UPDATE using INNER JOIN
UPDATE employees e
INNER JOIN salary_adjustments s ON e.emp_id = s.emp_id
SET e.department = s.new_department,
    e.salary = e.salary + s.bonus_amount;

SELECT * FROM employees;

-- 6. Soft DELETE pattern (preserves row for audit/history instead of removing it)
UPDATE employees
SET is_active = FALSE,
    deleted_at = CURRENT_TIMESTAMP
WHERE emp_id = 6;

SELECT * FROM employees WHERE is_active = TRUE;

-- 7. Hard DELETE: always verify matching rows with SELECT first
SELECT * FROM employees WHERE is_active = FALSE;

DELETE FROM employees
WHERE is_active = FALSE;

-- 8. Bounded DELETE using ORDER BY and LIMIT (useful for batched cleanup)
DELETE FROM salary_adjustments
ORDER BY emp_id ASC
LIMIT 1;

-- 9. Verify final state of both tables
SELECT * FROM employees;
SELECT * FROM salary_adjustments;
