-- Topic: Electricity Billing System — Normalized Schema DDL
-- Concepts: InnoDB Relational Schema, CHECK and FK Constraints, Generated Columns,
--           ALTER TABLE Schema Evolution, Composite Secondary Indexes

CREATE DATABASE IF NOT EXISTS uni_mysql_electricity_billing;
USE uni_mysql_electricity_billing;

DROP VIEW IF EXISTS vw_city_revenue_summary;
DROP VIEW IF EXISTS vw_consumer_billing_ledger;
DROP TABLE IF EXISTS monthly_billing_kpi;
DROP TABLE IF EXISTS billing_audit_log;
DROP TABLE IF EXISTS payments;
DROP TABLE IF EXISTS bills;
DROP TABLE IF EXISTS meter_readings;
DROP TABLE IF EXISTS meters;
DROP TABLE IF EXISTS consumers;
DROP TABLE IF EXISTS tariff_plans;

-- 1. Progressive slab tariff plans by connection category
CREATE TABLE tariff_plans (
    tariff_id INT PRIMARY KEY,
    category ENUM('DOMESTIC', 'COMMERCIAL', 'INDUSTRIAL', 'AGRICULTURAL', 'EV_CHARGING') NOT NULL UNIQUE,
    rate_slab_1 DECIMAL(6, 2) NOT NULL,   -- 0 to 100 kWh
    rate_slab_2 DECIMAL(6, 2) NOT NULL,   -- 101 to 300 kWh
    rate_slab_3 DECIMAL(6, 2) NOT NULL,   -- Above 300 kWh
    fixed_charge DECIMAL(8, 2) NOT NULL,
    late_fee_pct DECIMAL(4, 2) NOT NULL DEFAULT 5.00,
    CONSTRAINT chk_tariff_rates CHECK (rate_slab_1 > 0 AND rate_slab_2 >= rate_slab_1 AND rate_slab_3 >= rate_slab_2)
) ENGINE=InnoDB;

-- 2. Registered electricity consumers
CREATE TABLE consumers (
    consumer_id INT PRIMARY KEY,
    full_name VARCHAR(60) NOT NULL,
    email VARCHAR(80) NOT NULL UNIQUE,
    phone CHAR(10) NOT NULL UNIQUE,
    city VARCHAR(30) NOT NULL,
    tariff_id INT NOT NULL,
    connection_status ENUM('ACTIVE', 'DISCONNECTED', 'PENDING') NOT NULL DEFAULT 'ACTIVE',
    registered_on DATE NOT NULL,
    CONSTRAINT fk_cons_tariff
        FOREIGN KEY (tariff_id) REFERENCES tariff_plans(tariff_id)
        ON UPDATE CASCADE
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- 3. Physical smart meters (1:1 active mapping per consumer)
CREATE TABLE meters (
    meter_id INT PRIMARY KEY,
    meter_no VARCHAR(20) NOT NULL UNIQUE,
    consumer_id INT NOT NULL UNIQUE,
    install_date DATE NOT NULL,
    last_reading_kwh INT NOT NULL DEFAULT 0,
    meter_status ENUM('OPERATIONAL', 'FAULTY', 'REPLACED') NOT NULL DEFAULT 'OPERATIONAL',
    CONSTRAINT chk_meter_kwh CHECK (last_reading_kwh >= 0),
    CONSTRAINT fk_meter_consumer
        FOREIGN KEY (consumer_id) REFERENCES consumers(consumer_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 4. Monthly meter readings with STORED generated units_consumed
CREATE TABLE meter_readings (
    reading_id INT AUTO_INCREMENT PRIMARY KEY,
    meter_id INT NOT NULL,
    billing_month CHAR(7) NOT NULL,
    prev_kwh INT NOT NULL,
    curr_kwh INT NOT NULL,
    units_consumed INT
        GENERATED ALWAYS AS (curr_kwh - prev_kwh) STORED,
    reading_date DATE NOT NULL,
    CONSTRAINT uq_meter_month UNIQUE (meter_id, billing_month),
    CONSTRAINT chk_reading_monotonic CHECK (curr_kwh >= prev_kwh),
    CONSTRAINT fk_mr_meter
        FOREIGN KEY (meter_id) REFERENCES meters(meter_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 5. Generated electricity bills with STORED generated total_amount
CREATE TABLE bills (
    bill_id INT AUTO_INCREMENT PRIMARY KEY,
    reading_id INT NOT NULL UNIQUE,
    consumer_id INT NOT NULL,
    billing_month CHAR(7) NOT NULL,
    units_billed INT NOT NULL,
    energy_charge DECIMAL(10, 2) NOT NULL,
    fixed_charge DECIMAL(8, 2) NOT NULL,
    tax_amount DECIMAL(10, 2) NOT NULL,
    late_fee DECIMAL(10, 2) NOT NULL DEFAULT 0.00,
    total_amount DECIMAL(12, 2)
        GENERATED ALWAYS AS (ROUND(energy_charge + fixed_charge + tax_amount + late_fee, 2)) STORED,
    due_date DATE NOT NULL,
    bill_status ENUM('UNPAID', 'PARTIAL', 'PAID', 'OVERDUE', 'VOID') NOT NULL DEFAULT 'UNPAID',
    CONSTRAINT fk_bill_reading
        FOREIGN KEY (reading_id) REFERENCES meter_readings(reading_id)
        ON DELETE RESTRICT,
    CONSTRAINT fk_bill_consumer
        FOREIGN KEY (consumer_id) REFERENCES consumers(consumer_id)
        ON DELETE RESTRICT
) ENGINE=InnoDB;

-- 6. Consumer bill payments (supports split/partial payments)
CREATE TABLE payments (
    payment_id INT AUTO_INCREMENT PRIMARY KEY,
    bill_id INT NOT NULL,
    paid_amount DECIMAL(10, 2) NOT NULL,
    payment_mode ENUM('UPI', 'CARD', 'NETBANKING', 'CASH') NOT NULL,
    paid_on DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP,
    txn_ref VARCHAR(30) NOT NULL UNIQUE,
    CONSTRAINT chk_paid_positive CHECK (paid_amount > 0.00),
    CONSTRAINT fk_pay_bill
        FOREIGN KEY (bill_id) REFERENCES bills(bill_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

-- 7. System audit log for readings, penalties, and settlements
CREATE TABLE billing_audit_log (
    audit_id INT AUTO_INCREMENT PRIMARY KEY,
    entity_type VARCHAR(20) NOT NULL,
    entity_id INT NOT NULL,
    action_desc VARCHAR(120) NOT NULL,
    logged_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

-- 8. Schema evolution via ALTER: sanctioned load capacity and query optimization indexes
ALTER TABLE consumers
    ADD COLUMN sanctioned_load_kw DECIMAL(5, 2) NOT NULL DEFAULT 3.00 AFTER tariff_id,
    ADD INDEX idx_consumers_city_status (city, connection_status);

ALTER TABLE bills
    ADD INDEX idx_bills_status_due (bill_status, due_date),
    ADD INDEX idx_bills_consumer_month (consumer_id, billing_month);

SHOW TABLES;
