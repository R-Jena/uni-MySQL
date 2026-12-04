-- Topic: Data Retrieval and Logical Filtering
-- Concepts: SELECT, Column Aliases, Arithmetic Expressions, WHERE,
--           AND, OR, NOT, Operator Precedence, BETWEEN, IN, NOT IN

CREATE DATABASE IF NOT EXISTS uni_mysql_querying;
USE uni_mysql_querying;

DROP TABLE IF EXISTS employees;

-- 1. Create table and insert sample records
CREATE TABLE employees (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    department VARCHAR(30) NOT NULL,
    city VARCHAR(30) NOT NULL,
    salary DECIMAL(10, 2) NOT NULL,
    experience_yrs TINYINT NOT NULL
) ENGINE=InnoDB;

INSERT INTO employees (emp_id, emp_name, department, city, salary, experience_yrs) VALUES
    (101, 'Aarav Kulkarni', 'Engineering', 'Pune', 72000.00, 3),
    (102, 'Sneha Patil', 'Data', 'Mumbai', 85000.00, 5),
    (103, 'Rohan Deshmukh', 'Sales', 'Pune', 42000.00, 2),
    (104, 'Kavya Nair', 'Engineering', 'Bengaluru', 95000.00, 6),
    (105, 'Siddharth Verma', 'Support', 'Nagpur', 34000.00, 1),
    (106, 'Meera Iyer', 'Data', 'Pune', 68000.00, 4);

-- 2. Column projection, aliases, and computed arithmetic expressions
SELECT
    emp_name AS employee,
    department,
    salary AS monthly_salary,
    salary * 12 AS annual_ctc
FROM employees;

-- 3. Basic comparison filtering
SELECT emp_name, department, salary
FROM employees
WHERE salary >= 70000.00;

-- 4. Logical AND, OR, and parentheses for explicit operator precedence
-- Parentheses ensure AND binds as intended over OR
SELECT emp_name, department, city, salary
FROM employees
WHERE (department = 'Engineering' OR department = 'Data')
  AND city = 'Pune';

-- 5. Logical NOT
SELECT emp_name, department, city
FROM employees
WHERE NOT department = 'Support';

-- 6. Range filtering with BETWEEN (inclusive of both boundary values)
SELECT emp_name, salary, experience_yrs
FROM employees
WHERE salary BETWEEN 40000.00 AND 85000.00;

-- 7. Membership testing with IN and NOT IN
SELECT emp_name, city, salary
FROM employees
WHERE city IN ('Pune', 'Mumbai');

SELECT emp_name, department, salary
FROM employees
WHERE department NOT IN ('Sales', 'Support');
