-- Topic: Horizontal Table Partitioning and Partition Pruning
-- Concepts: RANGE Partitioning, HASH Partitioning, Partition Key PK Constraint,
--           Partition Pruning via EXPLAIN, INFORMATION_SCHEMA.PARTITIONS,
--           ADD / REORGANIZE / TRUNCATE / DROP PARTITION, UPDATE, Upsert, DELETE

CREATE DATABASE IF NOT EXISTS uni_mysql_optimization;
USE uni_mysql_optimization;

DROP TABLE IF EXISTS tenant_events;
DROP TABLE IF EXISTS sensor_logs;

-- 1. RANGE-partitioned table by YEAR(recorded_date)
-- Rule: Every PRIMARY KEY / UNIQUE key must include all columns used in the partition expression.
CREATE TABLE sensor_logs (
    log_id INT NOT NULL,
    sensor_code VARCHAR(15) NOT NULL,
    recorded_date DATE NOT NULL,
    reading_val DECIMAL(8, 2) NOT NULL,
    severity ENUM('INFO', 'WARN', 'CRIT') NOT NULL DEFAULT 'INFO',
    PRIMARY KEY (log_id, recorded_date)
) ENGINE=InnoDB
PARTITION BY RANGE (YEAR(recorded_date)) (
    PARTITION p2024 VALUES LESS THAN (2025),
    PARTITION p2025 VALUES LESS THAN (2026),
    PARTITION p2026 VALUES LESS THAN (2027)
);

-- Seed 6 time-series rows across 2024, 2025, and 2026
INSERT INTO sensor_logs (log_id, sensor_code, recorded_date, reading_val, severity) VALUES
    (1, 'ESP-01', '2024-06-15', 29.40, 'INFO'),
    (2, 'ESP-02', '2024-11-20', 38.90, 'WARN'),
    (3, 'ESP-01', '2025-04-10', 31.20, 'INFO'),
    (4, 'ESP-03', '2025-09-18', 44.75, 'CRIT'),
    (5, 'ESP-02', '2026-03-22', 27.80, 'INFO'),
    (6, 'ESP-03', '2026-11-11', 46.10, 'CRIT');

-- 2. Verify Partition Pruning via EXPLAIN (partitions column shows only p2025 is scanned)
EXPLAIN
SELECT log_id, sensor_code, recorded_date, reading_val
FROM sensor_logs
WHERE recorded_date >= '2025-01-01' AND recorded_date <= '2025-12-31';

-- Direct partition selection syntax
SELECT * FROM sensor_logs PARTITION (p2026);

-- 3. Partition Lifecycle Management: ADD and REORGANIZE partitions
ALTER TABLE sensor_logs
    ADD PARTITION (
        PARTITION p2027 VALUES LESS THAN (2028),
        PARTITION pmax  VALUES LESS THAN MAXVALUE
    );

-- Split pmax to carve out p2028 before MAXVALUE
ALTER TABLE sensor_logs
    REORGANIZE PARTITION pmax INTO (
        PARTITION p2028 VALUES LESS THAN (2029),
        PARTITION pmax  VALUES LESS THAN MAXVALUE
    );

-- 4. Partition-scoped UPDATE, Upsert, and DELETE
UPDATE sensor_logs PARTITION (p2026)
SET severity = 'WARN'
WHERE log_id = 5 AND recorded_date = '2026-03-22';

INSERT INTO sensor_logs (log_id, sensor_code, recorded_date, reading_val, severity) VALUES
    (6, 'ESP-03', '2026-11-11', 47.50, 'CRIT'),
    (7, 'ESP-01', '2027-01-15', 30.10, 'INFO') AS incoming
ON DUPLICATE KEY UPDATE
    reading_val = incoming.reading_val,
    severity = incoming.severity;

DELETE FROM sensor_logs PARTITION (p2025)
WHERE severity = 'INFO';

-- 5. Fast archive purge: TRUNCATE and DROP an old partition (avoids slow row-by-row DELETE)
ALTER TABLE sensor_logs TRUNCATE PARTITION p2024;
ALTER TABLE sensor_logs DROP PARTITION p2024;

-- 6. HASH-partitioned table for even tenant distribution across 4 buckets
CREATE TABLE tenant_events (
    event_id INT NOT NULL,
    tenant_id INT NOT NULL,
    event_type VARCHAR(30) NOT NULL,
    created_at DATETIME NOT NULL,
    PRIMARY KEY (event_id, tenant_id)
) ENGINE=InnoDB
PARTITION BY HASH (tenant_id)
PARTITIONS 4;

INSERT INTO tenant_events (event_id, tenant_id, event_type, created_at) VALUES
    (1, 10, 'LOGIN', '2026-12-01 10:00:00'),
    (2, 11, 'EXPORT', '2026-12-01 10:05:00'),
    (3, 12, 'BILLING', '2026-12-01 10:10:00'),
    (4, 13, 'LOGIN', '2026-12-01 10:15:00'),
    (5, 14, 'SYNC', '2026-12-01 10:20:00'),
    (6, 15, 'ALERT', '2026-12-01 10:25:00');

EXPLAIN
SELECT * FROM tenant_events WHERE tenant_id = 12;

-- 7. Inspect partition metadata across both partitioned tables
ANALYZE TABLE sensor_logs, tenant_events;

SELECT TABLE_NAME, PARTITION_NAME, PARTITION_METHOD, PARTITION_DESCRIPTION, TABLE_ROWS
FROM INFORMATION_SCHEMA.PARTITIONS
WHERE TABLE_SCHEMA = 'uni_mysql_optimization'
  AND PARTITION_NAME IS NOT NULL
ORDER BY TABLE_NAME, PARTITION_ORDINAL_POSITION;

SELECT * FROM sensor_logs ORDER BY recorded_date;
