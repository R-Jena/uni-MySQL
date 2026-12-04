-- Topic: Conditional Logic and Control Flow in Queries
-- Concepts: Searched CASE, Simple CASE, IF(), Conditional ORDER BY,
--           Inline Categorization, Conditional Aggregation

CREATE DATABASE IF NOT EXISTS uni_mysql_querying;
USE uni_mysql_querying;

DROP TABLE IF EXISTS student_results;

-- 1. Create table and insert sample records
CREATE TABLE student_results (
    roll_no INT PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    stream VARCHAR(10) NOT NULL,
    marks TINYINT NOT NULL,
    attendance_pct DECIMAL(5, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO student_results (roll_no, student_name, stream, marks, attendance_pct) VALUES
    (1, 'Rohan Kulkarni', 'CSE', 92, 88.50),
    (2, 'Diya Sharma', 'IT', 78, 81.00),
    (3, 'Arjun Deshpande', 'ECE', 61, 72.00),
    (4, 'Tanvi Patil', 'CSE', 48, 79.50),
    (5, 'Varun Nair', 'IT', 33, 64.00),
    (6, 'Neha Verma', 'CSE', 85, 91.00);

-- 2. Searched CASE expression: assign letter grades based on marks ranges
SELECT
    student_name,
    marks,
    CASE
        WHEN marks >= 90 THEN 'O'
        WHEN marks >= 75 THEN 'A'
        WHEN marks >= 60 THEN 'B'
        WHEN marks >= 40 THEN 'C'
        ELSE 'F'
    END AS grade
FROM student_results;

-- 3. Simple CASE expression: expand stream codes into full department names
SELECT
    student_name,
    stream,
    CASE stream
        WHEN 'CSE' THEN 'Computer Science and Engineering'
        WHEN 'IT'  THEN 'Information Technology'
        WHEN 'ECE' THEN 'Electronics and Communication'
        ELSE 'Other Department'
    END AS department_name
FROM student_results;

-- 4. MySQL IF() function for concise binary conditions
SELECT
    student_name,
    marks,
    attendance_pct,
    IF(marks >= 40, 'Pass', 'Fail') AS exam_status,
    IF(attendance_pct >= 75.00, 'Eligible', 'Detained') AS attendance_status
FROM student_results;

-- 5. Conditional ORDER BY: list failing or detained students at the top for review
SELECT student_name, marks, attendance_pct
FROM student_results
ORDER BY
    CASE
        WHEN marks < 40 OR attendance_pct < 75.00 THEN 1
        ELSE 2
    END ASC,
    marks DESC;

-- 6. Conditional aggregation using CASE inside SUM()
SELECT
    COUNT(*) AS total_students,
    SUM(CASE WHEN marks >= 40 THEN 1 ELSE 0 END) AS passed_count,
    SUM(CASE WHEN marks < 40 THEN 1 ELSE 0 END) AS failed_count,
    SUM(CASE WHEN attendance_pct < 75.00 THEN 1 ELSE 0 END) AS low_attendance_count
FROM student_results;
