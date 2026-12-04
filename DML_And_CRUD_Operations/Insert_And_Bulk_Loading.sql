-- Topic: Data Insertion and Bulk Loading
-- Concepts: Single-Row INSERT, Multi-Row INSERT, DEFAULT and NULL Handling,
--           INSERT IGNORE, INSERT INTO ... SELECT, LOAD DATA Reference

CREATE DATABASE IF NOT EXISTS uni_mysql_dml;
USE uni_mysql_dml;

DROP TABLE IF EXISTS honors_students;
DROP TABLE IF EXISTS students;

-- 1. Create base and target tables
CREATE TABLE students (
    student_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    department VARCHAR(30) NOT NULL DEFAULT 'CSE',
    cgpa DECIMAL(3, 2),
    city VARCHAR(30) DEFAULT 'Pune'
) ENGINE=InnoDB;

CREATE TABLE honors_students (
    student_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    department VARCHAR(30) NOT NULL,
    cgpa DECIMAL(3, 2) NOT NULL
) ENGINE=InnoDB;

-- 2. Single-row INSERT with explicit column list
INSERT INTO students (student_id, full_name, department, cgpa, city)
VALUES (101, 'Aarav Kulkarni', 'CSE', 8.90, 'Pune');

-- 3. Single-row INSERT relying on DEFAULT values and explicit NULL
INSERT INTO students (student_id, full_name, cgpa)
VALUES (102, 'Sneha Patil', NULL);

INSERT INTO students (student_id, full_name, department, cgpa, city)
VALUES (103, 'Rohan Deshmukh', DEFAULT, 9.25, DEFAULT);

-- 4. Multi-row bulk INSERT (reduces client-server round trips)
INSERT INTO students (student_id, full_name, department, cgpa, city) VALUES
    (104, 'Kavya Nair', 'IT', 9.10, 'Mumbai'),
    (105, 'Siddharth Verma', 'ECE', 7.45, 'Nagpur'),
    (106, 'Ananya Joshi', 'CSE', 8.65, 'Pune'),
    (107, 'Vikram Jadhav', 'IT', 6.80, 'Satara');

SELECT * FROM students;

-- 5. INSERT IGNORE: skips duplicate key rows instead of aborting the entire batch
INSERT IGNORE INTO students (student_id, full_name, department, cgpa, city) VALUES
    (101, 'Duplicate Entry', 'CSE', 7.00, 'Nashik'),
    (108, 'Meera Iyer', 'CSE', 9.40, 'Pune');

SHOW WARNINGS;
SELECT * FROM students;

-- 6. INSERT INTO ... SELECT: populate another table from a query result
INSERT INTO honors_students (student_id, full_name, department, cgpa)
SELECT student_id, full_name, department, cgpa
FROM students
WHERE cgpa >= 8.50;

SELECT * FROM honors_students;

-- 7. Bulk loading from CSV (reference syntax; requires local_infile enabled on server)
-- LOAD DATA LOCAL INFILE '/path/to/students.csv'
-- INTO TABLE students
-- FIELDS TERMINATED BY ','
-- ENCLOSED BY '"'
-- LINES TERMINATED BY '\n'
-- IGNORE 1 ROWS
-- (student_id, full_name, department, cgpa, city);
