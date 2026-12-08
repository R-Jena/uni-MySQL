-- Topic: Automated Background Jobs Using MySQL Event Scheduler
-- Concepts: CREATE EVENT (One-Time and Recurring), ON SCHEDULE EVERY / AT,
--           ON COMPLETION PRESERVE, ALTER EVENT (ENABLE/DISABLE/RESCHEDULE),
--           ALTER TABLE, Cleanup DELETE, Upsert Metrics, SHOW EVENTS, DROP EVENT

CREATE DATABASE IF NOT EXISTS uni_mysql_programmable;
USE uni_mysql_programmable;

DROP EVENT IF EXISTS ev_temp_one_shot_cleanup;
DROP EVENT IF EXISTS ev_purge_expired_sessions;
DROP EVENT IF EXISTS ev_one_time_session_audit;
DROP TABLE IF EXISTS session_cleanup_metrics;
DROP TABLE IF EXISTS user_sessions;

-- 1. Check current Event Scheduler status (enable via SET GLOBAL event_scheduler = ON with SUPER/SYSTEM_VARIABLES_ADMIN)
SELECT @@event_scheduler AS event_scheduler_status;

-- 2. Create session and cleanup metrics tables, seeding 6 sample sessions
CREATE TABLE user_sessions (
    session_id VARCHAR(20) PRIMARY KEY,
    user_handle VARCHAR(40) NOT NULL,
    created_at DATETIME NOT NULL,
    expires_at DATETIME NOT NULL,
    is_revoked BOOLEAN NOT NULL DEFAULT FALSE
) ENGINE=InnoDB;

CREATE TABLE session_cleanup_metrics (
    metric_date DATE PRIMARY KEY,
    purged_sessions INT NOT NULL DEFAULT 0,
    active_sessions INT NOT NULL DEFAULT 0,
    last_run_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO user_sessions (session_id, user_handle, created_at, expires_at, is_revoked) VALUES
    ('SES-1001', 'rjena', '2026-12-01 09:00:00', '2026-12-02 09:00:00', FALSE),
    ('SES-1002', 'sneha_p', '2026-12-05 11:30:00', '2026-12-06 11:30:00', FALSE),
    ('SES-1003', 'rohan_d', '2026-12-07 14:00:00', '2026-12-15 14:00:00', TRUE),
    ('SES-1004', 'kavya_n', '2026-12-08 08:00:00', '2026-12-20 08:00:00', FALSE),
    ('SES-1005', 'siddharth_v', '2026-12-08 09:15:00', '2026-12-22 09:15:00', FALSE),
    ('SES-1006', 'meera_i', '2026-12-08 10:45:00', '2026-12-25 10:45:00', FALSE);

-- 3. ALTER user_sessions to record client IP address
ALTER TABLE user_sessions
    ADD COLUMN client_ip VARCHAR(45) NOT NULL DEFAULT '127.0.0.1';

UPDATE user_sessions
SET client_ip = '192.168.1.42'
WHERE user_handle = 'rjena';

DELIMITER //

-- 4. One-time scheduled event: snapshot session health 1 hour from creation
CREATE EVENT ev_one_time_session_audit
ON SCHEDULE AT CURRENT_TIMESTAMP + INTERVAL 1 HOUR
ON COMPLETION PRESERVE
DO
BEGIN
    INSERT INTO session_cleanup_metrics (metric_date, purged_sessions, active_sessions)
    VALUES (
        CURRENT_DATE,
        0,
        (SELECT COUNT(*) FROM user_sessions WHERE expires_at > NOW() AND is_revoked = FALSE)
    ) AS incoming
    ON DUPLICATE KEY UPDATE
        active_sessions = incoming.active_sessions;
END //

-- 5. Recurring event: purge expired or revoked sessions every 1 day and record metrics
CREATE EVENT ev_purge_expired_sessions
ON SCHEDULE EVERY 1 DAY
STARTS CURRENT_TIMESTAMP + INTERVAL 5 MINUTE
ENDS CURRENT_TIMESTAMP + INTERVAL 30 DAY
ON COMPLETION PRESERVE
DO
BEGIN
    DECLARE v_deleted INT DEFAULT 0;
    DECLARE v_remaining INT DEFAULT 0;

    DELETE FROM user_sessions
    WHERE expires_at < NOW() OR is_revoked = TRUE;

    SET v_deleted = ROW_COUNT();

    SELECT COUNT(*) INTO v_remaining FROM user_sessions;

    INSERT INTO session_cleanup_metrics (metric_date, purged_sessions, active_sessions)
    VALUES (CURRENT_DATE, v_deleted, v_remaining) AS incoming
    ON DUPLICATE KEY UPDATE
        purged_sessions = session_cleanup_metrics.purged_sessions + incoming.purged_sessions,
        active_sessions = incoming.active_sessions;
END //

-- Temporary event to demonstrate DROP EVENT lifecycle
CREATE EVENT ev_temp_one_shot_cleanup
ON SCHEDULE AT CURRENT_TIMESTAMP + INTERVAL 2 HOUR
DO
    DELETE FROM user_sessions WHERE is_revoked = TRUE //

DELIMITER ;

-- 6. Event lifecycle management: ALTER schedule, pause (DISABLE), and drop temporary event
ALTER EVENT ev_purge_expired_sessions
    ON SCHEDULE EVERY 12 HOUR
    COMMENT 'Runs twice daily to prune expired and revoked user sessions'
    DISABLE;

DROP EVENT IF EXISTS ev_temp_one_shot_cleanup;

-- 7. Execute the cleanup logic immediately to verify DML + Upsert behavior in-script
DELETE FROM user_sessions
WHERE expires_at < '2026-12-08 12:00:00' OR is_revoked = TRUE;

INSERT INTO session_cleanup_metrics (metric_date, purged_sessions, active_sessions)
VALUES (
    CURRENT_DATE,
    ROW_COUNT(),
    (SELECT COUNT(*) FROM user_sessions)
) AS incoming
ON DUPLICATE KEY UPDATE
    purged_sessions = session_cleanup_metrics.purged_sessions + incoming.purged_sessions,
    active_sessions = incoming.active_sessions;

-- 8. Inspect scheduled events metadata and final tables
SHOW EVENTS FROM uni_mysql_programmable;

SELECT EVENT_NAME, EVENT_TYPE, INTERVAL_VALUE, INTERVAL_FIELD, STATUS, ON_COMPLETION
FROM INFORMATION_SCHEMA.EVENTS
WHERE EVENT_SCHEMA = 'uni_mysql_programmable'
ORDER BY EVENT_NAME;

SELECT * FROM user_sessions ORDER BY session_id;
SELECT * FROM session_cleanup_metrics;
