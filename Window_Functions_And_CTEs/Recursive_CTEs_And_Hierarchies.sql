-- Topic: Recursive CTEs for Tree Traversal and Sequence Generation
-- Concepts: WITH RECURSIVE, Anchor and Recursive Members, Depth and Path Tracking,
--           Date Series Generation, ALTER, Subtree UPDATE and DELETE, Upsert, DROP

CREATE DATABASE IF NOT EXISTS uni_mysql_window_cte;
USE uni_mysql_window_cte;

DROP TABLE IF EXISTS org_hierarchy_cache;
DROP TABLE IF EXISTS org_nodes;

-- 1. Create adjacency-list hierarchy table and seed 6 organizational nodes
CREATE TABLE org_nodes (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    role_title VARCHAR(40) NOT NULL,
    manager_id INT NULL,
    salary DECIMAL(10, 2) NOT NULL,
    CONSTRAINT fk_org_manager
        FOREIGN KEY (manager_id) REFERENCES org_nodes(emp_id)
        ON DELETE CASCADE
) ENGINE=InnoDB;

INSERT INTO org_nodes (emp_id, emp_name, role_title, manager_id, salary) VALUES
    (1, 'Rajesh Nair', 'CTO', NULL, 180000.00),
    (2, 'Priya Sharma', 'VP Engineering', 1, 140000.00),
    (3, 'Vikram Patil', 'VP Data', 1, 135000.00),
    (4, 'Aarav Kulkarni', 'Systems Lead', 2, 105000.00),
    (5, 'Sneha Deshmukh', 'C++ Engineer', 4, 82000.00),
    (6, 'Rohan Joshi', 'Legacy Analyst', 3, 68000.00);

-- 2. Inspect MySQL recursion safety cap and ALTER table to store computed level
SELECT @@cte_max_recursion_depth AS max_recursion_depth;

ALTER TABLE org_nodes
    ADD COLUMN org_level TINYINT NOT NULL DEFAULT 0 AFTER manager_id;

-- 3. Recursive CTE: traverse org tree top-down with depth and full reporting path
-- CAST in the anchor widens the path column to prevent string truncation during recursion.
WITH RECURSIVE org_tree AS (
    SELECT
        emp_id,
        emp_name,
        role_title,
        manager_id,
        0 AS depth,
        CAST(emp_name AS CHAR(255)) AS reporting_path
    FROM org_nodes
    WHERE manager_id IS NULL

    UNION ALL

    SELECT
        child.emp_id,
        child.emp_name,
        child.role_title,
        child.manager_id,
        parent.depth + 1,
        CONCAT(parent.reporting_path, ' -> ', child.emp_name)
    FROM org_nodes child
    INNER JOIN org_tree parent ON child.manager_id = parent.emp_id
)
SELECT emp_id, emp_name, role_title, depth, reporting_path
FROM org_tree
ORDER BY depth, emp_id;

-- 4. Recursive CTE-driven UPDATE: backfill org_level across the entire tree
WITH RECURSIVE level_map AS (
    SELECT emp_id, 0 AS lvl
    FROM org_nodes
    WHERE manager_id IS NULL

    UNION ALL

    SELECT n.emp_id, lm.lvl + 1
    FROM org_nodes n
    INNER JOIN level_map lm ON n.manager_id = lm.emp_id
)
UPDATE org_nodes n
INNER JOIN level_map lm ON n.emp_id = lm.emp_id
SET n.org_level = lm.lvl;

-- 5. Materialize flattened hierarchy into a cache table via Upsert
CREATE TABLE org_hierarchy_cache (
    emp_id INT PRIMARY KEY,
    emp_name VARCHAR(60) NOT NULL,
    org_level TINYINT NOT NULL,
    reporting_path VARCHAR(255) NOT NULL
) ENGINE=InnoDB;

INSERT INTO org_hierarchy_cache (emp_id, emp_name, org_level, reporting_path)
SELECT emp_id, emp_name, org_level, reporting_path
FROM (
    WITH RECURSIVE tree_paths AS (
        SELECT emp_id, emp_name, org_level, CAST(emp_name AS CHAR(255)) AS reporting_path
        FROM org_nodes
        WHERE manager_id IS NULL

        UNION ALL

        SELECT n.emp_id, n.emp_name, n.org_level, CONCAT(tp.reporting_path, ' -> ', n.emp_name)
        FROM org_nodes n
        INNER JOIN tree_paths tp ON n.manager_id = tp.emp_id
    )
    SELECT emp_id, emp_name, org_level, reporting_path FROM tree_paths
) AS flattened
ON DUPLICATE KEY UPDATE
    org_level = flattened.org_level,
    reporting_path = flattened.reporting_path;

SELECT * FROM org_hierarchy_cache ORDER BY org_level, emp_id;

-- 6. Recursive CTE for synthetic date-series generation (gapless 7-day calendar)
WITH RECURSIVE date_series AS (
    SELECT DATE('2026-12-01') AS cal_date
    UNION ALL
    SELECT DATE_ADD(cal_date, INTERVAL 1 DAY)
    FROM date_series
    WHERE cal_date < '2026-12-07'
)
SELECT cal_date, DAYNAME(cal_date) AS day_of_week
FROM date_series;

-- 7. Subtree DELETE using Recursive CTE: remove a branch rooted at emp_id = 3
WITH RECURSIVE subtree_to_remove AS (
    SELECT emp_id FROM org_nodes WHERE emp_id = 3
    UNION ALL
    SELECT n.emp_id
    FROM org_nodes n
    INNER JOIN subtree_to_remove s ON n.manager_id = s.emp_id
)
DELETE n
FROM org_nodes n
INNER JOIN subtree_to_remove s ON n.emp_id = s.emp_id;

SELECT emp_id, emp_name, role_title, org_level FROM org_nodes ORDER BY org_level, emp_id;
