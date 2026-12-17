-- =============================================================================
-- PROJECT 03 : DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- File       : project.sql (MASTER FILE)
-- Subject    : Database Design using PostgreSQL (RU-600-05-00086)
-- Student    : Aashutosh Soni
-- ERP No.    : RU-25-10018
-- PostgreSQL : 18.6
--
-- Usage:
--   1) On an empty database (schema, views, routines, triggers, indexes, queries):
--        psql -d digital_wallet_db -f project.sql
--   2) With CSV data import included:
--        psql -d digital_wallet_db -v data_dir='./dataset' -f project.sql
-- =============================================================================

\echo '=== STEP 1/8: Creating Database Schema (sql/01_schema.sql) ==='
\ir sql/01_schema.sql

\echo '=== STEP 2/8: Loading CSV Dataset (sql/02_load.sql) ==='
\if :{?data_dir}
  \ir sql/02_load.sql
\else
  \echo 'Notice: -v data_dir not specified; skipping CSV \copy (running cleanly on empty DB).'
\endif

\echo '=== STEP 3/8: Creating Views & Materialized View (sql/04_views.sql) ==='
\ir sql/04_views.sql

\echo '=== STEP 4/8: Creating Functions & Procedures (sql/05_functions_procedures.sql) ==='
\ir sql/05_functions_procedures.sql

\echo '=== STEP 5/8: Creating Triggers & Cursor Function (sql/06_triggers_cursors.sql) ==='
\ir sql/06_triggers_cursors.sql

\echo '=== STEP 6/8: Creating Transaction Retry Helper (sql/07_transactions_demo.sql) ==='
\ir sql/07_transactions_demo.sql

\echo '=== STEP 7/8: Creating Post-Load Indexes & EXPLAIN Plans (sql/03_indexes.sql & 08_indexes_explain.sql) ==='
\ir sql/03_indexes.sql
\ir sql/08_indexes_explain.sql

\echo '=== STEP 8/8: Running All 25 Numbered Queries (sql/03_queries.sql) ==='
\ir sql/03_queries.sql

\echo '=== FINAL ROW COUNT VERIFICATION ==='
SELECT 'users' AS table_name, COUNT(*) AS row_count FROM users
UNION ALL SELECT 'merchants', COUNT(*) FROM merchants
UNION ALL SELECT 'transaction_types', COUNT(*) FROM transaction_types
UNION ALL SELECT 'wallets', COUNT(*) FROM wallets
UNION ALL SELECT 'beneficiaries', COUNT(*) FROM beneficiaries
UNION ALL SELECT 'transactions', COUNT(*) FROM transactions
UNION ALL SELECT 'ledger_entries', COUNT(*) FROM ledger_entries
UNION ALL SELECT 'fraud_flags', COUNT(*) FROM fraud_flags
UNION ALL SELECT 'login_events', COUNT(*) FROM login_events
ORDER BY table_name;
