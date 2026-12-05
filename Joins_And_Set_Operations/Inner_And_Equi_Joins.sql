-- Topic: Inner, Equi, and Non-Equi Joins
-- Concepts: INNER JOIN, USING Clause, Multi-Table Join, Non-Equi Join,
--           ALTER, Join-Based UPDATE and DELETE, Roster Materialization

CREATE DATABASE IF NOT EXISTS uni_mysql_joins;
USE uni_mysql_joins;

DROP TABLE IF EXISTS active_project_roster;
DROP TABLE IF EXISTS projects;
DROP TABLE IF EXISTS employees;
DROP TABLE IF EXISTS departments;
DROP TABLE IF EXISTS salary_grades;

-- 1. Create normalized tables and seed 5-6 sample records each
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
    CONSTRAINT fk_emp_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE projects (
    project_id INT PRIMARY KEY,
    project_name VARCHAR(60) NOT NULL,
    dept_id INT NOT NULL,
    budget DECIMAL(12, 2) NOT NULL,
    CONSTRAINT fk_proj_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE salary_grades (
    grade_code CHAR(2) PRIMARY KEY,
    min_salary DECIMAL(10, 2) NOT NULL,
    max_salary DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO departments (dept_id, dept_name, location, is_active) VALUES
    (10, 'Engineering', 'Pune', TRUE),
    (20, 'Data Science', 'Mumbai', TRUE),
    (30, 'Security', 'Bengaluru', TRUE),
    (40, 'Operations', 'Pune', TRUE),
    (50, 'Legacy Support', 'Nagpur', FALSE);

INSERT INTO employees (emp_id, emp_name, dept_id, salary) VALUES
    (101, 'Aarav Kulkarni', 10, 78000.00),
    (102, 'Sneha Patil', 20, 92000.00),
    (103, 'Rohan Deshmukh', 10, 64000.00),
    (104, 'Kavya Nair', 30, 88000.00),
    (105, 'Siddharth Verma', 40, 46000.00),
    (106, 'Meera Iyer', 50, 35000.00);

INSERT INTO projects (project_id, project_name, dept_id, budget) VALUES
    (1, 'Core Payment Engine', 10, 450000.00),
    (2, 'Demand Forecasting', 20, 320000.00),
    (3, 'Zero-Trust Audit', 30, 280000.00),
    (4, 'Warehouse Automation', 40, 190000.00),
    (5, 'Decommission Tracker', 50, 50000.00);

INSERT INTO salary_grades (grade_code, min_salary, max_salary) VALUES
    ('G1', 25000.00, 40000.00),
    ('G2', 40000.01, 60000.00),
    ('G3', 60000.01, 80000.00),
    ('G4', 80000.01, 100000.00),
    ('G5', 100000.01, 150000.00);

-- 2. ALTER employees to add a bonus column
ALTER TABLE employees
    ADD COLUMN project_bonus DECIMAL(10, 2) NOT NULL DEFAULT 0.00 AFTER salary;

-- 3. Standard INNER JOIN (Equi-Join using ON)
SELECT e.emp_id, e.emp_name, d.dept_name, d.location, e.salary
FROM employees e
INNER JOIN departments d ON e.dept_id = d.dept_id
ORDER BY e.emp_id;

-- 4. INNER JOIN with USING (when both tables share identical column names)
SELECT emp_name, dept_name, project_name
FROM employees
INNER JOIN departments USING (dept_id)
INNER JOIN projects USING (dept_id)
WHERE departments.is_active = TRUE;

-- 5. Non-Equi Join: map each employee salary into a grade band using BETWEEN
SELECT e.emp_name, e.salary, sg.grade_code
FROM employees e
INNER JOIN salary_grades sg
    ON e.salary BETWEEN sg.min_salary AND sg.max_salary
ORDER BY e.salary DESC;

-- 6. Multi-table JOIN UPDATE: grant bonus to employees on high-budget active projects
UPDATE employees e
INNER JOIN departments d ON e.dept_id = d.dept_id
INNER JOIN projects p ON d.dept_id = p.dept_id
SET e.project_bonus = 5000.00
WHERE d.is_active = TRUE AND p.budget >= 250000.00;

-- 7. Join-based DELETE: remove projects tied to inactive departments
DELETE p
FROM projects p
INNER JOIN departments d ON p.dept_id = d.dept_id
WHERE d.is_active = FALSE;

-- 8. Persist joined output into a reporting table and upsert after a salary revision
CREATE TABLE active_project_roster (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    dept_name VARCHAR(40) NOT NULL,
    project_name VARCHAR(60) NOT NULL,
    total_comp DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO active_project_roster (emp_id, emp_name, dept_name, project_name, total_comp)
SELECT e.emp_id, e.emp_name, d.dept_name, p.project_name, e.salary + e.project_bonus
FROM employees e
INNER JOIN departments d ON e.dept_id = d.dept_id
INNER JOIN projects p ON d.dept_id = p.dept_id;

UPDATE employees
SET salary = salary + 4000.00
WHERE emp_id = 103;

INSERT INTO active_project_roster (emp_id, emp_name, dept_name, project_name, total_comp)
SELECT emp_id, emp_name, dept_name, project_name, total_comp
FROM (
    SELECT e.emp_id, e.emp_name, d.dept_name, p.project_name, e.salary + e.project_bonus AS total_comp
    FROM employees e
    INNER JOIN departments d ON e.dept_id = d.dept_id
    INNER JOIN projects p ON d.dept_id = p.dept_id
) AS latest
ON DUPLICATE KEY UPDATE
    dept_name = latest.dept_name,
    project_name = latest.project_name,
    total_comp = latest.total_comp;

-- 9. Verify final state
SELECT * FROM active_project_roster ORDER BY total_comp DESC;
SELECT * FROM projects;
