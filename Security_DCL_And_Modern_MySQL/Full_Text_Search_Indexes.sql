-- Topic: InnoDB Full-Text Search Indexes and Relevance Ranking
-- Concepts: FULLTEXT Index, MATCH() ... AGAINST(), Natural Language Mode,
--           Boolean Mode (+, -, *, Phrase), Query Expansion,
--           ALTER ADD FULLTEXT, UPDATE, Upsert, DELETE, DROP INDEX

CREATE DATABASE IF NOT EXISTS uni_mysql_modern;
USE uni_mysql_modern;

DROP TABLE IF EXISTS knowledge_articles;

-- 1. Create knowledge base table and seed 6 technical articles
CREATE TABLE knowledge_articles (
    article_id INT PRIMARY KEY,
    title VARCHAR(100) NOT NULL,
    body TEXT NOT NULL,
    category VARCHAR(30) NOT NULL,
    status ENUM('PUBLISHED', 'DRAFT', 'ARCHIVED') NOT NULL DEFAULT 'PUBLISHED'
) ENGINE=InnoDB;

INSERT INTO knowledge_articles (article_id, title, body, category, status) VALUES
    (1, 'InnoDB B-Tree Indexing Internals',
     'Clustered primary keys organize leaf pages in sorted order. Covering composite indexes eliminate secondary key lookups and accelerate query plans.',
     'Optimization', 'PUBLISHED'),
    (2, 'MySQL Transaction Isolation and MVCC',
     'InnoDB implements repeatable read using multi-version concurrency control snapshots and gap locks to prevent phantom reads and deadlocks.',
     'Transactions', 'PUBLISHED'),
    (3, 'Writing SARGable SQL Queries',
     'Avoid wrapping indexed columns in functions like YEAR or LOWER so the optimizer can execute fast index range scans instead of full table scans.',
     'Optimization', 'PUBLISHED'),
    (4, 'Zero-Copy Memory Allocation in C++ and Go',
     'Custom arena allocators minimize heap fragmentation and avoid unnecessary buffer copies during high-throughput tensor streaming.',
     'Systems', 'PUBLISHED'),
    (5, 'Relational Normalization From 1NF to BCNF',
     'Eliminating partial and transitive functional dependencies removes update and deletion anomalies across relational database schemas.',
     'Design', 'PUBLISHED'),
    (6, 'Deprecated MyISAM Locking Notes',
     'Legacy MyISAM tables rely on table-level locking and lack crash recovery or foreign key enforcement. Scheduled for archive cleanup.',
     'Legacy', 'ARCHIVED');

-- 2. ALTER table to add a composite FULLTEXT index and a search-hit counter
ALTER TABLE knowledge_articles
    ADD COLUMN search_priority TINYINT NOT NULL DEFAULT 1,
    ADD FULLTEXT INDEX ft_article_title_body (title, body),
    ADD FULLTEXT INDEX ft_article_title_only (title);

ANALYZE TABLE knowledge_articles;

-- 3. Natural Language Mode: ranks matching articles by TF-IDF relevance score
SELECT
    article_id,
    title,
    ROUND(MATCH(title, body) AGAINST('InnoDB index optimization' IN NATURAL LANGUAGE MODE), 4) AS relevance_score
FROM knowledge_articles
WHERE MATCH(title, body) AGAINST('InnoDB index optimization' IN NATURAL LANGUAGE MODE)
ORDER BY relevance_score DESC;

-- 4. Boolean Mode: mandatory (+), excluded (-), prefix wildcard (*), and exact phrase ("")
-- Must contain 'InnoDB', must NOT contain 'deadlocks'
SELECT article_id, title
FROM knowledge_articles
WHERE MATCH(title, body) AGAINST('+InnoDB -deadlocks' IN BOOLEAN MODE);

-- Prefix match on 'alloc*' or exact phrase "range scans"
SELECT article_id, title
FROM knowledge_articles
WHERE MATCH(title, body) AGAINST('alloc* "range scans"' IN BOOLEAN MODE);

-- 5. Query Expansion Mode: performs a two-pass search to surface related terms automatically
SELECT
    article_id,
    title,
    ROUND(MATCH(title, body) AGAINST('MVCC' WITH QUERY EXPANSION), 4) AS expanded_score
FROM knowledge_articles
WHERE MATCH(title, body) AGAINST('MVCC' WITH QUERY EXPANSION)
ORDER BY expanded_score DESC;

-- 6. Full-text driven UPDATE: boost priority of published optimization articles
UPDATE knowledge_articles
SET search_priority = 5
WHERE status = 'PUBLISHED'
  AND MATCH(title, body) AGAINST('+index* +optimizer' IN BOOLEAN MODE);

-- 7. Upsert an updated article and insert a new entry (FULLTEXT index updates incrementally)
INSERT INTO knowledge_articles (article_id, title, body, category, status, search_priority) VALUES
    (5, 'Relational Normalization From 1NF to 4NF',
     'Decomposing functional and multi-valued dependencies removes update, insertion, and deletion anomalies across relational schemas.',
     'Design', 'PUBLISHED', 3),
    (7, 'MySQL Partition Pruning Mechanics',
     'Range and hash partitioning split large time-series tables so the optimizer prunes irrelevant partitions during query execution.',
     'Optimization', 'PUBLISHED', 4) AS incoming
ON DUPLICATE KEY UPDATE
    title = incoming.title,
    body = incoming.body,
    search_priority = incoming.search_priority;

-- 8. DELETE archived legacy articles matched via full-text search and drop redundant index
DELETE FROM knowledge_articles
WHERE status = 'ARCHIVED'
  AND MATCH(title, body) AGAINST('+MyISAM +Legacy' IN BOOLEAN MODE);

DROP INDEX ft_article_title_only ON knowledge_articles;

-- 9. Verify FULLTEXT index metadata and remaining articles
SELECT INDEX_NAME, COLUMN_NAME, INDEX_TYPE
FROM INFORMATION_SCHEMA.STATISTICS
WHERE TABLE_SCHEMA = 'uni_mysql_modern'
  AND TABLE_NAME = 'knowledge_articles'
ORDER BY INDEX_NAME, SEQ_IN_INDEX;

SELECT article_id, title, category, search_priority
FROM knowledge_articles
ORDER BY search_priority DESC, article_id ASC;
