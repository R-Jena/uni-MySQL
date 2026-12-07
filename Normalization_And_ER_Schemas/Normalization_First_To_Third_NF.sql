-- Topic: Step-by-Step Normalization from UNF to 1NF, 2NF, and 3NF
-- Concepts: Atomic Values (1NF), Eliminating Partial FDs (2NF), Eliminating Transitive FDs (3NF),
--           Lossless Join Verification, ALTER, UPDATE, Upsert, DELETE, DROP Staging Tables

CREATE DATABASE IF NOT EXISTS uni_mysql_normalization;
USE uni_mysql_normalization;

DROP TABLE IF EXISTS nf3_enrollments;
DROP TABLE IF EXISTS nf3_students;
DROP TABLE IF EXISTS nf3_courses;
DROP TABLE IF EXISTS nf3_departments;
DROP TABLE IF EXISTS nf2_enrollments;
DROP TABLE IF EXISTS nf2_courses;
DROP TABLE IF EXISTS nf2_students;
DROP TABLE IF EXISTS nf1_student_courses;
DROP TABLE IF EXISTS unf_student_courses;

-- 1. UNF (Unnormalized Form): multi-valued repeating groups stored in a single column
CREATE TABLE unf_student_courses (
    student_id INT PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    dept_id VARCHAR(10) NOT NULL,
    dept_name VARCHAR(40) NOT NULL,
    dept_hod VARCHAR(60) NOT NULL,
    courses_csv VARCHAR(100) NOT NULL
) ENGINE=InnoDB;

INSERT INTO unf_student_courses VALUES
    (101, 'Aarav Kulkarni', 'D01', 'Computer Science', 'Dr. Deshmukh', 'CSE201, CSE202'),
    (102, 'Sneha Patil', 'D01', 'Computer Science', 'Dr. Deshmukh', 'CSE201'),
    (103, 'Rohan Joshi', 'D02', 'Information Tech', 'Dr. Kulkarni', 'IT201, CSE201'),
    (104, 'Kavya Nair', 'D02', 'Information Tech', 'Dr. Kulkarni', 'IT201'),
    (105, 'Siddharth Verma', 'D03', 'Electronics', 'Dr. Rao', 'ECE201');

-- 2. 1NF (First Normal Form): atomic values, one fact per cell, composite PK
CREATE TABLE nf1_student_courses (
    student_id INT NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    student_name VARCHAR(60) NOT NULL,
    dept_id VARCHAR(10) NOT NULL,
    dept_name VARCHAR(40) NOT NULL,
    dept_hod VARCHAR(60) NOT NULL,
    course_title VARCHAR(60) NOT NULL,
    credits TINYINT NOT NULL,
    grade CHAR(2) NOT NULL,
    PRIMARY KEY (student_id, course_code)
) ENGINE=InnoDB;

INSERT INTO nf1_student_courses VALUES
    (101, 'CSE201', 'Aarav Kulkarni', 'D01', 'Computer Science', 'Dr. Deshmukh', 'RDBMS', 4, 'A'),
    (101, 'CSE202', 'Aarav Kulkarni', 'D01', 'Computer Science', 'Dr. Deshmukh', 'COA', 3, 'A+'),
    (102, 'CSE201', 'Sneha Patil', 'D01', 'Computer Science', 'Dr. Deshmukh', 'RDBMS', 4, 'O'),
    (103, 'IT201', 'Rohan Joshi', 'D02', 'Information Tech', 'Dr. Kulkarni', 'Web Systems', 3, 'B+'),
    (104, 'IT201', 'Kavya Nair', 'D02', 'Information Tech', 'Dr. Kulkarni', 'Web Systems', 3, 'A'),
    (105, 'ECE201', 'Siddharth Verma', 'D03', 'Electronics', 'Dr. Rao', 'Digital Logic', 4, 'B');

-- 3. 2NF (Second Normal Form): remove partial dependencies on composite key (student_id, course_code)
CREATE TABLE nf2_students AS
SELECT DISTINCT student_id, student_name, dept_id, dept_name, dept_hod
FROM nf1_student_courses;
ALTER TABLE nf2_students ADD PRIMARY KEY (student_id);

CREATE TABLE nf2_courses AS
SELECT DISTINCT course_code, course_title, credits
FROM nf1_student_courses;
ALTER TABLE nf2_courses ADD PRIMARY KEY (course_code);

CREATE TABLE nf2_enrollments AS
SELECT student_id, course_code, grade
FROM nf1_student_courses;
ALTER TABLE nf2_enrollments ADD PRIMARY KEY (student_id, course_code);

-- 4. 3NF (Third Normal Form): remove transitive dependency (student_id -> dept_id -> dept_name, dept_hod)
CREATE TABLE nf3_departments (
    dept_id VARCHAR(10) PRIMARY KEY,
    dept_name VARCHAR(40) NOT NULL UNIQUE,
    dept_hod VARCHAR(60) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE nf3_students (
    student_id INT PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    dept_id VARCHAR(10) NOT NULL,
    CONSTRAINT fk_nf3_stu_dept
        FOREIGN KEY (dept_id) REFERENCES nf3_departments(dept_id)
        ON UPDATE CASCADE
) ENGINE=InnoDB;

CREATE TABLE nf3_courses (
    course_code VARCHAR(10) PRIMARY KEY,
    course_title VARCHAR(60) NOT NULL,
    credits TINYINT NOT NULL
) ENGINE=InnoDB;

CREATE TABLE nf3_enrollments (
    student_id INT NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    grade CHAR(2) NOT NULL,
    PRIMARY KEY (student_id, course_code),
    CONSTRAINT fk_nf3_enr_stu
        FOREIGN KEY (student_id) REFERENCES nf3_students(student_id)
        ON DELETE CASCADE,
    CONSTRAINT fk_nf3_enr_crs
        FOREIGN KEY (course_code) REFERENCES nf3_courses(course_code)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

INSERT INTO nf3_departments SELECT DISTINCT dept_id, dept_name, dept_hod FROM nf2_students;
INSERT INTO nf3_students SELECT student_id, student_name, dept_id FROM nf2_students;
INSERT INTO nf3_courses SELECT course_code, course_title, credits FROM nf2_courses;
INSERT INTO nf3_enrollments SELECT student_id, course_code, grade FROM nf2_enrollments;

-- 5. Lossless-join verification: reconstructing 1NF rows from 3NF produces zero spurious tuples
SELECT
    e.student_id, e.course_code, s.student_name,
    d.dept_id, d.dept_name, d.dept_hod,
    c.course_title, c.credits, e.grade
FROM nf3_enrollments e
INNER JOIN nf3_students s ON e.student_id = s.student_id
INNER JOIN nf3_departments d ON s.dept_id = d.dept_id
INNER JOIN nf3_courses c ON e.course_code = c.course_code
ORDER BY e.student_id, e.course_code;

-- 6. Anomaly-free operations in 3NF (ALTER, UPDATE, Upsert, DELETE)
ALTER TABLE nf3_students
    ADD COLUMN admission_year YEAR NOT NULL DEFAULT 2025;

-- Single-row HOD update propagates everywhere without update anomaly
UPDATE nf3_departments
SET dept_hod = 'Dr. Mehta'
WHERE dept_id = 'D01';

-- Upsert: update an existing grade and enroll a student in a new course in one statement
INSERT INTO nf3_enrollments (student_id, course_code, grade) VALUES
    (101, 'CSE201', 'A+'),
    (102, 'CSE202', 'A') AS incoming
ON DUPLICATE KEY UPDATE
    grade = incoming.grade;

-- Delete the only enrollment for ECE201; course and department metadata remain intact
DELETE FROM nf3_enrollments
WHERE student_id = 105 AND course_code = 'ECE201';

SELECT * FROM nf3_courses WHERE course_code = 'ECE201';
SELECT * FROM nf3_departments WHERE dept_id = 'D03';

-- 7. Drop intermediate UNF, 1NF, and 2NF staging tables
DROP TABLE IF EXISTS nf2_enrollments;
DROP TABLE IF EXISTS nf2_courses;
DROP TABLE IF EXISTS nf2_students;
DROP TABLE IF EXISTS nf1_student_courses;
DROP TABLE IF EXISTS unf_student_courses;
