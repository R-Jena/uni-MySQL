MYSQL       ?= mysql
MYSQL_HOST  ?= 127.0.0.1
MYSQL_PORT  ?= 3306
MYSQL_USER  ?= root
MYSQL_FLAGS ?= -h $(MYSQL_HOST) -P $(MYSQL_PORT) -u $(MYSQL_USER) -p

MODULES := \
	DDL_And_Constraints \
	DML_And_CRUD_Operations \
	Querying_Filtering_And_Sorting \
	Aggregations_And_Grouping \
	Joins_And_Set_Operations \
	Subqueries_And_Views \
	Normalization_And_ER_Schemas \
	Transactions_And_Concurrency \
	Window_Functions_And_CTEs \
	Programmable_MySQL \
	Indexing_And_Query_Optimization \
	Security_DCL_And_Modern_MySQL \
	Labs_And_Practicals \
	Case_Studies

MINI_PROJECT_FILES := \
	Mini_Project_Electricity_Billing/Schema_DDL.sql \
	Mini_Project_Electricity_Billing/Seed_Data.sql \
	Mini_Project_Electricity_Billing/Billing_Procedures_And_Triggers.sql \
	Mini_Project_Electricity_Billing/Analytical_Queries.sql

DATABASES := \
	uni_mysql_ddl \
	uni_mysql_dml \
	uni_mysql_querying \
	uni_mysql_aggregations \
	uni_mysql_joins \
	uni_mysql_subqueries_views \
	uni_mysql_normalization \
	uni_mysql_er_hospital \
	uni_mysql_er_shopping \
	uni_mysql_er_employee \
	uni_mysql_transactions \
	uni_mysql_window_cte \
	uni_mysql_programmable \
	uni_mysql_optimization \
	uni_mysql_security \
	uni_mysql_modern \
	uni_mysql_labs \
	uni_mysql_bakery \
	uni_mysql_inventory_lab \
	uni_mysql_case_blood_bank \
	uni_mysql_case_insurance \
	uni_mysql_case_payroll \
	uni_mysql_case_banking \
	uni_mysql_case_online_orders \
	uni_mysql_electricity_billing

.PHONY: help list run-file run-module run-mini-project run-all clean-db

help:
	@echo "uni-MySQL Makefile Targets:"
	@echo "  make list                          List all 65 SQL scripts"
	@echo "  make run-file FILE=<path>          Execute a single SQL script"
	@echo "  make run-module MODULE=<dir>       Execute all SQL scripts in a module directory"
	@echo "  make run-mini-project              Execute the 4-stage Electricity Billing project"
	@echo "  make run-all                       Execute all modules and the mini project sequentially"
	@echo "  make clean-db                      Drop all uni_mysql_* databases created by this repo"
	@echo ""
	@echo "Overrides: MYSQL_HOST, MYSQL_PORT, MYSQL_USER, MYSQL_FLAGS"

list:
	@for dir in $(MODULES) Mini_Project_Electricity_Billing; do \
		for file in $$dir/*.sql; do \
			echo "$$file"; \
		done; \
	done

run-file:
	@if [ -z "$(FILE)" ]; then \
		echo "Usage: make run-file FILE=DDL_And_Constraints/Database_And_Table_Lifecycle.sql"; \
		exit 1; \
	fi
	$(MYSQL) $(MYSQL_FLAGS) < "$(FILE)"

run-module:
	@if [ -z "$(MODULE)" ]; then \
		echo "Usage: make run-module MODULE=Transactions_And_Concurrency"; \
		exit 1; \
	fi
	@for file in $(MODULE)/*.sql; do \
		echo "Executing $$file ..."; \
		$(MYSQL) $(MYSQL_FLAGS) < "$$file" || exit 1; \
	done

run-mini-project:
	@for file in $(MINI_PROJECT_FILES); do \
		echo "Executing $$file ..."; \
		$(MYSQL) $(MYSQL_FLAGS) < "$$file" || exit 1; \
	done

run-all:
	@for dir in $(MODULES); do \
		for file in $$dir/*.sql; do \
			echo "Executing $$file ..."; \
			$(MYSQL) $(MYSQL_FLAGS) < "$$file" || exit 1; \
		done; \
	done
	@$(MAKE) run-mini-project

clean-db:
	@sql=""; \
	for db in $(DATABASES); do \
		sql="$$sql DROP DATABASE IF EXISTS $$db;"; \
	done; \
	$(MYSQL) $(MYSQL_FLAGS) -e "$$sql"
	@echo "Dropped all uni_mysql_* databases."
