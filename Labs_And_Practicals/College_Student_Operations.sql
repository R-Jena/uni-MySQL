-- Topic: College Student Database — Core DDL, DML, and Query Lab
-- Concepts: CREATE TABLE, Constraints, Multi-Row INSERT, Filtering, Sorting,
--           Aggregations, ALTER, Conditional UPDATE, Upsert, DELETE, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_labs;
USE uni_mysql_labs;

DROP TABLE IF EXISTS student_archive_backup;
DROP TABLE IF EXISTS college_students;

-- 1. Create college_students table with integrity constraints
CREATE TABLE college_students (
    prn VARCHAR(15) PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    branch VARCHAR(10) NOT NULL,
    semester TINYINT NOT NULL,
    cgpa DECIMAL(3, 2) NOT NULL,
    city VARCHAR(30) NOT NULL DEFAULT 'Pune',
    CONSTRAINT chk_stu_sem CHECK (semester BETWEEN 1 AND 8),
    CONSTRAINT chk_stu_cgpa CHECK (cgpa BETWEEN 0.00 AND 10.00)
) ENGINE=InnoDB;

-- 2. Seed 6 student records
INSERT INTO college_students (prn, full_name, branch, semester, cgpa, city) VALUES
    ('20250802001', 'Aarav Kulkarni', 'CSE', 3, 8.85, 'Pune'),
    ('20250802002', 'Sneha Patil', 'CSE', 3, 9.40, 'Mumbai'),
    ('20250802003', 'Rohan Deshmukh', 'IT', 3, 7.65, 'Pune'),
    ('20250802004', 'Kavya Nair', 'ECE', 3, 8.20, 'Nagpur'),
    ('20250802005', 'Siddharth Verma', 'IT', 3, 6.90, 'Nashik'),
    ('20250802006', 'Meera Iyer', 'CSE', 3, 5.80, 'Pune');

-- 3. Schema evolution via ALTER: add email and academic standing columns
ALTER TABLE college_students
    ADD COLUMN email VARCHAR(80) NULL AFTER full_name,
    ADD COLUMN standing ENUM('HONORS', 'GOOD', 'PROBATION') NOT NULL DEFAULT 'GOOD';

-- 4. Conditional UPDATE: populate institutional emails and compute standing
UPDATE college_students
SET email = CONCAT(prn, '@university.edu'),
    standing = CASE
        WHEN cgpa >= 8.50 THEN 'HONORS'
        WHEN cgpa < 6.50  THEN 'PROBATION'
        ELSE 'GOOD'
    END;

ALTER TABLE college_students
    MODIFY COLUMN email VARCHAR(80) NOT NULL,
    ADD CONSTRAINT uq_stu_email UNIQUE (email);

-- 5. Core lab retrieval queries: filtering, pattern matching, sorting, and grouping
SELECT prn, full_name, branch, cgpa, standing
FROM college_students
WHERE branch = 'CSE' AND cgpa >= 8.00
ORDER BY cgpa DESC;

SELECT prn, full_name, city
FROM college_students
WHERE full_name LIKE '%a%' AND city IN ('Pune', 'Mumbai')
ORDER BY full_name ASC;

SELECT
    branch,
    COUNT(*) AS student_count,
    ROUND(AVG(cgpa), 2) AS avg_cgpa,
    MAX(cgpa) AS highest_cgpa,
    MIN(cgpa) AS lowest_cgpa
FROM college_students
GROUP BY branch
HAVING AVG(cgpa) >= 7.00
ORDER BY avg_cgpa DESC;

-- 6. Upsert: revise an existing student's CGPA and register a new lateral-entry student
INSERT INTO college_students (prn, full_name, email, branch, semester, cgpa, city, standing) VALUES
    ('20250802003', 'Rohan Deshmukh', '20250802003@university.edu', 'IT', 3, 8.10, 'Pune', 'GOOD'),
    ('20250802007', 'Omkar Joshi', '20250802007@university.edu', 'CSE', 3, 8.70, 'Pune', 'HONORS') AS incoming
ON DUPLICATE KEY UPDATE
    cgpa = incoming.cgpa,
    standing = incoming.standing;

-- 7. Archive probation records before removing them from the active roster
CREATE TABLE student_archive_backup LIKE college_students;

INSERT INTO student_archive_backup
SELECT * FROM college_students
WHERE standing = 'PROBATION';

DELETE FROM college_students
WHERE standing = 'PROBATION';

-- 8. Verify final roster and clean up temporary archive
SELECT prn, full_name, branch, cgpa, standing FROM college_students ORDER BY cgpa DESC;
SELECT prn, full_name, cgpa, standing FROM student_archive_backup;

DROP TABLE IF EXISTS student_archive_backup;
