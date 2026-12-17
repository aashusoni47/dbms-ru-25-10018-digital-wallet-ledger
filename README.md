# Project 03 – Digital Wallet and Banking Ledger System

**Subject:** Database Design using PostgreSQL (`RU-600-05-00086`)  
**Student Name:** Aashutosh Soni  
**ERP Number:** `RU-25-10018`  
**GitHub:** `https://github.com/aashusoni47/dbms-ru-25-10018-digital-wallet-ledger`  
**PostgreSQL Version:** 18.6  

---

## 1. Project Overview

A relational double-entry **Digital Wallet and Banking Ledger System** implemented in **PostgreSQL 18.6** across **9 normalized tables** and **294,351 rows**. It covers schema design, ordered `\copy` data ingestion, 25 analytical and PL/pgSQL queries, reusable views/materialized views, idempotent deadlock-free transfers, `SAVEPOINT`-isolated bulk payouts, double-entry triggers, cursor-based suspicious login detection, concurrency experiments, and `EXPLAIN (ANALYZE, BUFFERS)` query tuning.

---

## 2. Repository Tour

```text
Digital-Wallet-Project/
├── README.md                         # Project details, setup, and repo tour
├── project.sql                       # MASTER FILE: runs top-to-bottom on an empty DB
├── sql/
│   ├── 01_schema.sql                 # CREATE TABLE, PK, FK, UNIQUE, CHECK constraints
│   ├── 02_load.sql                   # Ordered \copy import, sequence sync, row verification
│   ├── 03_indexes.sql                # Post-load performance indexes & ANALYZE
│   ├── 03_queries.sql                # All 25 numbered questions (Q1 to Q25)
│   ├── 04_views.sql                  # Views & materialized view (Q15–Q17)
│   ├── 05_functions_procedures.sql   # Functions & stored procedures (Q18–Q21)
│   ├── 06_triggers_cursors.sql       # Triggers & suspicious-login cursor (Q22–Q24)
│   ├── 07_transactions_demo.sql      # Two-session concurrency scripts & retry wrapper (Q25)
│   └── 08_indexes_explain.sql        # EXPLAIN (ANALYZE, BUFFERS) benchmark queries
├── docs/
│   ├── er_diagram.png                # Complete ER diagram with cardinalities
│   └── report.docx                   # Completed 13-chapter project report
├── screenshots/
│   ├── 01_row_counts.png             # Verified pgAdmin row counts (all 9 tables)
│   ├── 02_explain_plans.png          # EXPLAIN (ANALYZE, BUFFERS) execution plans
│   ├── 03_queries_output.png         # Verified query outputs (Q1, Q2, Q10, Q13, Q16)
│   └── 04_hosted_db.png              # Hosted Render PostgreSQL instance dashboard
└── .gitignore                        # Excludes *.csv, *.zip, .env, dataset/
```

---

## 3. Dataset Reference

- **Dataset Package:** `P03_Wallet_data.zip` (excluded from Git via `.gitignore`; download from `https://github.com/Mrunmay07/sample-data-for-project-PostgreSQL-`)
- **Total Initial Rows:** `294,351` across 9 tables (`users`: 10,000, `merchants`: 1,200, `transaction_types`: 5, `wallets`: 10,000, `beneficiaries`: 15,000, `transactions`: 76,583, `ledger_entries`: 147,638, `fraud_flags`: 2,800, `login_events`: 31,125).

---

## 4. How to Run `project.sql`

### Option A — Empty Database (Local or Hosted Neon / Supabase / Render)
```bash
psql "postgresql://<user>:<password>@<host>/<dbname>" -f project.sql
```

### Option B — Full Run Including Local CSV Import (`\copy`)
```bash
psql "postgresql://<user>:<password>@<host>/<dbname>" -v data_dir="./dataset" -f project.sql
```

> **Security Note:** Never commit `.env` files, real passwords, database connection strings, or raw CSV files to GitHub.
