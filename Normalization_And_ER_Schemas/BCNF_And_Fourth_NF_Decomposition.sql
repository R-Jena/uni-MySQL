-- Topic: Boyce-Codd Normal Form (BCNF) and Fourth Normal Form (4NF)
-- Concepts: Non-Superkey Determinant Violation (BCNF), Multi-Valued Dependencies (4NF),
--           Lossless Decomposition, ALTER, UPDATE, Upsert, DELETE, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_normalization;
USE uni_mysql_normalization;

DROP TABLE IF EXISTS student_advisors_bcnf;
DROP TABLE IF EXISTS advisor_subjects_bcnf;
DROP TABLE IF EXISTS course_advisor_3nf;
DROP TABLE IF EXISTS faculty_courses_4nf;
DROP TABLE IF EXISTS faculty_skills_4nf;
DROP TABLE IF EXISTS faculty_assignments_bcnf;

-- -------------------------------------------------------------------------------------------------
-- PART A: Boyce-Codd Normal Form (BCNF)


-- 1. Relation in 3NF but NOT BCNF
-- Rules: (student_id, subject) -> advisor, AND advisor -> subject (each advisor teaches 1 subject)
-- Violates BCNF because 'advisor' is a determinant but NOT a superkey.
CREATE TABLE course_advisor_3nf (
    student_id INT NOT NULL,
    subject VARCHAR(30) NOT NULL,
    advisor VARCHAR(50) NOT NULL,
    PRIMARY KEY (student_id, subject)
) ENGINE=InnoDB;

INSERT INTO course_advisor_3nf VALUES
    (101, 'RDBMS', 'Prof. Sharma'),
    (101, 'OS', 'Prof. Iyer'),
    (102, 'RDBMS', 'Prof. Sharma'),
    (103, 'RDBMS', 'Prof. Verma'),
    (104, 'OS', 'Prof. Iyer'),
    (105, 'Networks', 'Prof. Nair');

-- 2. Decompose into BCNF: isolate (advisor -> subject) so every determinant is a candidate key
CREATE TABLE advisor_subjects_bcnf (
    advisor VARCHAR(50) PRIMARY KEY,
    subject VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE student_advisors_bcnf (
    student_id INT NOT NULL,
    advisor VARCHAR(50) NOT NULL,
    PRIMARY KEY (student_id, advisor),
    CONSTRAINT fk_bcnf_advisor
        FOREIGN KEY (advisor) REFERENCES advisor_subjects_bcnf(advisor)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
) ENGINE=InnoDB;

INSERT INTO advisor_subjects_bcnf (advisor, subject)
SELECT DISTINCT advisor, subject FROM course_advisor_3nf;

INSERT INTO student_advisors_bcnf (student_id, advisor)
SELECT student_id, advisor FROM course_advisor_3nf;

-- 3. Lossless reconstruction check
SELECT sa.student_id, asb.subject, sa.advisor
FROM student_advisors_bcnf sa
INNER JOIN advisor_subjects_bcnf asb ON sa.advisor = asb.advisor
ORDER BY sa.student_id, asb.subject;

-- 4. BCNF Lifecycle ops: ALTER, UPDATE (cascades cleanly), Upsert, DELETE
ALTER TABLE advisor_subjects_bcnf
    ADD COLUMN cabin_no VARCHAR(10) NOT NULL DEFAULT 'TBD';

UPDATE advisor_subjects_bcnf
SET cabin_no = 'C-204'
WHERE advisor = 'Prof. Sharma';

-- Upsert new advisor and update an existing advisor's cabin
INSERT INTO advisor_subjects_bcnf (advisor, subject, cabin_no) VALUES
    ('Prof. Iyer', 'OS', 'C-310'),
    ('Prof. Kulkarni', 'DBMS Lab', 'C-108') AS incoming
ON DUPLICATE KEY UPDATE
    cabin_no = incoming.cabin_no;

DELETE FROM student_advisors_bcnf
WHERE student_id = 105 AND advisor = 'Prof. Nair';

-- Prof. Nair's subject mapping still survives without deletion anomaly
SELECT * FROM advisor_subjects_bcnf ORDER BY advisor;

-- ------------------------------------------------------------------------------------------------------
-- PART B: Fourth Normal Form (4NF) - Multi-Valued Dependencies (MVDs)


-- 5. Relation in BCNF (all-key table) but violates 4NF
-- Independent MVDs: faculty_id ->> skill AND faculty_id ->> course_code
-- Produces Cartesian product redundancy when adding a skill or course.
CREATE TABLE faculty_assignments_bcnf (
    faculty_id INT NOT NULL,
    skill VARCHAR(30) NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    PRIMARY KEY (faculty_id, skill, course_code)
) ENGINE=InnoDB;

INSERT INTO faculty_assignments_bcnf VALUES
    (1, 'C++', 'CSE201'),
    (1, 'C++', 'CSE202'),
    (1, 'MySQL', 'CSE201'),
    (1, 'MySQL', 'CSE202'),
    (2, 'Python', 'DS301'),
    (2, 'ML', 'DS301');

-- 6. Decompose into 4NF: separate independent multi-valued facts
CREATE TABLE faculty_skills_4nf (
    faculty_id INT NOT NULL,
    skill VARCHAR(30) NOT NULL,
    proficiency ENUM('CORE', 'EXPERT') NOT NULL DEFAULT 'CORE',
    PRIMARY KEY (faculty_id, skill)
) ENGINE=InnoDB;

CREATE TABLE faculty_courses_4nf (
    faculty_id INT NOT NULL,
    course_code VARCHAR(10) NOT NULL,
    PRIMARY KEY (faculty_id, course_code)
) ENGINE=InnoDB;

INSERT INTO faculty_skills_4nf (faculty_id, skill)
SELECT DISTINCT faculty_id, skill FROM faculty_assignments_bcnf;

INSERT INTO faculty_courses_4nf (faculty_id, course_code)
SELECT DISTINCT faculty_id, course_code FROM faculty_assignments_bcnf;

-- 7. Clean independent mutations in 4NF (no Cartesian explosion)
INSERT INTO faculty_skills_4nf (faculty_id, skill, proficiency) VALUES
    (1, 'Go', 'EXPERT'),
    (1, 'C++', 'EXPERT') AS incoming
ON DUPLICATE KEY UPDATE
    proficiency = incoming.proficiency;

DELETE FROM faculty_courses_4nf
WHERE faculty_id = 1 AND course_code = 'CSE202';

SELECT * FROM faculty_skills_4nf ORDER BY faculty_id, skill;
SELECT * FROM faculty_courses_4nf ORDER BY faculty_id, course_code;

-- 8. Drop legacy non-BCNF / non-4NF tables
DROP TABLE IF EXISTS course_advisor_3nf;
DROP TABLE IF EXISTS faculty_assignments_bcnf;
