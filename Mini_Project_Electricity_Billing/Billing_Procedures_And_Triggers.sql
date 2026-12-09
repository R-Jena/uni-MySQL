-- Topic: Electricity Billing System — UDFs, Triggers, Procedures, and Settlements
-- Concepts: Progressive Slab UDF, BEFORE/AFTER Triggers with SIGNAL,
--           Transactional Stored Procedures with FOR UPDATE, Cursor Overdue Engine,
--           Upsert Bill Regeneration, Audit Logging, Idempotent Execution

USE uni_mysql_electricity_billing;

DROP TRIGGER IF EXISTS trg_payment_after_insert;
DROP TRIGGER IF EXISTS trg_reading_after_insert;
DROP TRIGGER IF EXISTS trg_reading_before_insert;
DROP PROCEDURE IF EXISTS sp_apply_overdue_penalties;
DROP PROCEDURE IF EXISTS sp_record_payment;
DROP PROCEDURE IF EXISTS sp_generate_bill;
DROP FUNCTION IF EXISTS fn_compute_energy_charge;

-- Reset generated billing artifacts so this script is safely re-runnable
DELETE FROM billing_audit_log;
DELETE FROM payments;
DELETE FROM bills;
DELETE FROM meter_readings WHERE reading_id >= 8;
UPDATE meters SET last_reading_kwh = 890 WHERE meter_id = 202;
ALTER TABLE bills AUTO_INCREMENT = 1;
ALTER TABLE payments AUTO_INCREMENT = 1;
ALTER TABLE billing_audit_log AUTO_INCREMENT = 1;

DELIMITER //

-- 1. UDF: calculate progressive slab energy charge for given kWh units and tariff plan
CREATE FUNCTION fn_compute_energy_charge(
    p_units INT,
    p_tariff_id INT
)
RETURNS DECIMAL(10, 2)
READS SQL DATA
BEGIN
    DECLARE v_r1 DECIMAL(6, 2);
    DECLARE v_r2 DECIMAL(6, 2);
    DECLARE v_r3 DECIMAL(6, 2);
    DECLARE v_charge DECIMAL(10, 2) DEFAULT 0.00;

    SELECT rate_slab_1, rate_slab_2, rate_slab_3
    INTO v_r1, v_r2, v_r3
    FROM tariff_plans
    WHERE tariff_id = p_tariff_id;

    IF p_units <= 100 THEN
        SET v_charge = p_units * v_r1;
    ELSEIF p_units <= 300 THEN
        SET v_charge = (100 * v_r1) + ((p_units - 100) * v_r2);
    ELSE
        SET v_charge = (100 * v_r1) + (200 * v_r2) + ((p_units - 300) * v_r3);
    END IF;

    RETURN ROUND(v_charge, 2);
END //

-- 2. BEFORE INSERT trigger on meter_readings: validate operational status and monotonicity
CREATE TRIGGER trg_reading_before_insert
BEFORE INSERT ON meter_readings
FOR EACH ROW
BEGIN
    DECLARE v_status VARCHAR(15);

    SELECT meter_status INTO v_status
    FROM meters
    WHERE meter_id = NEW.meter_id;

    IF v_status <> 'OPERATIONAL' THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Cannot record reading for a non-operational meter';
    END IF;

    IF NEW.curr_kwh < NEW.prev_kwh THEN
        SIGNAL SQLSTATE '45000'
            SET MESSAGE_TEXT = 'Current meter reading cannot be lower than previous reading';
    END IF;
END //

-- 3. AFTER INSERT trigger on meter_readings: sync meter cursor and write audit log
CREATE TRIGGER trg_reading_after_insert
AFTER INSERT ON meter_readings
FOR EACH ROW
BEGIN
    UPDATE meters
    SET last_reading_kwh = NEW.curr_kwh
    WHERE meter_id = NEW.meter_id;

    INSERT INTO billing_audit_log (entity_type, entity_id, action_desc)
    VALUES ('READING', NEW.reading_id, CONCAT('Recorded ', NEW.curr_kwh - NEW.prev_kwh, ' kWh for ', NEW.billing_month));
END //

-- 4. AFTER INSERT trigger on payments: auto-transition bill_status (PARTIAL vs PAID)
CREATE TRIGGER trg_payment_after_insert
AFTER INSERT ON payments
FOR EACH ROW
BEGIN
    DECLARE v_total_due DECIMAL(12, 2);
    DECLARE v_total_paid DECIMAL(12, 2);

    SELECT total_amount INTO v_total_due
    FROM bills
    WHERE bill_id = NEW.bill_id;

    SELECT COALESCE(SUM(paid_amount), 0.00) INTO v_total_paid
    FROM payments
    WHERE bill_id = NEW.bill_id;

    UPDATE bills
    SET bill_status = IF(v_total_paid >= v_total_due, 'PAID', 'PARTIAL')
    WHERE bill_id = NEW.bill_id;

    INSERT INTO billing_audit_log (entity_type, entity_id, action_desc)
    VALUES ('PAYMENT', NEW.payment_id, CONCAT('Received ', NEW.paid_amount, ' via ', NEW.payment_mode, ' for Bill #', NEW.bill_id));
END //

-- 5. Stored Procedure: generate or refresh a bill from a meter_reading via Upsert
CREATE PROCEDURE sp_generate_bill(
    IN  p_reading_id INT,
    OUT p_bill_id    INT
)
BEGIN
    DECLARE v_consumer_id INT;
    DECLARE v_tariff_id INT;
    DECLARE v_month CHAR(7);
    DECLARE v_units INT;
    DECLARE v_reading_date DATE;
    DECLARE v_energy DECIMAL(10, 2);
    DECLARE v_fixed DECIMAL(8, 2);
    DECLARE v_tax DECIMAL(10, 2);

    SELECT m.consumer_id, c.tariff_id, mr.billing_month, mr.units_consumed, mr.reading_date
    INTO v_consumer_id, v_tariff_id, v_month, v_units, v_reading_date
    FROM meter_readings mr
    INNER JOIN meters m ON mr.meter_id = m.meter_id
    INNER JOIN consumers c ON m.consumer_id = c.consumer_id
    WHERE mr.reading_id = p_reading_id;

    SELECT fixed_charge INTO v_fixed
    FROM tariff_plans
    WHERE tariff_id = v_tariff_id;

    SET v_energy = fn_compute_energy_charge(v_units, v_tariff_id);
    SET v_tax = ROUND((v_energy + v_fixed) * 0.05, 2);

    INSERT INTO bills (
        reading_id, consumer_id, billing_month, units_billed,
        energy_charge, fixed_charge, tax_amount, due_date
    ) VALUES (
        p_reading_id, v_consumer_id, v_month, v_units,
        v_energy, v_fixed, v_tax, DATE_ADD(v_reading_date, INTERVAL 15 DAY)
    ) AS incoming
    ON DUPLICATE KEY UPDATE
        units_billed = incoming.units_billed,
        energy_charge = incoming.energy_charge,
        fixed_charge = incoming.fixed_charge,
        tax_amount = incoming.tax_amount;

    SELECT bill_id INTO p_bill_id
    FROM bills
    WHERE reading_id = p_reading_id;
END //

-- 6. Stored Procedure: atomic payment capture with row locking and overpayment guard
CREATE PROCEDURE sp_record_payment(
    IN  p_bill_id INT,
    IN  p_amount  DECIMAL(10, 2),
    IN  p_mode    VARCHAR(15),
    IN  p_txn_ref VARCHAR(30),
    OUT p_status  VARCHAR(60)
)
BEGIN
    DECLARE v_total_due DECIMAL(12, 2);
    DECLARE v_already_paid DECIMAL(12, 2);
    DECLARE v_bill_status VARCHAR(15);

    START TRANSACTION;

    SELECT total_amount, bill_status INTO v_total_due, v_bill_status
    FROM bills
    WHERE bill_id = p_bill_id
    FOR UPDATE;

    SELECT COALESCE(SUM(paid_amount), 0.00) INTO v_already_paid
    FROM payments
    WHERE bill_id = p_bill_id;

    IF v_bill_status IN ('PAID', 'VOID') THEN
        ROLLBACK;
        SET p_status = 'REJECTED: Bill already settled or void';
    ELSEIF p_amount <= 0.00 OR (v_already_paid + p_amount) > v_total_due THEN
        ROLLBACK;
        SET p_status = 'REJECTED: Invalid or excess payment amount';
    ELSE
        INSERT INTO payments (bill_id, paid_amount, payment_mode, txn_ref)
        VALUES (p_bill_id, p_amount, p_mode, p_txn_ref);

        COMMIT;
        SET p_status = 'SUCCESS: Payment recorded';
    END IF;
END //

-- 7. Stored Procedure with Cursor: flag overdue bills and apply tariff late fee percentage
CREATE PROCEDURE sp_apply_overdue_penalties(
    IN  p_as_of_date    DATE,
    OUT p_flagged_count INT
)
BEGIN
    DECLARE v_done TINYINT DEFAULT 0;
    DECLARE v_bill_id INT;
    DECLARE v_energy DECIMAL(10, 2);
    DECLARE v_fixed DECIMAL(8, 2);
    DECLARE v_late_pct DECIMAL(4, 2);
    DECLARE v_penalty DECIMAL(10, 2);

    DECLARE cur_overdue CURSOR FOR
        SELECT b.bill_id, b.energy_charge, b.fixed_charge, tp.late_fee_pct
        FROM bills b
        INNER JOIN consumers c ON b.consumer_id = c.consumer_id
        INNER JOIN tariff_plans tp ON c.tariff_id = tp.tariff_id
        WHERE b.bill_status IN ('UNPAID', 'PARTIAL')
          AND b.due_date < p_as_of_date
          AND b.late_fee = 0.00;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    SET p_flagged_count = 0;

    OPEN cur_overdue;

    penalty_loop: LOOP
        FETCH cur_overdue INTO v_bill_id, v_energy, v_fixed, v_late_pct;
        IF v_done = 1 THEN
            LEAVE penalty_loop;
        END IF;

        SET v_penalty = ROUND((v_energy + v_fixed) * (v_late_pct / 100), 2);

        UPDATE bills
        SET late_fee = v_penalty,
            bill_status = 'OVERDUE'
        WHERE bill_id = v_bill_id;

        INSERT INTO billing_audit_log (entity_type, entity_id, action_desc)
        VALUES ('BILL', v_bill_id, CONCAT('Applied overdue penalty of ', v_penalty));

        SET p_flagged_count = p_flagged_count + 1;
    END LOOP;

    CLOSE cur_overdue;
END //

DELIMITER ;

-- 8. Execute full billing workflow against seeded readings + 1 live trigger reading
CALL sp_generate_bill(1, @b1);
CALL sp_generate_bill(2, @b2);
CALL sp_generate_bill(3, @b3);
CALL sp_generate_bill(4, @b4);
CALL sp_generate_bill(5, @b5);
CALL sp_generate_bill(6, @b6);
CALL sp_generate_bill(7, @b7);

-- Live December reading fires BEFORE INSERT + AFTER INSERT triggers automatically
INSERT INTO meter_readings (reading_id, meter_id, billing_month, prev_kwh, curr_kwh, reading_date)
VALUES (8, 202, '2026-12', 890, 1035, '2026-12-09');

CALL sp_generate_bill(8, @b8);

-- Settle bills: full settlements (@b1, @b3, @b4) and partial settlement (@b7)
SELECT total_amount INTO @amt1 FROM bills WHERE bill_id = @b1;
SELECT total_amount INTO @amt3 FROM bills WHERE bill_id = @b3;
SELECT total_amount INTO @amt4 FROM bills WHERE bill_id = @b4;

CALL sp_record_payment(@b1, @amt1, 'UPI', 'TXN-2026-1001', @p1_msg);
CALL sp_record_payment(@b3, @amt3, 'CARD', 'TXN-2026-1002', @p3_msg);
CALL sp_record_payment(@b4, @amt4, 'NETBANKING', 'TXN-2026-1003', @p4_msg);
CALL sp_record_payment(@b7, 1500.00, 'UPI', 'TXN-2026-1004', @p7_msg);

-- Rejected overpayment test on already-paid bill @b1
CALL sp_record_payment(@b1, 100.00, 'CASH', 'TXN-2026-FAIL', @pfail_msg);

-- Run overdue penalty sweep as of 2026-12-09 (flags unpaid/partial October bills @b6 and @b7)
CALL sp_apply_overdue_penalties('2026-12-09', @overdue_flagged);

SELECT @p1_msg AS bill1_pay, @p7_msg AS bill7_partial, @pfail_msg AS guard_test, @overdue_flagged AS overdue_bills_flagged;

-- 9. Verify generated bills, payments, and audit trail
SELECT bill_id, consumer_id, billing_month, units_billed, energy_charge, tax_amount, late_fee, total_amount, due_date, bill_status
FROM bills
ORDER BY bill_id;

SELECT * FROM billing_audit_log ORDER BY audit_id;
