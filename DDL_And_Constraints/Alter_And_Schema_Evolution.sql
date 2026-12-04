-- Topic: Schema Evolution Using ALTER TABLE
-- Concepts: ADD COLUMN (AFTER), MODIFY COLUMN, RENAME COLUMN, DROP COLUMN,
--                   ADD/DROP CONSTRAINT (UNIQUE, CHECK), RENAME TABLE via ALTER


CREATE DATABASE IF NOT EXISTS uni_mysql_ddl;
USE uni_mysql_ddl;

DROP TABLE IF EXISTS staff_directory;
DROP TABLE IF EXISTS employees_raw;

-- 1. Initial minimal table structure
CREATE TABLE employees_raw (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(40) NOT NULL,
    sal INT,
    temp_notes VARCHAR(100)
) ENGINE=InnoDB;

INSERT INTO employees_raw (emp_id, emp_name, sal, temp_notes) VALUES
    (1, 'Karan Mehta', 45000, 'Onboarding pending'),
    (2, 'Neha Kulkarni', 62000, 'Verified');

DESCRIBE employees_raw;

-- 2. Add new columns at specific positions
ALTER TABLE employees_raw
    ADD COLUMN email VARCHAR(100) AFTER emp_name,
    ADD COLUMN department VARCHAR(30) NOT NULL DEFAULT 'General' AFTER email,
    ADD COLUMN join_date DATE;

-- 3. Rename an unclear column name (MySQL 8.0+)
ALTER TABLE employees_raw
    RENAME COLUMN sal TO monthly_salary;

-- 4. Modify column datatype and constraints (INT -> DECIMAL for currency precision)
ALTER TABLE employees_raw
    MODIFY COLUMN emp_name VARCHAR(80) NOT NULL,
    MODIFY COLUMN monthly_salary DECIMAL(10, 2) NOT NULL;

-- 5. Populate newly added columns before adding strict constraints
UPDATE employees_raw SET email = 'karan.mehta@corp.in', department = 'Engineering', join_date = '2025-07-01' WHERE emp_id = 1;
UPDATE employees_raw SET email = 'neha.kulkarni@corp.in', department = 'Data', join_date = '2024-11-15' WHERE emp_id = 2;

-- 6. Add UNIQUE and CHECK constraints post-creation
ALTER TABLE employees_raw
    ADD CONSTRAINT uq_emp_email UNIQUE (email),
    ADD CONSTRAINT chk_emp_salary CHECK (monthly_salary > 0);

-- 7. Drop obsolete column
ALTER TABLE employees_raw
    DROP COLUMN temp_notes;

-- 8. Drop and re-add a constraint (demonstrating constraint lifecycle)
ALTER TABLE employees_raw
    DROP CHECK chk_emp_salary;

ALTER TABLE employees_raw
    ADD CONSTRAINT chk_emp_salary_min CHECK (monthly_salary >= 15000.00);

-- 9. Rename table to final production name
ALTER TABLE employees_raw
    RENAME TO staff_directory;

-- 10. Verify evolved schema and preserved data
DESCRIBE staff_directory;
SELECT * FROM staff_directory;
