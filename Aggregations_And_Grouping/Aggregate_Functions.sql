-- Topic: Aggregate Functions and Metric Lifecycle
-- Concepts: COUNT, SUM, AVG, MIN, MAX, GROUP_CONCAT, NULL Behavior,
--           ALTER, UPDATE, Derived-Table DELETE, Summary Table Upsert

CREATE DATABASE IF NOT EXISTS uni_mysql_aggregations;
USE uni_mysql_aggregations;

DROP TABLE IF EXISTS score_metrics_snapshot;
DROP TABLE IF EXISTS exam_scores;

-- 1. Create base table and insert 6 sample records (with intentional NULLs)
CREATE TABLE exam_scores (
    record_id INT PRIMARY KEY,
    student_name VARCHAR(60) NOT NULL,
    subject VARCHAR(30) NOT NULL,
    marks DECIMAL(5, 2) NULL,
    lab_marks DECIMAL(5, 2) NULL
) ENGINE=InnoDB;

INSERT INTO exam_scores (record_id, student_name, subject, marks, lab_marks) VALUES
    (1, 'Aarav Kulkarni', 'RDBMS', 88.00, 24.00),
    (2, 'Sneha Patil', 'RDBMS', 92.50, 25.00),
    (3, 'Rohan Deshmukh', 'COA', 74.00, NULL),
    (4, 'Kavya Nair', 'COA', 81.50, 22.00),
    (5, 'Siddharth Verma', 'RDBMS', NULL, 18.00),
    (6, 'Meera Iyer', 'OOP', 95.00, 25.00);

-- 2. Schema evolution: add bonus_marks column and apply conditional UPDATE
ALTER TABLE exam_scores
    ADD COLUMN bonus_marks DECIMAL(4, 2) NOT NULL DEFAULT 0.00 AFTER lab_marks;

UPDATE exam_scores
SET bonus_marks = 3.00
WHERE marks >= 85.00;

-- 3. Core aggregate functions and NULL behavior
-- COUNT(*) counts all rows; COUNT(col) ignores NULL values.
SELECT
    COUNT(*) AS total_rows,
    COUNT(marks) AS graded_theory_count,
    COUNT(DISTINCT subject) AS unique_subjects,
    SUM(marks + bonus_marks) AS total_theory_with_bonus,
    ROUND(AVG(marks), 2) AS avg_graded_marks,
    ROUND(AVG(COALESCE(marks, 0)), 2) AS avg_including_absentees,
    MIN(marks) AS lowest_marks,
    MAX(marks) AS highest_marks
FROM exam_scores;

-- 4. String aggregation with GROUP_CONCAT
SELECT
    GROUP_CONCAT(DISTINCT subject ORDER BY subject ASC SEPARATOR ', ') AS active_subjects,
    GROUP_CONCAT(student_name ORDER BY marks DESC SEPARATOR ' | ') AS students_by_score
FROM exam_scores
WHERE marks IS NOT NULL;

-- 5. Persist aggregated metrics into a snapshot table (INSERT ... SELECT + Upsert)
CREATE TABLE score_metrics_snapshot (
    snapshot_key VARCHAR(30) PRIMARY KEY,
    graded_count INT NOT NULL,
    avg_score DECIMAL(5, 2) NOT NULL,
    max_score DECIMAL(5, 2) NOT NULL,
    updated_at DATETIME NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP
) ENGINE=InnoDB;

INSERT INTO score_metrics_snapshot (snapshot_key, graded_count, avg_score, max_score)
SELECT 'SEM3_OVERALL', COUNT(marks), ROUND(AVG(marks), 2), MAX(marks)
FROM exam_scores;

SELECT * FROM score_metrics_snapshot;

-- 6. DELETE using an aggregate subquery
-- MySQL requires wrapping the subquery in a derived table when mutating the same table.
DELETE FROM exam_scores
WHERE marks IS NULL
   OR marks < (
       SELECT avg_val FROM (SELECT AVG(marks) AS avg_val FROM exam_scores) AS calc
   );

-- 7. Merge updated aggregates back into the snapshot table using ON DUPLICATE KEY UPDATE
INSERT INTO score_metrics_snapshot (snapshot_key, graded_count, avg_score, max_score)
SELECT snapshot_key, graded_count, avg_score, max_score
FROM (
    SELECT
        'SEM3_OVERALL' AS snapshot_key,
        COUNT(marks) AS graded_count,
        ROUND(AVG(marks), 2) AS avg_score,
        MAX(marks) AS max_score
    FROM exam_scores
) AS fresh
ON DUPLICATE KEY UPDATE
    graded_count = fresh.graded_count,
    avg_score = fresh.avg_score,
    max_score = fresh.max_score;

SELECT * FROM exam_scores;
SELECT * FROM score_metrics_snapshot;
