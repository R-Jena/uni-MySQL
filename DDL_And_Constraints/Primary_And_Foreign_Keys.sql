-- Topic: Primary Keys, Composite Keys, and Foreign Key Referential Actions
-- Concepts: AUTO_INCREMENT PK, Composite PK, FOREIGN KEY,
--                   ON DELETE CASCADE, ON DELETE SET NULL, ON DELETE RESTRICT, ON UPDATE CASCADE


CREATE DATABASE IF NOT EXISTS uni_mysql_ddl;
USE uni_mysql_ddl;

-- Drop child tables before parent tables to satisfy referential integrity
DROP TABLE IF EXISTS enrollments;
DROP TABLE IF EXISTS faculty;
DROP TABLE IF EXISTS courses;
DROP TABLE IF EXISTS departments;

-- 1. Parent Table: departments
CREATE TABLE departments (
    dept_id INT AUTO_INCREMENT PRIMARY KEY,
    dept_name VARCHAR(50) NOT NULL UNIQUE
) ENGINE=InnoDB;

-- 2. Child Table with ON DELETE SET NULL
-- If a department is deleted, faculty records remain with dept_id set to NULL.
CREATE TABLE faculty (
    faculty_id INT AUTO_INCREMENT PRIMARY KEY,
    faculty_name VARCHAR(60) NOT NULL,
    dept_id INT NULL,
    CONSTRAINT fk_faculty_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON DELETE SET NULL
        ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 3. Child Table with ON DELETE RESTRICT
-- Prevents deleting a department while courses are still assigned to it.
CREATE TABLE courses (
    course_code VARCHAR(10) PRIMARY KEY,
    course_title VARCHAR(80) NOT NULL,
    dept_id INT NOT NULL,
    CONSTRAINT fk_course_dept
        FOREIGN KEY (dept_id) REFERENCES departments(dept_id)
        ON DELETE RESTRICT
        ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 4. Junction Table with Composite Primary Key and ON DELETE CASCADE
-- Deleting a course automatically removes its enrollment rows.
CREATE TABLE enrollments (
    student_prn VARCHAR(15) NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    semester TINYINT NOT NULL,
    enrolled_on DATE NOT NULL,
    PRIMARY KEY (student_prn, course_code),
    CONSTRAINT fk_enroll_course
        FOREIGN KEY (course_code) REFERENCES courses(course_code)
        ON DELETE CASCADE
        ON UPDATE CASCADE
) ENGINE=InnoDB;

-- 5. Seed valid relational data
INSERT INTO departments (dept_id, dept_name) VALUES
    (1, 'Computer Science'),
    (2, 'Electronics'),
    (3, 'Mechanical');

INSERT INTO faculty (faculty_name, dept_id) VALUES
    ('Dr. Rohini Tarade', 1),
    ('Prof. Vikram Patil', 3);

INSERT INTO courses (course_code, course_title, dept_id) VALUES
    ('CSE2003', 'Relational Database Management Systems', 1),
    ('CSE2004', 'Computer Organization and Architecture', 1);

INSERT INTO enrollments (student_prn, course_code, semester, enrolled_on) VALUES
    ('20250802081', 'CSE2003', 3, '2026-08-10'),
    ('20250802081', 'CSE2004', 3, '2026-08-10'),
    ('20250802110', 'CSE2003', 3, '2026-08-11');

-- 6. Demonstrate ON DELETE SET NULL (Department 3 has no courses, only faculty)
DELETE FROM departments WHERE dept_id = 3;
SELECT * FROM faculty;

-- 7. Demonstrate ON DELETE CASCADE (Deleting course CSE2004 removes its enrollments)
DELETE FROM courses WHERE course_code = 'CSE2004';
SELECT * FROM enrollments;

-- 8. Invalid operations (uncomment to observe referential integrity errors)
-- Fails: Department 99 does not exist (FK violation)
-- INSERT INTO courses VALUES ('CSE9999', 'Invalid Course', 99);

-- Fails: Department 1 still has course CSE2003 (ON DELETE RESTRICT violation)
-- DELETE FROM departments WHERE dept_id = 1;
