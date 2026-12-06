-- Topic: Views, View Evolution, and Updatable vs Read-Only Views
-- Concepts: CREATE VIEW, CREATE OR REPLACE VIEW, ALTER VIEW, SHOW CREATE VIEW,
--           DML Through Updatable Views (INSERT, UPDATE, DELETE),
--           Aggregate Read-Only Views, INFORMATION_SCHEMA.VIEWS, DROP VIEW

CREATE DATABASE IF NOT EXISTS uni_mysql_subqueries_views;
USE uni_mysql_subqueries_views;

DROP VIEW IF EXISTS vw_temp_honors;
DROP VIEW IF EXISTS vw_department_summary;
DROP VIEW IF EXISTS vw_student_enrollments;
DROP VIEW IF EXISTS vw_cse_students;
DROP TABLE IF EXISTS enrollments;
DROP TABLE IF EXISTS students;

-- 1. Create base tables and seed 6 students and 6 enrollments
CREATE TABLE students (
    student_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    department VARCHAR(20) NOT NULL,
    cgpa DECIMAL(3, 2) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE enrollments (
    enroll_id INT PRIMARY KEY,
    student_id INT NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    semester TINYINT NOT NULL,
    CONSTRAINT fk_vw_enroll_student
        FOREIGN KEY (student_id) REFERENCES students(student_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO students (student_id, full_name, department, cgpa) VALUES
    (101, 'Aarav Kulkarni', 'CSE', 8.95),
    (102, 'Sneha Patil', 'CSE', 9.30),
    (103, 'Rohan Deshmukh', 'IT', 7.80),
    (104, 'Kavya Nair', 'CSE', 8.40),
    (105, 'Siddharth Verma', 'ECE', 7.50),
    (106, 'Meera Iyer', 'IT', 9.10);

INSERT INTO enrollments (enroll_id, student_id, course_code, semester) VALUES
    (1, 101, 'CSE2003', 3),
    (2, 101, 'CSE2004', 3),
    (3, 102, 'CSE2003', 3),
    (4, 103, 'IT2010', 3),
    (5, 104, 'CSE2004', 3),
    (6, 106, 'IT2010', 3);

-- 2. Create a simple single-table updatable view
CREATE VIEW vw_cse_students AS
SELECT student_id, full_name, department, cgpa
FROM students
WHERE department = 'CSE';

SELECT * FROM vw_cse_students;

-- 3. Perform INSERT, UPDATE, and DELETE directly through the updatable view
INSERT INTO vw_cse_students (student_id, full_name, department, cgpa)
VALUES (107, 'Pranav Joshi', 'CSE', 8.75);

UPDATE vw_cse_students
SET cgpa = 9.05
WHERE student_id = 101;

DELETE FROM vw_cse_students
WHERE student_id = 104;

-- Verify mutations propagated directly to the base table
SELECT * FROM students ORDER BY student_id;

-- 4. Schema evolution: ALTER base table and evolve view with ALTER VIEW
ALTER TABLE students
    ADD COLUMN email VARCHAR(80) NOT NULL DEFAULT 'pending@college.edu';

UPDATE students
SET email = CONCAT(LOWER(REPLACE(full_name, ' ', '.')), '@college.edu');

ALTER VIEW vw_cse_students AS
SELECT student_id, full_name, department, cgpa, email
FROM students
WHERE department = 'CSE';

SELECT * FROM vw_cse_students;

-- 5. Create a multi-table join view
CREATE OR REPLACE VIEW vw_student_enrollments AS
SELECT
    s.student_id,
    s.full_name,
    s.department,
    e.course_code,
    e.semester
FROM students s
INNER JOIN enrollments e ON s.student_id = e.student_id;

SELECT * FROM vw_student_enrollments ORDER BY student_id, course_code;

-- 6. Create an aggregate (non-updatable / read-only) view
CREATE OR REPLACE VIEW vw_department_summary AS
SELECT
    department,
    COUNT(*) AS student_count,
    ROUND(AVG(cgpa), 2) AS avg_cgpa,
    MAX(cgpa) AS top_cgpa
FROM students
GROUP BY department;

SELECT * FROM vw_department_summary ORDER BY avg_cgpa DESC;

-- Aggregate views cannot be updated directly (uncomment to observe Error 1288)
-- UPDATE vw_department_summary SET avg_cgpa = 9.50 WHERE department = 'CSE';

-- 7. Create and drop a temporary view cleanly
CREATE VIEW vw_temp_honors AS
SELECT student_id, full_name, cgpa FROM students WHERE cgpa >= 9.00;

SELECT * FROM vw_temp_honors;
DROP VIEW IF EXISTS vw_temp_honors;

-- 8. Inspect view metadata and updatability flags from INFORMATION_SCHEMA
SELECT TABLE_NAME AS view_name, IS_UPDATABLE, CHECK_OPTION
FROM INFORMATION_SCHEMA.VIEWS
WHERE TABLE_SCHEMA = 'uni_mysql_subqueries_views'
ORDER BY TABLE_NAME;

SHOW CREATE VIEW vw_cse_students;
