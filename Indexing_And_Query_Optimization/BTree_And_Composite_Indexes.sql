-- Topic: B-Tree, Composite, Prefix, and Invisible Indexes
-- Concepts: Clustered vs Secondary B-Tree Indexes, Leftmost-Prefix Rule,
--           Descending Indexes, Prefix Indexing, INVISIBLE Indexes (MySQL 8.0+),
--           ALTER, UPDATE, Upsert, DELETE, ANALYZE TABLE, DROP INDEX

CREATE DATABASE IF NOT EXISTS uni_mysql_optimization;
USE uni_mysql_optimization;

DROP TABLE IF EXISTS employees;

-- 1. Create InnoDB table (PRIMARY KEY forms the clustered B-Tree index)
CREATE TABLE employees (
    emp_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    email VARCHAR(100) NOT NULL,
    department VARCHAR(30) NOT NULL,
    city VARCHAR(30) NOT NULL,
    salary DECIMAL(10, 2) NOT NULL,
    hire_date DATE NOT NULL
) ENGINE=InnoDB;

INSERT INTO employees (emp_id, full_name, email, department, city, salary, hire_date) VALUES
    (101, 'Aarav Kulkarni', 'aarav.kulkarni@voxion.dev', 'Engineering', 'Pune', 85000.00, '2024-06-15'),
    (102, 'Sneha Patil', 'sneha.patil@voxion.dev', 'Data', 'Mumbai', 94000.00, '2023-11-01'),
    (103, 'Rohan Deshmukh', 'rohan.deshmukh@voxion.dev', 'Engineering', 'Pune', 72000.00, '2025-02-10'),
    (104, 'Kavya Nair', 'kavya.nair@voxion.dev', 'Security', 'Bengaluru', 105000.00, '2023-08-20'),
    (105, 'Siddharth Verma', 'siddharth.verma@voxion.dev', 'Engineering', 'Mumbai', 79000.00, '2025-07-05'),
    (106, 'Meera Iyer', 'meera.iyer@voxion.dev', 'Support', 'Pune', 42000.00, '2026-01-12');

-- 2. ALTER table to add status column and create secondary B-Tree indexes
ALTER TABLE employees
    ADD COLUMN is_active BOOLEAN NOT NULL DEFAULT TRUE,
    ADD UNIQUE INDEX uq_emp_email (email);

-- Composite B-Tree index with descending trailing key (MySQL 8.0 native DESC index)
CREATE INDEX idx_emp_dept_city_sal
    ON employees (department, city, salary DESC);

-- Prefix index on leading 12 characters of full_name (saves index space on long strings)
CREATE INDEX idx_emp_name_prefix
    ON employees (full_name(12));

ANALYZE TABLE employees;

-- 3. Leftmost-Prefix Rule verification via EXPLAIN
-- Uses idx_emp_dept_city_sal (matches leading column: department)
EXPLAIN
SELECT emp_id, full_name, salary
FROM employees
WHERE department = 'Engineering' AND city = 'Pune'
ORDER BY salary DESC;

-- Cannot use idx_emp_dept_city_sal efficiently (skips leading column 'department')
EXPLAIN
SELECT emp_id, full_name, salary
FROM employees
WHERE city = 'Pune';

-- 4. Safe index testing using INVISIBLE / VISIBLE before dropping in production
ALTER TABLE employees
    ALTER INDEX idx_emp_name_prefix INVISIBLE;

SHOW INDEX FROM employees;

-- Optimizer ignores invisible index unless optimizer_switch use_invisible_indexes=on
EXPLAIN
SELECT emp_id, full_name
FROM employees
WHERE full_name LIKE 'Aarav%';

ALTER TABLE employees
    ALTER INDEX idx_emp_name_prefix VISIBLE;

-- 5. Indexed UPDATE, Upsert, and DELETE operations
UPDATE employees
SET salary = salary + 5000.00
WHERE department = 'Engineering' AND city = 'Pune';

INSERT INTO employees (emp_id, full_name, email, department, city, salary, hire_date, is_active) VALUES
    (103, 'Rohan Deshmukh', 'rohan.deshmukh@voxion.dev', 'Engineering', 'Pune', 80000.00, '2025-02-10', TRUE),
    (107, 'Omkar Joshi', 'omkar.joshi@voxion.dev', 'Data', 'Pune', 88000.00, '2026-06-01', TRUE) AS incoming
ON DUPLICATE KEY UPDATE
    salary = incoming.salary,
    is_active = incoming.is_active;

UPDATE employees SET is_active = FALSE WHERE emp_id = 106;
DELETE FROM employees WHERE is_active = FALSE;

-- 6. Drop unneeded prefix index and refresh optimizer statistics
DROP INDEX idx_emp_name_prefix ON employees;
ANALYZE TABLE employees;

SHOW INDEX FROM employees;
SELECT emp_id, full_name, department, city, salary FROM employees ORDER BY department, salary DESC;
