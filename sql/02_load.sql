-- =============================================================================
-- PROJECT 03 : DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- File       : sql/02_load.sql
-- Student    : Aashutosh Soni
-- ERP No.    : RU-25-10018
-- PostgreSQL : 18.6
-- Purpose    : Load all 9 CSV files in parent-to-child order using psql \copy,
--              synchronize sequences, run ANALYZE, and verify row counts.
-- Usage      : psql -d digital_wallet_db -v data_dir='./dataset' -f sql/02_load.sql
-- =============================================================================

\if :{?data_dir}
\else
  \set data_dir 'dataset'
\endif

SELECT
    rtrim(:'data_dir', '/\') || '/users.csv'             AS f_users,
    rtrim(:'data_dir', '/\') || '/merchants.csv'         AS f_merchants,
    rtrim(:'data_dir', '/\') || '/transaction_types.csv' AS f_transaction_types,
    rtrim(:'data_dir', '/\') || '/wallets.csv'           AS f_wallets,
    rtrim(:'data_dir', '/\') || '/beneficiaries.csv'     AS f_beneficiaries,
    rtrim(:'data_dir', '/\') || '/transactions.csv'      AS f_transactions,
    rtrim(:'data_dir', '/\') || '/ledger_entries.csv'    AS f_ledger_entries,
    rtrim(:'data_dir', '/\') || '/fraud_flags.csv'       AS f_fraud_flags,
    rtrim(:'data_dir', '/\') || '/login_events.csv'      AS f_login_events
\gset

-- 1. Load in exact README.txt parent-to-child order
\copy users             FROM :'f_users'             WITH (FORMAT csv, HEADER true);
\copy merchants         FROM :'f_merchants'         WITH (FORMAT csv, HEADER true);
\copy transaction_types FROM :'f_transaction_types' WITH (FORMAT csv, HEADER true);
\copy wallets           FROM :'f_wallets'           WITH (FORMAT csv, HEADER true);
\copy beneficiaries     FROM :'f_beneficiaries'     WITH (FORMAT csv, HEADER true);
\copy transactions      FROM :'f_transactions'      WITH (FORMAT csv, HEADER true);
\copy ledger_entries    FROM :'f_ledger_entries'    WITH (FORMAT csv, HEADER true);
\copy fraud_flags       FROM :'f_fraud_flags'       WITH (FORMAT csv, HEADER true);
\copy login_events      FROM :'f_login_events'      WITH (FORMAT csv, HEADER true);

-- 2. Synchronize IDENTITY sequences
SELECT setval(pg_get_serial_sequence('users', 'user_id'), COALESCE((SELECT MAX(user_id) FROM users), 1));
SELECT setval(pg_get_serial_sequence('merchants', 'merchant_id'), COALESCE((SELECT MAX(merchant_id) FROM merchants), 1));
SELECT setval(pg_get_serial_sequence('transaction_types', 'type_id'), COALESCE((SELECT MAX(type_id) FROM transaction_types), 1));
SELECT setval(pg_get_serial_sequence('wallets', 'wallet_id'), COALESCE((SELECT MAX(wallet_id) FROM wallets), 1));
SELECT setval(pg_get_serial_sequence('beneficiaries', 'beneficiary_id'), COALESCE((SELECT MAX(beneficiary_id) FROM beneficiaries), 1));
SELECT setval(pg_get_serial_sequence('transactions', 'txn_id'), COALESCE((SELECT MAX(txn_id) FROM transactions), 1));
SELECT setval(pg_get_serial_sequence('ledger_entries', 'entry_id'), COALESCE((SELECT MAX(entry_id) FROM ledger_entries), 1));
SELECT setval(pg_get_serial_sequence('fraud_flags', 'flag_id'), COALESCE((SELECT MAX(flag_id) FROM fraud_flags), 1));
SELECT setval(pg_get_serial_sequence('login_events', 'event_id'), COALESCE((SELECT MAX(event_id) FROM login_events), 1));

-- 3. Update planner statistics on user tables (avoids system catalog warnings on managed Postgres)
ANALYZE users, merchants, transaction_types, wallets, beneficiaries, transactions, ledger_entries, fraud_flags, login_events;

-- 4. Verify row counts against README.txt (294,351 total rows)
SELECT 'users' AS table_name, COUNT(*) AS total_rows, 10000 AS expected_rows FROM users
UNION ALL SELECT 'merchants', COUNT(*), 1200 FROM merchants
UNION ALL SELECT 'transaction_types', COUNT(*), 5 FROM transaction_types
UNION ALL SELECT 'wallets', COUNT(*), 10000 FROM wallets
UNION ALL SELECT 'beneficiaries', COUNT(*), 15000 FROM beneficiaries
UNION ALL SELECT 'transactions', COUNT(*), 76583 FROM transactions
UNION ALL SELECT 'ledger_entries', COUNT(*), 147638 FROM ledger_entries
UNION ALL SELECT 'fraud_flags', COUNT(*), 2800 FROM fraud_flags
UNION ALL SELECT 'login_events', COUNT(*), 31125 FROM login_events
ORDER BY table_name;
