# uni-MySQL

Structured repository of standalone MySQL 8.0+ scripts covering undergraduate Relational Database Management Systems (RDBMS) coursework, query optimization, server-side programmability, access control, domain case studies, and an end-to-end electricity billing database project.

## Prerequisites

- MySQL Server 8.0.31 or newer (required for native `INTERSECT`, `EXCEPT`, `CHECK` constraints, row-alias upserts, `EXPLAIN ANALYZE`, multi-valued JSON indexes, and RBAC roles)
- `mysql` command-line client
- GNU `make` (optional, for automated execution via `Makefile`)

## Repository Structure

The repository contains 65 SQL scripts organized across 15 directories. Each standalone script initializes its own `uni_mysql_*` schema and is designed to be idempotent on repeated execution.

| Module | Scripts | Coverage |
| :--- | :---: | :--- |
| `DDL_And_Constraints/` | 5 | Database/table lifecycle, data types, InnoDB vs MyISAM, PK/FK referential actions, CHECK/UNIQUE/DEFAULT, ALTER schema evolution |
| `DML_And_CRUD_Operations/` | 3 | Single/bulk inserts, `INSERT IGNORE`, controlled UPDATE/DELETE, soft deletes, `ON DUPLICATE KEY UPDATE`, `REPLACE INTO` |
| `Querying_Filtering_And_Sorting/` | 5 | Logical operators, `LIKE` and `REGEXP_LIKE`, `DISTINCT`, `FIELD()`, offset pagination, `CASE`/`IF`, date/string/NULL functions |
| `Aggregations_And_Grouping/` | 3 | Aggregate functions, `GROUP_CONCAT`, `GROUP BY`/`HAVING`, conditional aggregation, `WITH ROLLUP` and `GROUPING()` |
| `Joins_And_Set_Operations/` | 4 | Inner/equi/non-equi joins, outer joins, anti-joins, emulated full outer join, self/cross joins, `UNION`, `INTERSECT`, `EXCEPT` |
| `Subqueries_And_Views/` | 4 | Scalar, multi-row (`IN`/`ANY`/`ALL`), derived tables, correlated subqueries, `EXISTS`/`NOT EXISTS`, updatable views, `LOCAL` vs `CASCADED` check options |
| `Normalization_And_ER_Schemas/` | 6 | Functional dependency anomaly detection, 1NF to 3NF, BCNF and 4NF decomposition, ER-to-relational schemas (Hospital, Online Shopping, Employee) |
| `Transactions_And_Concurrency/` | 4 | ACID `COMMIT`/`ROLLBACK`, autocommit, DDL implicit commits, savepoints, isolation levels, MVCC, `FOR UPDATE`, `SKIP LOCKED`, `NOWAIT`, deadlock walkthroughs |
| `Window_Functions_And_CTEs/` | 4 | Chained CTEs, `WITH RECURSIVE` trees and date series, `ROW_NUMBER`/`RANK`/`DENSE_RANK`/`NTILE`, `LAG`/`LEAD`, moving averages, running totals |
| `Programmable_MySQL/` | 5 | Stored procedures (`IN`/`OUT`/`INOUT`), deterministic UDFs, `BEFORE`/`AFTER` triggers with `SIGNAL`, cursors, `GET DIAGNOSTICS` handlers, scheduled events |
| `Indexing_And_Query_Optimization/` | 5 | Clustered/composite/prefix/invisible B-Tree indexes, covering indexes, selectivity, `EXPLAIN`/`EXPLAIN ANALYZE`, SARGability refactoring, RANGE/HASH partitioning |
| `Security_DCL_And_Modern_MySQL/` | 4 | Users, RBAC roles, column-level `GRANT`/`REVOKE`, native `JSON` and `JSON_TABLE`, InnoDB `FULLTEXT` search, `VIRTUAL`/`STORED` generated columns, temporary tables |
| `Labs_And_Practicals/` | 4 | College student operations, student-course analysis, BakeryDB queries and views, InventoryDB transaction recovery |
| `Case_Studies/` | 5 | Blood Bank, Insurance Policy, Employee Payroll, Retail Banking, and Online Orders schemas with operational queries and views |
| `Mini_Project_Electricity_Billing/` | 4 | Sequential 4-file capstone: normalized DDL, seed data, slab UDF + triggers + transactional billing procedures, and operational analytics/KPIs |

## Execution

### Running a Single Script

```bash
mysql -h 127.0.0.1 -P 3306 -u root -p < DDL_And_Constraints/Database_And_Table_Lifecycle.sql
```

On Windows PowerShell:

```powershell
Get-Content DDL_And_Constraints/Database_And_Table_Lifecycle.sql | mysql -u root -p
```

### Running the Electricity Billing Mini Project

The four scripts inside `Mini_Project_Electricity_Billing/` depend on each other and must be executed in order:

```bash
mysql -u root -p < Mini_Project_Electricity_Billing/Schema_DDL.sql
mysql -u root -p < Mini_Project_Electricity_Billing/Seed_Data.sql
mysql -u root -p < Mini_Project_Electricity_Billing/Billing_Procedures_And_Triggers.sql
mysql -u root -p < Mini_Project_Electricity_Billing/Analytical_Queries.sql
```

### Using the Makefile

```bash
make list
make run-file FILE=Transactions_And_Concurrency/Savepoints_And_Partial_Rollback.sql
make run-module MODULE=Window_Functions_And_CTEs
make run-mini-project
make clean-db
```

Connection defaults (`MYSQL_HOST=127.0.0.1`, `MYSQL_PORT=3306`, `MYSQL_USER=root`) can be overridden per invocation:

```bash
make run-mini-project MYSQL_USER=dev_admin MYSQL_PORT=3307
```

## Notes

- `Security_DCL_And_Modern_MySQL/Users_Roles_Grant_And_Revoke.sql` requires administrative privileges (`CREATE USER`, `ROLE_ADMIN`, `GRANT OPTION`) to execute account management statements.
- `Programmable_MySQL/Scheduled_Events.sql` defines background events that run automatically when the server variable `event_scheduler` is set to `ON`.
- Two-session concurrency scenarios in `Transactions_And_Concurrency/` are included as annotated step-by-step blocks at the end of their respective scripts for manual testing across two CLI sessions.

## License

Released under the [MIT License](LICENSE).
