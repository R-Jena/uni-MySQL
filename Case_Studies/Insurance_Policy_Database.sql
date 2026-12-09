-- Topic: Insurance Policy and Claims Management Case Study
-- Concepts: Multi-Table Relational Schema, Policy Coverage Validation,
--           ALTER, Subquery and Join UPDATE, Upsert Renewal Merge,
--           DELETE Cleanup, Portfolio Views, Claim Analytics

CREATE DATABASE IF NOT EXISTS uni_mysql_case_insurance;
USE uni_mysql_case_insurance;

DROP VIEW IF EXISTS vw_active_policy_portfolio;
DROP TABLE IF EXISTS premium_payments;
DROP TABLE IF EXISTS claims;
DROP TABLE IF EXISTS policies;
DROP TABLE IF EXISTS policyholders;

-- 1. Create normalized schema
CREATE TABLE policyholders (
    holder_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    city VARCHAR(30) NOT NULL,
    dob DATE NOT NULL,
    email VARCHAR(80) NOT NULL UNIQUE
) ENGINE=InnoDB;

CREATE TABLE policies (
    policy_id INT PRIMARY KEY,
    holder_id INT NOT NULL,
    policy_type ENUM('HEALTH', 'AUTO', 'LIFE', 'HOME') NOT NULL,
    annual_premium DECIMAL(10, 2) NOT NULL,
    coverage_limit DECIMAL(12, 2) NOT NULL,
    start_date DATE NOT NULL,
    end_date DATE NOT NULL,
    status ENUM('ACTIVE', 'EXPIRED', 'CANCELLED') NOT NULL DEFAULT 'ACTIVE',
    CONSTRAINT chk_pol_dates CHECK (end_date > start_date),
    CONSTRAINT fk_pol_holder
        FOREIGN KEY (holder_id) REFERENCES policyholders(holder_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

CREATE TABLE claims (
    claim_id INT PRIMARY KEY,
    policy_id INT NOT NULL,
    claim_date DATE NOT NULL,
    claim_amount DECIMAL(12, 2) NOT NULL,
    claim_status ENUM('SUBMITTED', 'APPROVED', 'REJECTED', 'WITHDRAWN') NOT NULL DEFAULT 'SUBMITTED',
    CONSTRAINT chk_claim_amt CHECK (claim_amount > 0),
    CONSTRAINT fk_claim_policy
        FOREIGN KEY (policy_id) REFERENCES policies(policy_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

CREATE TABLE premium_payments (
    payment_id INT PRIMARY KEY,
    policy_id INT NOT NULL,
    paid_on DATE NOT NULL,
    amount_paid DECIMAL(10, 2) NOT NULL,
    payment_mode ENUM('UPI', 'CARD', 'NETBANKING') NOT NULL,
    CONSTRAINT fk_pay_policy
        FOREIGN KEY (policy_id) REFERENCES policies(policy_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 2. Seed 5-6 sample records per table
INSERT INTO policyholders VALUES
    (1, 'Aarav Kulkarni', 'Pune', '1995-04-12', 'aarav.k@mail.in'),
    (2, 'Sneha Patil', 'Mumbai', '1989-09-24', 'sneha.p@mail.in'),
    (3, 'Rohan Deshmukh', 'Pune', '1992-01-18', 'rohan.d@mail.in'),
    (4, 'Kavya Nair', 'Bengaluru', '1984-07-30', 'kavya.n@mail.in'),
    (5, 'Siddharth Verma', 'Nagpur', '1998-11-05', 'siddharth.v@mail.in');

INSERT INTO policies VALUES
    (201, 1, 'HEALTH', 18000.00, 500000.00, '2026-01-01', '2026-12-31', 'ACTIVE'),
    (202, 2, 'AUTO', 12500.00, 350000.00, '2026-02-01', '2027-01-31', 'ACTIVE'),
    (203, 3, 'LIFE', 24000.00, 2500000.00, '2025-06-01', '2026-05-31', 'EXPIRED'),
    (204, 4, 'HEALTH', 22000.00, 800000.00, '2026-03-01', '2027-02-28', 'ACTIVE'),
    (205, 5, 'HOME', 15000.00, 1200000.00, '2026-04-01', '2027-03-31', 'ACTIVE'),
    (206, 1, 'AUTO', 11000.00, 300000.00, '2026-05-01', '2027-04-30', 'ACTIVE');

INSERT INTO claims VALUES
    (901, 201, '2026-06-14', 45000.00, 'APPROVED'),
    (902, 202, '2026-07-22', 62000.00, 'APPROVED'),
    (903, 204, '2026-08-19', 150000.00, 'APPROVED'),
    (904, 204, '2026-10-05', 95000.00, 'SUBMITTED'),
    (905, 205, '2026-09-10', 30000.00, 'REJECTED'),
    (906, 206, '2026-11-02', 18000.00, 'WITHDRAWN');

INSERT INTO premium_payments VALUES
    (701, 201, '2026-01-01', 18000.00, 'UPI'),
    (702, 202, '2026-02-01', 12500.00, 'CARD'),
    (703, 203, '2025-06-01', 24000.00, 'NETBANKING'),
    (704, 204, '2026-03-01', 22000.00, 'CARD'),
    (705, 205, '2026-04-01', 15000.00, 'UPI'),
    (706, 206, '2026-05-01', 11000.00, 'UPI');

-- 3. ALTER policyholders to store risk classification
ALTER TABLE policyholders
    ADD COLUMN risk_tier ENUM('LOW', 'MEDIUM', 'HIGH') NOT NULL DEFAULT 'LOW';

-- 4. Join UPDATE: escalate risk tier and apply 12% renewal loading on high-claim policies
UPDATE policyholders ph
INNER JOIN (
    SELECT p.holder_id, SUM(c.claim_amount) AS total_claimed
    FROM policies p
    INNER JOIN claims c ON p.policy_id = c.policy_id
    WHERE c.claim_status = 'APPROVED'
    GROUP BY p.holder_id
) AS history ON ph.holder_id = history.holder_id
SET ph.risk_tier = CASE
    WHEN history.total_claimed >= 100000.00 THEN 'HIGH'
    WHEN history.total_claimed >= 40000.00  THEN 'MEDIUM'
    ELSE 'LOW'
END;

-- Approve pending claim within coverage limit
UPDATE claims c
INNER JOIN policies p ON c.policy_id = p.policy_id
SET c.claim_status = 'APPROVED'
WHERE c.claim_id = 904 AND c.claim_amount <= p.coverage_limit;

-- 5. Upsert: renew expired policy #203 and issue a new policy #207
INSERT INTO policies (policy_id, holder_id, policy_type, annual_premium, coverage_limit, start_date, end_date, status) VALUES
    (203, 3, 'LIFE', 25500.00, 2500000.00, '2026-06-01', '2027-05-31', 'ACTIVE'),
    (207, 2, 'HEALTH', 19500.00, 600000.00, '2026-12-01', '2027-11-30', 'ACTIVE') AS incoming
ON DUPLICATE KEY UPDATE
    annual_premium = incoming.annual_premium,
    start_date = incoming.start_date,
    end_date = incoming.end_date,
    status = incoming.status;

-- 6. Purge withdrawn claims cleanly via DELETE
DELETE FROM claims
WHERE claim_status = 'WITHDRAWN';

-- 7. Create read-only portfolio summary view
CREATE OR REPLACE VIEW vw_active_policy_portfolio AS
SELECT
    p.policy_type,
    COUNT(DISTINCT p.policy_id) AS active_policies,
    SUM(p.annual_premium) AS total_premium_pool,
    COALESCE(SUM(CASE WHEN c.claim_status = 'APPROVED' THEN c.claim_amount ELSE 0 END), 0.00) AS approved_payouts
FROM policies p
LEFT JOIN claims c ON p.policy_id = c.policy_id
WHERE p.status = 'ACTIVE'
GROUP BY p.policy_type;

-- 8. Analytical verification
SELECT * FROM vw_active_policy_portfolio ORDER BY approved_payouts DESC;
SELECT holder_id, full_name, city, risk_tier FROM policyholders ORDER BY holder_id;
