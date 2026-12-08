-- Topic: Student-Course Enrollment Analysis (Lab Assignment)
-- Concepts: Normalized 3-Table Schema, INNER/LEFT Joins, GROUP BY/HAVING,
--           Subqueries, ALTER, Join UPDATE, Upsert Grade Revision, DELETE, Views

CREATE DATABASE IF NOT EXISTS uni_mysql_labs;
USE uni_mysql_labs;

DROP VIEW IF EXISTS vw_course_performance;
DROP TABLE IF EXISTS course_enrollments;
DROP TABLE IF EXISTS courses;
DROP TABLE IF EXISTS students;

-- 1. Create normalized student, course, and enrollment tables
CREATE TABLE students (
    student_id INT PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    department VARCHAR(20) NOT NULL,
    attendance_pct DECIMAL(5, 2) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE courses (
    course_code VARCHAR(10) PRIMARY KEY,
    course_title VARCHAR(60) NOT NULL,
    department VARCHAR(20) NOT NULL,
    credits TINYINT NOT NULL
) ENGINE=InnoDB;

CREATE TABLE course_enrollments (
    student_id INT NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    marks TINYINT NOT NULL,
    semester TINYINT NOT NULL DEFAULT 3,
    PRIMARY KEY (student_id, course_code),
    CONSTRAINT chk_enr_marks CHECK (marks BETWEEN 0 AND 100),
    CONSTRAINT fk_lab_enr_stu
        FOREIGN KEY (student_id) REFERENCES students(student_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_lab_enr_crs
        FOREIGN KEY (course_code) REFERENCES courses(course_code)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- 2. Seed 5-6 records per table
INSERT INTO students (student_id, student_name, department, attendance_pct) VALUES
    (101, 'Aarav Kulkarni', 'CSE', 91.00),
    (102, 'Sneha Patil', 'CSE', 86.50),
    (103, 'Rohan Deshmukh', 'IT', 78.00),
    (104, 'Kavya Nair', 'CSE', 94.00),
    (105, 'Siddharth Verma', 'ECE', 68.00),
    (106, 'Meera Iyer', 'IT', 82.00);

INSERT INTO courses (course_code, course_title, department, credits) VALUES
    ('CSE201', 'Relational Database Systems', 'CSE', 4),
    ('CSE202', 'Computer Architecture', 'CSE', 3),
    ('CSE203', 'Object Oriented Programming', 'CSE', 4),
    ('IT201', 'Web Engineering', 'IT', 3),
    ('ECE201', 'Digital Signal Processing', 'ECE', 4);

INSERT INTO course_enrollments (student_id, course_code, marks, semester) VALUES
    (101, 'CSE201', 90, 3),
    (101, 'CSE202', 84, 3),
    (102, 'CSE201', 94, 3),
    (103, 'IT201', 76, 3),
    (104, 'CSE203', 88, 3),
    (105, 'ECE201', 34, 3);

-- 3. ALTER enrollment table to store computed letter grades
ALTER TABLE course_enrollments
    ADD COLUMN grade CHAR(2) NOT NULL DEFAULT 'NA' AFTER marks;

UPDATE course_enrollments
SET grade = CASE
    WHEN marks >= 90 THEN 'O'
    WHEN marks >= 80 THEN 'A+'
    WHEN marks >= 70 THEN 'A'
    WHEN marks >= 40 THEN 'P'
    ELSE 'F'
END;

-- 4. Join analysis: enrolled students with course details and credit load
SELECT
    s.student_id,
    s.student_name,
    c.course_code,
    c.course_title,
    ce.marks,
    ce.grade
FROM students s
INNER JOIN course_enrollments ce ON s.student_id = ce.student_id
INNER JOIN courses c ON ce.course_code = c.course_code
ORDER BY ce.marks DESC;

-- Left Anti-Join: find students not enrolled in any course yet
SELECT s.student_id, s.student_name, s.department
FROM students s
LEFT JOIN course_enrollments ce ON s.student_id = ce.student_id
WHERE ce.course_code IS NULL;

-- 5. Subquery: students scoring above the overall course enrollment average
SELECT s.student_name, ce.course_code, ce.marks
FROM students s
INNER JOIN course_enrollments ce ON s.student_id = ce.student_id
WHERE ce.marks > (SELECT AVG(marks) FROM course_enrollments)
ORDER BY ce.marks DESC;

-- 6. Join UPDATE: award +2 grace marks to high-attendance students (>= 90%) capped at 100
UPDATE course_enrollments ce
INNER JOIN students s ON ce.student_id = s.student_id
SET ce.marks = LEAST(ce.marks + 2, 100)
WHERE s.attendance_pct >= 90.00;

-- 7. Upsert: enroll unassigned student (106) and revise an existing score (103)
INSERT INTO course_enrollments (student_id, course_code, marks, grade, semester) VALUES
    (103, 'IT201', 82, 'A+', 3),
    (106, 'IT201', 85, 'A+', 3) AS incoming
ON DUPLICATE KEY UPDATE
    marks = incoming.marks,
    grade = incoming.grade;

-- 8. Create analytical view summarizing each course
CREATE OR REPLACE VIEW vw_course_performance AS
SELECT
    c.course_code,
    c.course_title,
    COUNT(ce.student_id) AS enrolled_count,
    ROUND(COALESCE(AVG(ce.marks), 0.00), 2) AS avg_marks,
    COALESCE(MAX(ce.marks), 0) AS top_marks
FROM courses c
LEFT JOIN course_enrollments ce ON c.course_code = ce.course_code
GROUP BY c.course_code, c.course_title;

SELECT * FROM vw_course_performance ORDER BY avg_marks DESC;

-- 9. Remove failing enrollment with low attendance (< 75%) via join DELETE
DELETE ce
FROM course_enrollments ce
INNER JOIN students s ON ce.student_id = s.student_id
WHERE ce.grade = 'F' AND s.attendance_pct < 75.00;

SELECT * FROM vw_course_performance ORDER BY course_code;
