-- Topic: Stored Procedures with IN, OUT, and INOUT Parameters
-- Concepts: DELIMITER, CREATE PROCEDURE, IN/OUT/INOUT Parameters,
--           Transactional Transfer Logic, ALTER, Upsert, DELETE, SHOW, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_programmable;
USE uni_mysql_programmable;

DROP PROCEDURE IF EXISTS sp_temp_balance_check;
DROP PROCEDURE IF EXISTS sp_purge_closed_accounts;
DROP PROCEDURE IF EXISTS sp_upsert_account;
DROP PROCEDURE IF EXISTS sp_apply_interest_and_count;
DROP PROCEDURE IF EXISTS sp_transfer_funds;
DROP TABLE IF EXISTS txn_log;
DROP TABLE IF EXISTS accounts;

-- 1. Create InnoDB tables and seed 6 sample accounts
CREATE TABLE accounts (
    account_id INT PRIMARY KEY,
    holder_name VARCHAR(60) NOT NULL,
    balance DECIMAL(12, 2) NOT NULL,
    status ENUM('ACTIVE', 'FROZEN', 'CLOSED') NOT NULL DEFAULT 'ACTIVE',
    CONSTRAINT chk_acc_bal CHECK (balance >= 0.00)
) ENGINE=InnoDB;

CREATE TABLE txn_log (
    txn_id INT AUTO_INCREMENT PRIMARY KEY,
    from_account INT NULL,
    to_account INT NULL,
    amount DECIMAL(12, 2) NOT NULL,
    note VARCHAR(80) NOT NULL,
    created_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO accounts (account_id, holder_name, balance, status) VALUES
    (101, 'Aarav Kulkarni', 45000.00, 'ACTIVE'),
    (102, 'Sneha Patil', 28000.00, 'ACTIVE'),
    (103, 'Rohan Deshmukh', 15000.00, 'ACTIVE'),
    (104, 'Kavya Nair', 62000.00, 'ACTIVE'),
    (105, 'Siddharth Verma', 9000.00, 'FROZEN'),
    (106, 'Meera Iyer', 0.00, 'CLOSED');

-- 2. Schema evolution via ALTER
ALTER TABLE accounts
    ADD COLUMN updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP;

DELIMITER //

-- 3. Procedure with IN and OUT parameters: atomic fund transfer with validation
CREATE PROCEDURE sp_transfer_funds(
    IN  p_from_id INT,
    IN  p_to_id   INT,
    IN  p_amount  DECIMAL(12, 2),
    OUT p_status  VARCHAR(60)
)
BEGIN
    DECLARE v_from_bal DECIMAL(12, 2);
    DECLARE v_from_status VARCHAR(15);
    DECLARE v_to_status VARCHAR(15);

    IF p_amount <= 0 THEN
        SET p_status = 'REJECTED: Amount must be positive';
    ELSE
        START TRANSACTION;

        SELECT balance, status INTO v_from_bal, v_from_status
        FROM accounts
        WHERE account_id = p_from_id
        FOR UPDATE;

        SELECT status INTO v_to_status
        FROM accounts
        WHERE account_id = p_to_id
        FOR UPDATE;

        IF v_from_status <> 'ACTIVE' OR v_to_status <> 'ACTIVE' THEN
            ROLLBACK;
            SET p_status = 'REJECTED: Inactive or missing account';
        ELSEIF v_from_bal < p_amount THEN
            ROLLBACK;
            SET p_status = 'REJECTED: Insufficient balance';
        ELSE
            UPDATE accounts SET balance = balance - p_amount WHERE account_id = p_from_id;
            UPDATE accounts SET balance = balance + p_amount WHERE account_id = p_to_id;

            INSERT INTO txn_log (from_account, to_account, amount, note)
            VALUES (p_from_id, p_to_id, p_amount, 'Procedure Fund Transfer');

            COMMIT;
            SET p_status = 'SUCCESS: Transfer committed';
        END IF;
    END IF;
END //

-- 4. Procedure with INOUT parameter: apply interest and accumulate processed row count
CREATE PROCEDURE sp_apply_interest_and_count(
    IN    p_rate_pct DECIMAL(5, 2),
    INOUT p_total_updated INT
)
BEGIN
    UPDATE accounts
    SET balance = ROUND(balance * (1 + p_rate_pct / 100), 2)
    WHERE status = 'ACTIVE';

    SET p_total_updated = p_total_updated + ROW_COUNT();
END //

-- 5. Procedure encapsulating Upsert (create new account or credit existing account)
CREATE PROCEDURE sp_upsert_account(
    IN p_account_id INT,
    IN p_holder     VARCHAR(60),
    IN p_deposit    DECIMAL(12, 2)
)
BEGIN
    INSERT INTO accounts (account_id, holder_name, balance, status)
    VALUES (p_account_id, p_holder, p_deposit, 'ACTIVE') AS incoming
    ON DUPLICATE KEY UPDATE
        balance = accounts.balance + incoming.balance;
END //

-- 6. Procedure performing controlled DELETE and returning affected count
CREATE PROCEDURE sp_purge_closed_accounts(OUT p_deleted INT)
BEGIN
    DELETE FROM accounts
    WHERE status = 'CLOSED' AND balance = 0.00;

    SET p_deleted = ROW_COUNT();
END //

-- Temporary diagnostic procedure to demonstrate DROP PROCEDURE lifecycle
CREATE PROCEDURE sp_temp_balance_check()
BEGIN
    SELECT COUNT(*) AS active_accounts, SUM(balance) AS total_deposits
    FROM accounts
    WHERE status = 'ACTIVE';
END //

DELIMITER ;

-- 7. Invoke procedures and verify OUT / INOUT session variables
CALL sp_transfer_funds(101, 102, 5000.00, @transfer_msg);
SELECT @transfer_msg AS valid_transfer_result;

CALL sp_transfer_funds(103, 105, 2000.00, @frozen_msg);
SELECT @frozen_msg AS frozen_transfer_result;

SET @processed = 0;
CALL sp_apply_interest_and_count(2.50, @processed);
SELECT @processed AS active_accounts_credited;

CALL sp_upsert_account(104, 'Kavya Nair', 3000.00);
CALL sp_upsert_account(107, 'Omkar Joshi', 20000.00);

CALL sp_purge_closed_accounts(@removed_rows);
SELECT @removed_rows AS closed_accounts_removed;

CALL sp_temp_balance_check();
DROP PROCEDURE IF EXISTS sp_temp_balance_check;

-- 8. Inspect procedure metadata and final table state
SHOW PROCEDURE STATUS WHERE Db = 'uni_mysql_programmable';
SELECT * FROM accounts ORDER BY account_id;
SELECT * FROM txn_log;
