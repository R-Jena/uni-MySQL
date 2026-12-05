-- Topic: Self Joins, Deduplication, and Cross Join Matrix Generation
-- Concepts: SELF JOIN (Hierarchy and Peer Comparison), Self-Join UPDATE and DELETE,
--           CROSS JOIN (Cartesian Product), ALTER, Matrix Table Materialization, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_joins;
USE uni_mysql_joins;

DROP TABLE IF EXISTS stock_matrix;
DROP TABLE IF EXISTS warehouse_zones;
DROP TABLE IF EXISTS product_models;
DROP TABLE IF EXISTS duplicate_contacts;
DROP TABLE IF EXISTS org_staff;

-- 1. Self-referencing employee hierarchy table (6 records)
CREATE TABLE org_staff (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    role_title VARCHAR(40) NOT NULL,
    manager_id INT NULL,
    salary DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_staff_manager
        FOREIGN KEY (manager_id) REFERENCES org_staff(emp_id)
        ON DELETE SET NULL
) ENGINE=InnoDB;

INSERT INTO org_staff (emp_id, emp_name, role_title, manager_id, salary) VALUES
    (1, 'Rajesh Nair', 'Engineering Director', NULL, 150000.00),
    (2, 'Priya Sharma', 'Backend Lead', 1, 110000.00),
    (3, 'Vikram Patil', 'Systems Lead', 1, 105000.00),
    (4, 'Aarav Kulkarni', 'Go Developer', 2, 85000.00),
    (5, 'Sneha Deshmukh', 'C++ Engineer', 3, 112000.00),
    (6, 'Rohan Joshi', 'Database Engineer', 2, 78000.00);

-- 2. ALTER org_staff to track salary review flags
ALTER TABLE org_staff
    ADD COLUMN review_flag VARCHAR(30) NOT NULL DEFAULT 'NORMAL';

-- 3. SELF JOIN: display each employee with their direct manager
SELECT
    e.emp_name AS employee,
    e.role_title,
    COALESCE(m.emp_name, 'Top Management') AS manager_name
FROM org_staff e
LEFT JOIN org_staff m ON e.manager_id = m.emp_id
ORDER BY e.emp_id;

-- 4. SELF JOIN (peer comparison): find employees earning more than their own manager
SELECT
    e.emp_name AS employee,
    e.salary AS employee_salary,
    m.emp_name AS manager,
    m.salary AS manager_salary
FROM org_staff e
INNER JOIN org_staff m ON e.manager_id = m.emp_id
WHERE e.salary > m.salary;

-- 5. Self-Join UPDATE: flag employees whose salary exceeds their direct manager
UPDATE org_staff e
INNER JOIN org_staff m ON e.manager_id = m.emp_id
SET e.review_flag = 'EXCEEDS_MANAGER'
WHERE e.salary > m.salary;

SELECT emp_id, emp_name, salary, review_flag FROM org_staff;

-- 6. Self-Join DELETE: deduplicate records keeping the earliest contact_id
CREATE TABLE duplicate_contacts (
    contact_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    email VARCHAR(100) NOT NULL
) ENGINE=InnoDB;

INSERT INTO duplicate_contacts (contact_id, full_name, email) VALUES
    (1, 'Karan Mehta', 'karan@example.com'),
    (2, 'Neha Kulkarni', 'neha@example.com'),
    (3, 'Karan Mehta', 'karan@example.com'),
    (4, 'Varun Iyer', 'varun@example.com'),
    (5, 'Neha Kulkarni', 'neha@example.com'),
    (6, 'Diya Shah', 'diya@example.com');

DELETE c1
FROM duplicate_contacts c1
INNER JOIN duplicate_contacts c2
    ON c1.email = c2.email
   AND c1.contact_id > c2.contact_id;

SELECT * FROM duplicate_contacts ORDER BY contact_id;

-- 7. CROSS JOIN: generate full Product x Warehouse allocation matrix (5 x 5)
CREATE TABLE product_models (
    model_code VARCHAR(10) PRIMARY KEY,
    model_name VARCHAR(40) NOT NULL
) ENGINE=InnoDB;

CREATE TABLE warehouse_zones (
    zone_code VARCHAR(10) PRIMARY KEY,
    city VARCHAR(30) NOT NULL
) ENGINE=InnoDB;

INSERT INTO product_models (model_code, model_name) VALUES
    ('KB-01', 'Mechanical Keyboard'),
    ('MS-02', 'Wireless Mouse'),
    ('MN-03', '27-Inch Monitor'),
    ('HB-04', 'USB-C Hub'),
    ('HD-05', 'NVMe Enclosure');

INSERT INTO warehouse_zones (zone_code, city) VALUES
    ('WEST-1', 'Pune'),
    ('WEST-2', 'Mumbai'),
    ('SOUTH-1', 'Bengaluru'),
    ('NORTH-1', 'Delhi'),
    ('EAST-1', 'Kolkata');

CREATE TABLE stock_matrix (
    model_code VARCHAR(10) NOT NULL,
    zone_code VARCHAR(10) NOT NULL,
    allocated_qty INT NOT NULL DEFAULT 0,
    PRIMARY KEY (model_code, zone_code)
) ENGINE=InnoDB;

INSERT INTO stock_matrix (model_code, zone_code, allocated_qty)
SELECT pm.model_code, wz.zone_code, 10
FROM product_models pm
CROSS JOIN warehouse_zones wz;

-- Remove restricted heavy-item allocation from a smaller regional zone
DELETE FROM stock_matrix
WHERE model_code = 'MN-03' AND zone_code = 'EAST-1';

SELECT COUNT(*) AS active_sku_zone_pairs FROM stock_matrix;
SELECT * FROM stock_matrix ORDER BY model_code, zone_code LIMIT 10;

-- Clean up temporary deduplication table
DROP TABLE IF EXISTS duplicate_contacts;
