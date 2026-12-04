-- Topic: Database and Table Lifecycle (DDL Fundamentals)
-- Concepts: CREATE DATABASE, USE, CREATE TABLE, DESCRIBE, SHOW CREATE TABLE,
--                   Table Cloning (LIKE / AS SELECT), TRUNCATE, RENAME, DROP


-- 1. Create and select database
CREATE DATABASE IF NOT EXISTS uni_mysql_ddl;
USE uni_mysql_ddl;

SHOW DATABASES;

-- 2. Clean slate for re-execution
DROP TABLE IF EXISTS students_backup_data;
DROP TABLE IF EXISTS students_structure_clone;
DROP TABLE IF EXISTS college_students;
DROP TABLE IF EXISTS students;

-- 3. Create base table
CREATE TABLE students (
    student_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    department VARCHAR(30) NOT NULL,
    admission_year YEAR NOT NULL
);

-- 4. Inspect table structure and DDL definition
DESCRIBE students;
SHOW CREATE TABLE students;

-- 5. Insert sample records
INSERT INTO students (student_id, full_name, department, admission_year) VALUES
    (101, 'Aarav Kulkarni', 'CSE', 2025),
    (102, 'Meera Deshmukh', 'IT', 2025),
    (103, 'Rohan Joshi', 'ECE', 2024);

SELECT * FROM students;

-- 6. Clone table structure only (preserves indexes and constraints, copies no rows)
CREATE TABLE students_structure_clone LIKE students;
DESCRIBE students_structure_clone;

-- 7. Clone table with data (copies rows, does not copy keys/indexes automatically)
CREATE TABLE students_backup_data AS
SELECT student_id, full_name, department
FROM students;

SELECT * FROM students_backup_data;

-- 8. TRUNCATE vs DELETE
-- TRUNCATE is a DDL operation: removes all rows quickly and resets AUTO_INCREMENT.
TRUNCATE TABLE students_backup_data;
SELECT * FROM students_backup_data;

-- 9. Rename table
RENAME TABLE students TO college_students;
SHOW TABLES;

-- 10. Drop temporary tables cleanly
DROP TABLE IF EXISTS students_structure_clone;
DROP TABLE IF EXISTS students_backup_data;

SHOW TABLES;
