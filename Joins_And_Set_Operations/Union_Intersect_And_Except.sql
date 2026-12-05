-- Topic: Set Operations (UNION, UNION ALL, INTERSECT, EXCEPT)
-- Concepts: UNION Deduplication, UNION ALL with Source Tagging, INTERSECT (MySQL 8.0.31+),
--           EXCEPT (MySQL 8.0.31+), ALTER, Set-Based Upsert Merge, DELETE, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_joins;
USE uni_mysql_joins;

DROP TABLE IF EXISTS staging_new_signups;
DROP TABLE IF EXISTS master_club_roster;
DROP TABLE IF EXISTS club_robotics;
DROP TABLE IF EXISTS club_coding;

-- 1. Create two schema-compatible club tables and seed 6 students each
CREATE TABLE club_coding (
    prn VARCHAR(15) PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    branch VARCHAR(10) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE club_robotics (
    prn VARCHAR(15) PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    branch VARCHAR(10) NOT NULL
) ENGINE=InnoDB;

INSERT INTO club_coding (prn, student_name, branch) VALUES
    ('20250802001', 'Aarav Kulkarni', 'CSE'),
    ('20250802002', 'Sneha Patil', 'CSE'),
    ('20250802003', 'Rohan Deshmukh', 'IT'),
    ('20250802004', 'Kavya Nair', 'CSE'),
    ('20250802005', 'Siddharth Verma', 'ECE'),
    ('20250802006', 'Meera Iyer', 'IT');

INSERT INTO club_robotics (prn, student_name, branch) VALUES
    ('20250802002', 'Sneha Patil', 'CSE'),
    ('20250802005', 'Siddharth Verma', 'ECE'),
    ('20250802007', 'Omkar Joshi', 'MECH'),
    ('20250802008', 'Tanvi Shah', 'ECE'),
    ('20250802009', 'Varun Rao', 'MECH'),
    ('20250802010', 'Diya Kulkarni', 'CSE');

-- 2. ALTER both tables to track membership status and mark one inactive student
ALTER TABLE club_coding
    ADD COLUMN is_active BOOLEAN NOT NULL DEFAULT TRUE;

ALTER TABLE club_robotics
    ADD COLUMN is_active BOOLEAN NOT NULL DEFAULT TRUE;

UPDATE club_robotics
SET is_active = FALSE
WHERE prn = '20250802009';

-- 3. UNION: unique list of all active club members across both clubs
SELECT prn, student_name, branch FROM club_coding WHERE is_active = TRUE
UNION
SELECT prn, student_name, branch FROM club_robotics WHERE is_active = TRUE
ORDER BY prn;

-- 4. UNION ALL: preserves duplicates and tags source club for participation tracking
SELECT prn, student_name, branch, 'Coding' AS club_name FROM club_coding WHERE is_active = TRUE
UNION ALL
SELECT prn, student_name, branch, 'Robotics' AS club_name FROM club_robotics WHERE is_active = TRUE
ORDER BY prn, club_name;

-- 5. INTERSECT (MySQL 8.0.31+): active students enrolled in BOTH clubs
SELECT prn, student_name, branch FROM club_coding WHERE is_active = TRUE
INTERSECT
SELECT prn, student_name, branch FROM club_robotics WHERE is_active = TRUE
ORDER BY prn;

-- 6. EXCEPT (MySQL 8.0.31+): active students ONLY in Coding (not in Robotics)
SELECT prn, student_name, branch FROM club_coding WHERE is_active = TRUE
EXCEPT
SELECT prn, student_name, branch FROM club_robotics WHERE is_active = TRUE
ORDER BY prn;

-- 7. Materialize unified roster from UNION and sync incoming signups via Upsert
CREATE TABLE master_club_roster (
    prn VARCHAR(15) PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    branch VARCHAR(10) NOT NULL,
    clubs_joined TINYINT NOT NULL DEFAULT 1
) ENGINE=InnoDB;

INSERT INTO master_club_roster (prn, student_name, branch, clubs_joined)
SELECT prn, student_name, branch, COUNT(*) AS clubs_joined
FROM (
    SELECT prn, student_name, branch FROM club_coding WHERE is_active = TRUE
    UNION ALL
    SELECT prn, student_name, branch FROM club_robotics WHERE is_active = TRUE
) AS combined
GROUP BY prn, student_name, branch;

-- Stage new signups and merge into master_club_roster
CREATE TABLE staging_new_signups (
    prn VARCHAR(15) PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    branch VARCHAR(10) NOT NULL
) ENGINE=InnoDB;

INSERT INTO staging_new_signups (prn, student_name, branch) VALUES
    ('20250802001', 'Aarav Kulkarni', 'CSE'),
    ('20250802011', 'Nikhil Pawar', 'CSE'),
    ('20250802012', 'Riya Deshpande', 'IT'),
    ('20250802003', 'Rohan Deshmukh', 'IT'),
    ('20250802013', 'Pranav Gokhale', 'ECE');

INSERT INTO master_club_roster (prn, student_name, branch, clubs_joined)
SELECT s.prn, s.student_name, s.branch, 1
FROM staging_new_signups s
ON DUPLICATE KEY UPDATE
    clubs_joined = master_club_roster.clubs_joined + 1;

-- 8. DELETE inactive records from source and drop staging table
DELETE FROM club_robotics WHERE is_active = FALSE;
DROP TABLE IF EXISTS staging_new_signups;

-- 9. Verify final master roster
SELECT * FROM master_club_roster ORDER BY clubs_joined DESC, prn ASC;
