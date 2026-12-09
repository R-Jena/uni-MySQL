-- Topic: Electricity Billing System — Initial Seed Data and DML Lifecycle
-- Concepts: Idempotent Reset, Multi-Row INSERT, Conditional UPDATE,
--           Upsert Tariff Revision, Controlled DELETE of Cancelled Drafts

USE uni_mysql_electricity_billing;

-- Clean existing rows in reverse dependency order for repeatable seeding
DELETE FROM billing_audit_log;
DELETE FROM payments;
DELETE FROM bills;
DELETE FROM meter_readings;
DELETE FROM meters;
DELETE FROM consumers;
DELETE FROM tariff_plans;

ALTER TABLE meter_readings AUTO_INCREMENT = 1;
ALTER TABLE bills AUTO_INCREMENT = 1;
ALTER TABLE payments AUTO_INCREMENT = 1;
ALTER TABLE billing_audit_log AUTO_INCREMENT = 1;

-- 1. Seed 5 tariff categories
INSERT INTO tariff_plans (tariff_id, category, rate_slab_1, rate_slab_2, rate_slab_3, fixed_charge, late_fee_pct) VALUES
    (1, 'DOMESTIC', 4.50, 6.80, 9.20, 120.00, 5.00),
    (2, 'COMMERCIAL', 7.50, 9.50, 11.80, 350.00, 7.50),
    (3, 'INDUSTRIAL', 8.20, 10.40, 12.60, 800.00, 8.00),
    (4, 'AGRICULTURAL', 2.50, 3.50, 4.50, 75.00, 2.00),
    (5, 'EV_CHARGING', 6.00, 7.20, 8.50, 250.00, 5.00);

-- 2. Seed 6 consumers (plus 1 pending test draft to demonstrate cleanup DELETE)
INSERT INTO consumers (consumer_id, full_name, email, phone, city, tariff_id, connection_status, registered_on) VALUES
    (101, 'Aarav Kulkarni', 'aarav.k@grid.in', '9876500101', 'Pune', 1, 'ACTIVE', '2024-03-10'),
    (102, 'Sneha Patil', 'sneha.p@grid.in', '9876500102', 'Pune', 1, 'ACTIVE', '2024-06-18'),
    (103, 'Rohan Deshmukh', 'rohan.cafe@grid.in', '9876500103', 'Mumbai', 2, 'ACTIVE', '2023-11-05'),
    (104, 'Kavya Nair', 'kavya.works@grid.in', '9876500104', 'Pune', 3, 'ACTIVE', '2023-08-22'),
    (105, 'Siddharth Verma', 'siddharth.v@grid.in', '9876500105', 'Nagpur', 1, 'ACTIVE', '2025-01-14'),
    (106, 'Meera Iyer', 'meera.textiles@grid.in', '9876500106', 'Mumbai', 2, 'ACTIVE', '2024-09-01'),
    (107, 'Cancelled Applicant', 'cancel.test@grid.in', '9876500107', 'Nashik', 1, 'PENDING', '2026-11-20');

-- 3. Conditional UPDATE: assign realistic sanctioned load limits by tariff type
UPDATE consumers
SET sanctioned_load_kw = CASE tariff_id
    WHEN 3 THEN 25.00
    WHEN 2 THEN 10.00
    ELSE 3.00
END;

-- 4. Upsert tariff revision (adjust EV_CHARGING fixed charge) and remove pending draft consumer
INSERT INTO tariff_plans (tariff_id, category, rate_slab_1, rate_slab_2, rate_slab_3, fixed_charge, late_fee_pct)
VALUES (5, 'EV_CHARGING', 6.00, 7.20, 8.50, 220.00, 4.00) AS incoming
ON DUPLICATE KEY UPDATE
    fixed_charge = incoming.fixed_charge,
    late_fee_pct = incoming.late_fee_pct;

DELETE FROM consumers
WHERE connection_status = 'PENDING';

-- 5. Seed 6 operational smart meters
INSERT INTO meters (meter_id, meter_no, consumer_id, install_date, last_reading_kwh, meter_status) VALUES
    (201, 'MTR-PNQ-001', 101, '2024-03-12', 1520, 'OPERATIONAL'),
    (202, 'MTR-PNQ-002', 102, '2024-06-20', 890, 'OPERATIONAL'),
    (203, 'MTR-BOM-003', 103, '2023-11-08', 4860, 'OPERATIONAL'),
    (204, 'MTR-PNQ-004', 104, '2023-08-25', 12650, 'OPERATIONAL'),
    (205, 'MTR-NGP-005', 105, '2025-01-16', 850, 'OPERATIONAL'),
    (206, 'MTR-BOM-006', 106, '2024-09-03', 3420, 'OPERATIONAL');

-- 6. Seed 6 monthly meter readings across 2026-10 and 2026-11
INSERT INTO meter_readings (reading_id, meter_id, billing_month, prev_kwh, curr_kwh, reading_date) VALUES
    (1, 201, '2026-10', 1200, 1340, '2026-11-01'),
    (2, 201, '2026-11', 1340, 1520, '2026-12-01'),
    (3, 202, '2026-11', 800,  890,  '2026-12-01'),
    (4, 203, '2026-11', 4500, 4860, '2026-12-01'),
    (5, 204, '2026-11', 12000, 12650, '2026-12-01'),
    (6, 205, '2026-10', 600,  850,  '2026-11-01'),
    (7, 206, '2026-10', 3100, 3420, '2026-11-01');

-- 7. Verify seeded baseline
SELECT consumer_id, full_name, city, tariff_id, sanctioned_load_kw FROM consumers ORDER BY consumer_id;
SELECT reading_id, meter_id, billing_month, prev_kwh, curr_kwh, units_consumed, reading_date
FROM meter_readings
ORDER BY reading_id;
