-- Topic: Functional Dependencies and Normalization Anomalies
-- Concepts: Partial and Transitive FDs, Insertion/Update/Deletion Anomalies,
--           SQL-Based FD Violation Detection, ALTER, UPDATE, Upsert, DELETE, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_normalization;
USE uni_mysql_normalization;

DROP TABLE IF EXISTS fd_audit_log;
DROP TABLE IF EXISTS unnormalized_enrollments;

-- 1. Create a deliberately denormalized table (Composite PK: student_id, course_code)
-- Partial FDs:    student_id -> student_name, dept_code; course_code -> course_title, credits
-- Transitive FD:  student_id -> dept_code -> dept_head
CREATE TABLE unnormalized_enrollments (
    student_id INT NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    student_name VARCHAR(60) NOT NULL,
    dept_code VARCHAR(10) NOT NULL,
    dept_head VARCHAR(60) NOT NULL,
    course_title VARCHAR(60) NOT NULL,
    credits TINYINT NOT NULL,
    grade CHAR(2) NOT NULL,
    PRIMARY KEY (student_id, course_code)
) ENGINE=InnoDB;

INSERT INTO unnormalized_enrollments VALUES
    (101, 'CSE201', 'Aarav Kulkarni', 'CSE', 'Dr. Deshmukh', 'RDBMS', 4, 'A'),
    (101, 'CSE202', 'Aarav Kulkarni', 'CSE', 'Dr. Deshmukh', 'COA', 3, 'A+'),
    (102, 'CSE201', 'Sneha Patil', 'CSE', 'Dr. Deshmukh', 'RDBMS', 4, 'O'),
    (103, 'IT201', 'Rohan Joshi', 'IT', 'Dr. Kulkarni', 'Web Systems', 3, 'B+'),
    (104, 'IT201', 'Kavya Nair', 'IT', 'Dr. Kulkarni', 'Web Systems', 3, 'A'),
    (105, 'ECE201', 'Siddharth Verma', 'ECE', 'Dr. Rao', 'Digital Logic', 4, 'B');

-- 2. Schema evolution via ALTER
ALTER TABLE unnormalized_enrollments
    ADD COLUMN semester TINYINT NOT NULL DEFAULT 3 AFTER grade;

-- 3. Simulate UPDATE ANOMALY: update dept_head on only one row for CSE
UPDATE unnormalized_enrollments
SET dept_head = 'Dr. Mehta'
WHERE student_id = 101 AND course_code = 'CSE201';

-- 4. Detect FD violations programmatically (determinant maps to >1 distinct dependent value)
-- Check Transitive FD violation: dept_code -> dept_head
SELECT
    dept_code,
    COUNT(DISTINCT dept_head) AS distinct_heads,
    GROUP_CONCAT(DISTINCT dept_head ORDER BY dept_head SEPARATOR ' / ') AS conflicting_values
FROM unnormalized_enrollments
GROUP BY dept_code
HAVING COUNT(DISTINCT dept_head) > 1;

-- Check Partial FD integrity: course_code -> course_title, credits
SELECT
    course_code,
    COUNT(DISTINCT course_title) AS title_variants,
    COUNT(DISTINCT credits) AS credit_variants
FROM unnormalized_enrollments
GROUP BY course_code
HAVING COUNT(DISTINCT course_title) > 1 OR COUNT(DISTINCT credits) > 1;

-- 5. Log detected FD conflicts into an audit table and upsert on re-check
CREATE TABLE fd_audit_log (
    fd_rule VARCHAR(50) PRIMARY KEY,
    determinant_value VARCHAR(30) NOT NULL,
    conflict_count INT NOT NULL,
    status ENUM('OPEN', 'RESOLVED') NOT NULL DEFAULT 'OPEN'
) ENGINE=InnoDB;

INSERT INTO fd_audit_log (fd_rule, determinant_value, conflict_count, status)
SELECT 'dept_code -> dept_head', dept_code, COUNT(DISTINCT dept_head), 'OPEN'
FROM unnormalized_enrollments
GROUP BY dept_code
HAVING COUNT(DISTINCT dept_head) > 1;

SELECT * FROM fd_audit_log;

-- 6. Repair update anomaly across all rows of CSE and merge status into fd_audit_log
UPDATE unnormalized_enrollments
SET dept_head = 'Dr. Mehta'
WHERE dept_code = 'CSE';

INSERT INTO fd_audit_log (fd_rule, determinant_value, conflict_count, status)
VALUES ('dept_code -> dept_head', 'CSE', 0, 'RESOLVED') AS incoming
ON DUPLICATE KEY UPDATE
    conflict_count = incoming.conflict_count,
    status = incoming.status;

-- 7. Simulate DELETION ANOMALY: deleting the sole student in ECE201 erases the course and ECE dept info
DELETE FROM unnormalized_enrollments
WHERE student_id = 105 AND course_code = 'ECE201';

-- Verify ECE201 and ECE department metadata no longer exist anywhere
SELECT DISTINCT dept_code, dept_head, course_code, course_title
FROM unnormalized_enrollments
ORDER BY dept_code, course_code;

SELECT * FROM fd_audit_log;

-- 8. Clean up audit table
DROP TABLE IF EXISTS fd_audit_log;
