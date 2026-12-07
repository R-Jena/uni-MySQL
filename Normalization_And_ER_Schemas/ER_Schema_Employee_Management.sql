-- Topic: ER-to-Relational Mapping — Employee Management System
-- Concepts: Recursive 1:N Supervision, Circular 1:1 Department Manager FK,
--           Multivalued Locations, M:N Works_On, Weak Entity Dependents,
--           ALTER, Join UPDATE, Upsert, Cascade and Set-Null DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_er_employee;
USE uni_mysql_er_employee;

-- Temporarily disable FK checks during drop sequence due to circular FK between departments and employees
SET FOREIGN_KEY_CHECKS = 0;
DROP TABLE IF EXISTS dependents;
DROP TABLE IF EXISTS works_on;
DROP TABLE IF EXISTS projects;
DROP TABLE IF EXISTS department_locations;
DROP TABLE IF EXISTS employees;
DROP TABLE IF EXISTS departments;
SET FOREIGN_KEY_CHECKS = 1;

-- 1. Core Entity: departments (manager_id FK added via ALTER after employees exists)
CREATE TABLE departments (
    dept_id INT PRIMARY KEY,
    dept_name VARCHAR(40) NOT NULL UNIQUE,
    manager_id INT NULL
) ENGINE=InnoDB;

-- 2. Multivalued Attribute: department_locations
CREATE TABLE department_locations (
    dept_id INT NOT NULL,
    location VARCHAR(40) NOT NULL,
    PRIMARY KEY (dept_id, location),
    CONSTRAINT fk_dloc_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 3. Core Entity with Recursive Supervision FK: employees
CREATE TABLE employees (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    salary DECIMAL(10, 2) NOT NULL,
    dept_id INT NOT NULL,
    supervisor_id INT NULL,
    CONSTRAINT fk_emp_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE,
    CONSTRAINT fk_emp_supervisor
        FOREIGN KEY (supervisor_id) REFERENCES employees(emp_id)
        ON DELETE SET NULL
) ENGINE=InnoDB;

-- 4. Strong Entity: projects
CREATE TABLE projects (
    proj_id INT PRIMARY KEY,
    proj_name VARCHAR(60) NOT NULL,
    location VARCHAR(40) NOT NULL,
    dept_id INT NOT NULL,
    CONSTRAINT fk_proj_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 5. M:N Relationship with Attribute: works_on
CREATE TABLE works_on (
    emp_id INT NOT NULL,
    proj_id INT NOT NULL,
    weekly_hours DECIMAL(4, 1) NOT NULL,
    PRIMARY KEY (emp_id, proj_id),
    CONSTRAINT fk_wo_emp
        FOREIGN KEY (emp_id) REFERENCES employees(emp_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_wo_proj
        FOREIGN KEY (proj_id) REFERENCES projects(proj_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 6. Weak Entity: dependents (owner emp_id + partial key dependent_name)
CREATE TABLE dependents (
    emp_id INT NOT NULL,
    dependent_name VARCHAR(50) NOT NULL,
    relationship VARCHAR(20) NOT NULL,
    dob DATE NOT NULL,
    PRIMARY KEY (emp_id, dependent_name),
    CONSTRAINT fk_dep_emp
        FOREIGN KEY (emp_id) REFERENCES employees(emp_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 7. Seed 5-6 records per table, then wire circular 1:1 manager FK via ALTER
INSERT INTO departments (dept_id, dept_name, manager_id) VALUES
    (1, 'Systems Engineering', NULL),
    (2, 'Data Science', NULL),
    (3, 'Platform Security', NULL),
    (4, 'Operations', NULL),
    (5, 'Research', NULL);

INSERT INTO employees (emp_id, emp_name, salary, dept_id, supervisor_id) VALUES
    (101, 'Rajesh Nair', 135000.00, 1, NULL),
    (102, 'Priya Sharma', 118000.00, 2, 101),
    (103, 'Aarav Kulkarni', 86000.00, 1, 101),
    (104, 'Sneha Patil', 92000.00, 2, 102),
    (105, 'Rohan Deshmukh', 98000.00, 3, 101),
    (106, 'Kavya Iyer', 74000.00, 4, 105);

ALTER TABLE departments
    ADD CONSTRAINT fk_dept_manager
        FOREIGN KEY (manager_id) REFERENCES employees(emp_id)
        ON DELETE SET NULL;

UPDATE departments SET manager_id = 101 WHERE dept_id = 1;
UPDATE departments SET manager_id = 102 WHERE dept_id = 2;
UPDATE departments SET manager_id = 105 WHERE dept_id = 3;
UPDATE departments SET manager_id = 106 WHERE dept_id = 4;

INSERT INTO department_locations VALUES
    (1, 'Pune'),
    (1, 'Bengaluru'),
    (2, 'Mumbai'),
    (3, 'Pune'),
    (4, 'Nagpur'),
    (5, 'Pune');

INSERT INTO projects VALUES
    (201, 'Zero-Copy Engine', 'Pune', 1),
    (202, 'ML Pipeline', 'Mumbai', 2),
    (203, 'IAM Hardening', 'Pune', 3),
    (204, 'Fleet Telemetry', 'Nagpur', 4),
    (205, 'Compiler Research', 'Pune', 5);

INSERT INTO works_on VALUES
    (101, 201, 15.0),
    (103, 201, 30.0),
    (102, 202, 20.0),
    (104, 202, 28.0),
    (105, 203, 25.0),
    (106, 204, 22.0);

INSERT INTO dependents VALUES
    (101, 'Meera Nair', 'Spouse', '1986-04-12'),
    (101, 'Anay Nair', 'Son', '2015-09-21'),
    (102, 'Karan Sharma', 'Spouse', '1989-11-05'),
    (104, 'Sunita Patil', 'Mother', '1965-03-17'),
    (105, 'Neha Deshmukh', 'Spouse', '1993-07-28');

-- 8. ALTER employees to add bonus, Upsert project hours, and JOIN UPDATE bonuses
ALTER TABLE employees
    ADD COLUMN performance_bonus DECIMAL(10, 2) NOT NULL DEFAULT 0.00 AFTER salary;

INSERT INTO works_on (emp_id, proj_id, weekly_hours) VALUES
    (103, 201, 6.0),
    (103, 205, 8.0) AS incoming
ON DUPLICATE KEY UPDATE
    weekly_hours = works_on.weekly_hours + incoming.weekly_hours;

UPDATE employees e
INNER JOIN (
    SELECT emp_id, SUM(weekly_hours) AS total_hours
    FROM works_on
    GROUP BY emp_id
    HAVING SUM(weekly_hours) >= 25.0
) AS workload ON e.emp_id = workload.emp_id
SET e.performance_bonus = 7500.00;

-- 9. Demonstrate referential actions on DELETE of employee 105:
--    departments.manager_id and employees.supervisor_id become NULL;
--    works_on and dependents rows for 105 cascade-delete automatically.
DELETE FROM employees WHERE emp_id = 105;

-- 10. Verification queries
SELECT
    e.emp_id,
    e.emp_name,
    d.dept_name,
    COALESCE(sup.emp_name, 'Executive') AS supervisor,
    e.salary,
    e.performance_bonus
FROM employees e
INNER JOIN departments d ON e.dept_id = d.dept_id
LEFT JOIN employees sup ON e.supervisor_id = sup.emp_id
ORDER BY e.emp_id;

SELECT * FROM departments ORDER BY dept_id;
SELECT * FROM dependents ORDER BY emp_id;
