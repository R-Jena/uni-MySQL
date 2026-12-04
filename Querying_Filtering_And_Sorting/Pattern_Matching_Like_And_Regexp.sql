-- Topic: Pattern Matching with LIKE and Regular Expressions
-- Concepts: LIKE Wildcards (% and _), ESCAPE Clause, NOT LIKE,
--           REGEXP, REGEXP_LIKE, Character Classes, Anchors (^ and $)

CREATE DATABASE IF NOT EXISTS uni_mysql_querying;
USE uni_mysql_querying;

DROP TABLE IF EXISTS customers;

-- 1. Create table and insert sample records
CREATE TABLE customers (
    cust_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    email VARCHAR(100) NOT NULL,
    phone VARCHAR(15) NOT NULL,
    promo_code VARCHAR(20) NOT NULL
) ENGINE=InnoDB;

INSERT INTO customers (cust_id, full_name, email, phone, promo_code) VALUES
    (1, 'Aditi Sharma', 'aditi.sharma@gmail.com', '9876543210', 'WELCOME10'),
    (2, 'Ankit Rao', 'ankit_rao@dypiu.ac.in', '9123456789', 'FLAT50%'),
    (3, 'Omkar Patil', 'omkar.patil@outlook.com', '8899776655', 'SAVE_20'),
    (4, 'Priya Joshi', 'priya.joshi@gmail.com', '7766554433', 'FESTIVE25'),
    (5, 'Ishan Mehta', 'ishan.m@company.org', '9988112233', 'NEW_USER'),
    (6, 'Kunal Shah', 'kunal.shah@gmail.com', '6543210987', 'VIP100');

-- 2. Prefix, suffix, and substring matching using %
SELECT full_name, email
FROM customers
WHERE full_name LIKE 'A%';

SELECT full_name, email
FROM customers
WHERE email LIKE '%@gmail.com';

-- 3. Single-character wildcard (_) for fixed-length matching
-- Matches names whose first name has exactly 5 characters before a space
SELECT full_name
FROM customers
WHERE full_name LIKE '_____ %';

-- 4. Negated pattern matching with NOT LIKE
SELECT full_name, email
FROM customers
WHERE email NOT LIKE '%@gmail.com';

-- 5. Escaping literal wildcard characters (% and _) using ESCAPE
SELECT full_name, promo_code
FROM customers
WHERE promo_code LIKE '%!%%' ESCAPE '!';

SELECT full_name, promo_code
FROM customers
WHERE promo_code LIKE '%!_%' ESCAPE '!';

-- 6. Regular expressions using REGEXP
-- Customers whose name starts with a vowel
SELECT full_name
FROM customers
WHERE full_name REGEXP '^[AEIOUaeiou]';

-- Customers with phone numbers starting with 9 or 8 and having exactly 10 digits
SELECT full_name, phone
FROM customers
WHERE phone REGEXP '^[89][0-9]{9}$';

-- 7. Case-sensitive regex match using REGEXP_LIKE (MySQL 8.0+)
SELECT full_name, promo_code
FROM customers
WHERE REGEXP_LIKE(promo_code, '^[A-Z]+[0-9]+$', 'c');
