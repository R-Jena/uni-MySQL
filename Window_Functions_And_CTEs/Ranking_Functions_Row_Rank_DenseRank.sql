-- Topic: Window Ranking Functions and Top-N Per Group Patterns
-- Concepts: ROW_NUMBER, RANK, DENSE_RANK, NTILE, PERCENT_RANK, Named WINDOW Clause,
--           Top-N Per Group, Window Deduplication DELETE, ALTER, UPDATE, Upsert

CREATE DATABASE IF NOT EXISTS uni_mysql_window_cte;
USE uni_mysql_window_cte;

DROP TABLE IF EXISTS dept_top_earners;
DROP TABLE IF EXISTS raw_contest_submissions;
DROP TABLE IF EXISTS employee_scores;

-- 1. Create table with intentional ties to contrast ROW_NUMBER, RANK, and DENSE_RANK
CREATE TABLE employee_scores (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    department VARCHAR(30) NOT NULL,
    eval_score INT NOT NULL,
    salary DECIMAL(10, 2) NOT NULL
) ENGINE=InnoDB;

INSERT INTO employee_scores (emp_id, emp_name, department, eval_score, salary) VALUES
    (101, 'Aarav Kulkarni', 'Engineering', 95, 90000.00),
    (102, 'Sneha Patil', 'Engineering', 95, 88000.00),
    (103, 'Rohan Deshmukh', 'Engineering', 84, 72000.00),
    (104, 'Kavya Nair', 'Data', 92, 94000.00),
    (105, 'Siddharth Verma', 'Data', 88, 79000.00),
    (106, 'Meera Iyer', 'Data', 88, 76000.00);

-- 2. ALTER table to store rank-based appraisal band
ALTER TABLE employee_scores
    ADD COLUMN appraisal_band VARCHAR(20) NOT NULL DEFAULT 'STANDARD';

-- 3. Compare ROW_NUMBER, RANK, DENSE_RANK, NTILE, and PERCENT_RANK using a named WINDOW
SELECT
    emp_name,
    department,
    eval_score,
    ROW_NUMBER() OVER w AS row_num,
    RANK() OVER w AS score_rank,
    DENSE_RANK() OVER w AS dense_score_rank,
    NTILE(2) OVER w AS half_bucket,
    ROUND(PERCENT_RANK() OVER w, 2) AS pct_rank
FROM employee_scores
WINDOW w AS (PARTITION BY department ORDER BY eval_score DESC, emp_id ASC);

-- 4. Top-N Per Group pattern: top 2 distinct score ranks per department
WITH ranked_staff AS (
    SELECT
        emp_id,
        emp_name,
        department,
        eval_score,
        DENSE_RANK() OVER (PARTITION BY department ORDER BY eval_score DESC) AS dept_rank
    FROM employee_scores
)
SELECT emp_id, emp_name, department, eval_score, dept_rank
FROM ranked_staff
WHERE dept_rank <= 2
ORDER BY department, dept_rank, emp_id;

-- 5. Window-driven UPDATE: assign TOP_PERFORMER band to #1 dense-ranked staff per department
WITH top_band AS (
    SELECT
        emp_id,
        DENSE_RANK() OVER (PARTITION BY department ORDER BY eval_score DESC) AS rnk
    FROM employee_scores
)
UPDATE employee_scores e
INNER JOIN top_band t ON e.emp_id = t.emp_id
SET e.appraisal_band = 'TOP_PERFORMER'
WHERE t.rnk = 1;

-- 6. Materialize and Upsert department leaderboard
CREATE TABLE dept_top_earners (
    department VARCHAR(30) PRIMARY KEY,
    top_emp_id INT NOT NULL,
    top_emp_name VARCHAR(60) NOT NULL,
    top_score INT NOT NULL
) ENGINE=InnoDB;

INSERT INTO dept_top_earners (department, top_emp_id, top_emp_name, top_score)
SELECT department, emp_id, emp_name, eval_score
FROM (
    SELECT
        department,
        emp_id,
        emp_name,
        eval_score,
        ROW_NUMBER() OVER (PARTITION BY department ORDER BY eval_score DESC, salary DESC) AS rn
    FROM employee_scores
) AS leaders
WHERE rn = 1
ON DUPLICATE KEY UPDATE
    top_emp_id = leaders.emp_id,
    top_emp_name = leaders.emp_name,
    top_score = leaders.eval_score;

SELECT * FROM dept_top_earners;

-- 7. Window-based Deduplication DELETE: keep only the highest-scoring submission per user
CREATE TABLE raw_contest_submissions (
    sub_id INT PRIMARY KEY,
    handle VARCHAR(30) NOT NULL,
    score INT NOT NULL,
    submitted_at DATETIME NOT NULL
) ENGINE=InnoDB;

INSERT INTO raw_contest_submissions VALUES
    (1, 'rjena', 120, '2026-11-20 10:00:00'),
    (2, 'rjena', 180, '2026-11-20 10:15:00'),
    (3, 'sneha_p', 150, '2026-11-20 10:05:00'),
    (4, 'sneha_p', 150, '2026-11-20 10:20:00'),
    (5, 'rohan_d', 95, '2026-11-20 10:12:00'),
    (6, 'rohan_d', 140, '2026-11-20 10:25:00');

WITH ranked_subs AS (
    SELECT
        sub_id,
        ROW_NUMBER() OVER (PARTITION BY handle ORDER BY score DESC, submitted_at ASC) AS rn
    FROM raw_contest_submissions
)
DELETE s
FROM raw_contest_submissions s
INNER JOIN ranked_subs r ON s.sub_id = r.sub_id
WHERE r.rn > 1;

SELECT * FROM raw_contest_submissions ORDER BY score DESC;
SELECT * FROM employee_scores ORDER BY department, eval_score DESC;
