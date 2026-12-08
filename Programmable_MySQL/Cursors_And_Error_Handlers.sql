-- Topic: Server-Side Cursors and Structured Exception Handling
-- Concepts: DECLARE CURSOR, CONTINUE HANDLER FOR NOT FOUND, OPEN/FETCH/CLOSE,
--           EXIT HANDLER FOR SQLEXCEPTION, GET DIAGNOSTICS,
--           ALTER, Iterative UPDATE, Upsert, DELETE, DROP PROCEDURE

CREATE DATABASE IF NOT EXISTS uni_mysql_programmable;
USE uni_mysql_programmable;

DROP PROCEDURE IF EXISTS sp_safe_insert_student_fee;
DROP PROCEDURE IF EXISTS sp_process_overdue_fees;
DROP TABLE IF EXISTS error_audit_log;
DROP TABLE IF EXISTS fee_reminders_log;
DROP TABLE IF EXISTS student_fees;

-- 1. Create InnoDB tables and seed 6 student fee records
CREATE TABLE student_fees (
    student_id INT PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    amount_due DECIMAL(10, 2) NOT NULL,
    due_date DATE NOT NULL,
    late_fee_applied DECIMAL(8, 2) NOT NULL DEFAULT 0.00,
    CONSTRAINT chk_fee_non_neg CHECK (amount_due >= 0.00)
) ENGINE=InnoDB;

CREATE TABLE fee_reminders_log (
    student_id INT PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    total_payable DECIMAL(10, 2) NOT NULL,
    reminder_tier ENUM('STANDARD', 'URGENT') NOT NULL,
    processed_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

CREATE TABLE error_audit_log (
    err_id INT AUTO_INCREMENT PRIMARY KEY,
    procedure_name VARCHAR(60) NOT NULL,
    sql_state_code CHAR(5) NOT NULL,
    mysql_errno INT NOT NULL,
    error_message VARCHAR(255) NOT NULL,
    logged_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO student_fees (student_id, student_name, amount_due, due_date) VALUES
    (101, 'Aarav Kulkarni', 15000.00, '2026-11-15'),
    (102, 'Sneha Patil', 0.00, '2026-11-15'),
    (103, 'Rohan Deshmukh', 28000.00, '2026-11-01'),
    (104, 'Kavya Nair', 12000.00, '2026-12-20'),
    (105, 'Siddharth Verma', 32000.00, '2026-10-25'),
    (106, 'Meera Iyer', 8500.00, '2026-11-28');

-- 2. ALTER student_fees to add billing status
ALTER TABLE student_fees
    ADD COLUMN fee_status ENUM('PAID', 'PENDING', 'OVERDUE') NOT NULL DEFAULT 'PENDING';

DELIMITER //

-- 3. Cursor procedure: iterate overdue accounts row-by-row, apply late fee, and upsert reminders
CREATE PROCEDURE sp_process_overdue_fees(IN p_cutoff_date DATE)
BEGIN
    DECLARE v_done TINYINT DEFAULT 0;
    DECLARE v_id INT;
    DECLARE v_name VARCHAR(60);
    DECLARE v_due DECIMAL(10, 2);
    DECLARE v_penalty DECIMAL(8, 2);
    DECLARE v_tier VARCHAR(10);

    DECLARE cur_overdue CURSOR FOR
        SELECT student_id, student_name, amount_due
        FROM student_fees
        WHERE amount_due > 0.00 AND due_date < p_cutoff_date
        ORDER BY student_id;

    DECLARE CONTINUE HANDLER FOR NOT FOUND SET v_done = 1;

    -- Mark zero-balance accounts as PAID before cursor sweep
    UPDATE student_fees
    SET fee_status = 'PAID'
    WHERE amount_due = 0.00;

    OPEN cur_overdue;

    read_loop: LOOP
        FETCH cur_overdue INTO v_id, v_name, v_due;
        IF v_done = 1 THEN
            LEAVE read_loop;
        END IF;

        -- Tiered late fee rule: 5% for dues >= 20000, flat 500 otherwise
        IF v_due >= 20000.00 THEN
            SET v_penalty = ROUND(v_due * 0.05, 2);
            SET v_tier = 'URGENT';
        ELSE
            SET v_penalty = 500.00;
            SET v_tier = 'STANDARD';
        END IF;

        UPDATE student_fees
        SET late_fee_applied = v_penalty,
            fee_status = 'OVERDUE'
        WHERE student_id = v_id;

        INSERT INTO fee_reminders_log (student_id, student_name, total_payable, reminder_tier)
        VALUES (v_id, v_name, v_due + v_penalty, v_tier) AS incoming
        ON DUPLICATE KEY UPDATE
            total_payable = incoming.total_payable,
            reminder_tier = incoming.reminder_tier;
    END LOOP;

    CLOSE cur_overdue;
END //

-- 4. Error handler procedure: catch SQLEXCEPTION via GET DIAGNOSTICS, rollback, and log failure
CREATE PROCEDURE sp_safe_insert_student_fee(
    IN p_student_id INT,
    IN p_name       VARCHAR(60),
    IN p_amount     DECIMAL(10, 2),
    IN p_due_date   DATE
)
BEGIN
    DECLARE v_sqlstate CHAR(5) DEFAULT '00000';
    DECLARE v_errno INT DEFAULT 0;
    DECLARE v_msg VARCHAR(255) DEFAULT '';

    DECLARE EXIT HANDLER FOR SQLEXCEPTION
    BEGIN
        GET DIAGNOSTICS CONDITION 1
            v_sqlstate = RETURNED_SQLSTATE,
            v_errno    = MYSQL_ERRNO,
            v_msg      = MESSAGE_TEXT;

        ROLLBACK;

        INSERT INTO error_audit_log (procedure_name, sql_state_code, mysql_errno, error_message)
        VALUES ('sp_safe_insert_student_fee', v_sqlstate, v_errno, v_msg);
    END;

    START TRANSACTION;
        INSERT INTO student_fees (student_id, student_name, amount_due, due_date)
        VALUES (p_student_id, p_name, p_amount, p_due_date);
    COMMIT;
END //

DELIMITER ;

-- 5. Run cursor batch against cutoff date 2026-12-08
CALL sp_process_overdue_fees('2026-12-08');

-- 6. Exercise error handler with two intentional failures (duplicate PK and CHECK violation)
CALL sp_safe_insert_student_fee(101, 'Duplicate Key Test', 5000.00, '2026-12-15');
CALL sp_safe_insert_student_fee(107, 'Negative Fee Test', -1000.00, '2026-12-15');

-- Valid call succeeds cleanly
CALL sp_safe_insert_student_fee(107, 'Omkar Joshi', 14000.00, '2026-12-30');

-- 7. Clean out paid student record from active dues table via DELETE
DELETE FROM student_fees WHERE fee_status = 'PAID';

-- 8. Verify processed dues, generated reminders, and captured error diagnostics
SELECT * FROM student_fees ORDER BY student_id;
SELECT * FROM fee_reminders_log ORDER BY total_payable DESC;
SELECT * FROM error_audit_log ORDER BY err_id;
