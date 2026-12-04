-- Topic: Integrity Constraints (NOT NULL, UNIQUE, DEFAULT, CHECK)
-- Concepts: Column-level vs Table-level constraints, Composite UNIQUE,
--                   Named CHECK constraints (enforced in MySQL 8.0.16+),
--                   Inspecting constraints via INFORMATION_SCHEMA


CREATE DATABASE IF NOT EXISTS uni_mysql_ddl;
USE uni_mysql_ddl;

DROP TABLE IF EXISTS library_members;

CREATE TABLE library_members (
    member_id INT AUTO_INCREMENT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    email VARCHAR(100) NOT NULL UNIQUE,
    phone_number CHAR(10) NOT NULL,
    age TINYINT NOT NULL,
    membership_tier ENUM('STUDENT', 'FACULTY', 'EXTERNAL') NOT NULL DEFAULT 'STUDENT',
    books_borrowed TINYINT NOT NULL DEFAULT 0,
    max_books_allowed TINYINT NOT NULL DEFAULT 3,
    joined_on DATE NOT NULL DEFAULT (CURRENT_DATE),

    -- Composite UNIQUE: prevents duplicate phone + tier registration
    CONSTRAINT uq_member_phone_tier UNIQUE (phone_number, membership_tier),

    -- Named CHECK constraints
    CONSTRAINT chk_member_age CHECK (age >= 16 AND age <= 100),
    CONSTRAINT chk_books_non_negative CHECK (books_borrowed >= 0),
    CONSTRAINT chk_borrow_limit CHECK (books_borrowed <= max_books_allowed)
) ENGINE=InnoDB;

-- 1. Valid insertions (testing DEFAULT values and CHECK boundaries)
INSERT INTO library_members (full_name, email, phone_number, age) VALUES
    ('Aditi Sharma', 'aditi.sharma@college.edu', '9876543210', 19);

INSERT INTO library_members (
    full_name, email, phone_number, age, membership_tier, books_borrowed, max_books_allowed
) VALUES
    ('Prof. Rajesh Nair', 'rajesh.nair@college.edu', '9123456780', 42, 'FACULTY', 4, 10),
    ('Siddharth Verma', 'siddharth.v@college.edu', '9988776655', 20, 'STUDENT', 2, 3);

SELECT * FROM library_members;

-- 2. Inspect active constraints from MySQL metadata catalog
SELECT CONSTRAINT_NAME, CONSTRAINT_TYPE
FROM INFORMATION_SCHEMA.TABLE_CONSTRAINTS
WHERE TABLE_SCHEMA = 'uni_mysql_ddl'
  AND TABLE_NAME = 'library_members';

-- 3. Constraint violation examples (uncomment to test enforcement)
-- Fails chk_member_age (age < 16)
-- INSERT INTO library_members (full_name, email, phone_number, age)
-- VALUES ('Young Reader', 'young@college.edu', '9000000001', 12);

-- Fails chk_borrow_limit (books_borrowed > max_books_allowed)
-- INSERT INTO library_members (full_name, email, phone_number, age, books_borrowed, max_books_allowed)
-- VALUES ('Over Limit', 'limit@college.edu', '9000000002', 21, 5, 3);

-- Fails UNIQUE constraint on email
-- INSERT INTO library_members (full_name, email, phone_number, age)
-- VALUES ('Duplicate Email', 'aditi.sharma@college.edu', '9000000003', 20);
