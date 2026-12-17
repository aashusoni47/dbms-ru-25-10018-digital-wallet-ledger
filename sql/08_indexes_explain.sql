
-- ============================================================
-- PROJECT 03: DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- FILE: sql/08_indexes_explain.sql
-- STUDENT: Aashutosh Soni | ERP NO.: RU-25-10018 | PostgreSQL 18.6
--
-- PURPOSE:
-- Analyze query execution plans and index usage.
--
-- IMPORTANT:
-- Run 03_indexes.sql before executing this file.
-- ============================================================


-- ============================================================
-- SECTION 1: UPDATE TABLE STATISTICS
-- ============================================================

ANALYZE users;
ANALYZE wallets;
ANALYZE merchants;
ANALYZE transactions;
ANALYZE ledger_entries;
ANALYZE beneficiaries;
ANALYZE fraud_flags;
ANALYZE login_events;


-- ============================================================
-- SECTION 2: VERIFY EXISTING INDEXES
-- ============================================================

SELECT
    schemaname,
    tablename,
    indexname,
    indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN (
      'users',
      'wallets',
      'merchants',
      'transactions',
      'ledger_entries',
      'beneficiaries',
      'fraud_flags',
      'login_events'
  )
ORDER BY tablename, indexname;


-- ============================================================
-- SECTION 3: QUERY EXECUTION PLANS
-- ============================================================


-- Q1. LEDGER ENTRIES BY WALLET
-- Checks wallet-specific ledger retrieval and ordering.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    entry_id,
    txn_id,
    wallet_id,
    direction,
    amount,
    created_at,
    balance_after
FROM ledger_entries
WHERE wallet_id = 2
ORDER BY created_at, entry_id;


-- Q2. TRANSACTIONS BY SENDER AND STATUS
-- Checks transaction filtering and date ordering.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    txn_id,
    from_wallet_id,
    to_wallet_id,
    amount,
    status,
    created_at
FROM transactions
WHERE from_wallet_id = 2
  AND status = 'success'
ORDER BY created_at DESC;


-- Q3. TRANSACTIONS BY RECEIVER
-- Checks receiver-wallet transaction lookup.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    txn_id,
    from_wallet_id,
    to_wallet_id,
    amount,
    created_at
FROM transactions
WHERE to_wallet_id = 2
ORDER BY created_at DESC;


-- Q4. LEDGER ENTRIES BY TRANSACTION
-- Checks retrieval of both ledger entries for a transaction.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    entry_id,
    txn_id,
    wallet_id,
    direction,
    amount
FROM ledger_entries
WHERE txn_id = 1;


-- Q5. FAILED LOGIN EVENTS BY USER
-- Checks user-specific login history retrieval.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    event_id,
    user_id,
    device_id,
    ip_address,
    login_at,
    success,
    city
FROM login_events
WHERE user_id = 2
  AND success = FALSE
ORDER BY login_at DESC;


-- Q6. FRAUD FLAGS BY TRANSACTION
-- Checks fraud investigation lookup.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    flag_id,
    txn_id,
    rule_name,
    risk_score,
    flagged_at,
    outcome
FROM fraud_flags
WHERE txn_id = 1;


-- Q7. BENEFICIARIES BY USER
-- Checks saved-beneficiary lookup.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    beneficiary_id,
    user_id,
    beneficiary_user_id,
    nickname,
    added_on
FROM beneficiaries
WHERE user_id = 2;


-- Q8. TRANSACTIONS WITHIN A DATE RANGE
-- Checks date-based transaction filtering.

EXPLAIN (ANALYZE, BUFFERS)
SELECT
    txn_id,
    type_id,
    from_wallet_id,
    to_wallet_id,
    amount,
    status,
    created_at
FROM transactions
WHERE created_at >= TIMESTAMP '2025-03-01 00:00:00'
  AND created_at < TIMESTAMP '2025-04-01 00:00:00'
ORDER BY created_at;


-- ============================================================
-- SECTION 4: SUMMARY
-- ============================================================

-- Inspect the execution plans above for:
--
-- 1. Index Scan
-- 2. Index Only Scan
-- 3. Bitmap Index Scan
-- 4. Sequential Scan
-- 5. Actual Execution Time
-- 6. Shared Hit Blocks
-- 7. Shared Read Blocks
--
-- PostgreSQL chooses the execution plan based on its cost
-- estimates and available table statistics.
--
-- An index existing does not guarantee that PostgreSQL
-- will use it for every query.
--
-- A Sequential Scan can be appropriate when a large
-- proportion of a table must be retrieved.
--
-- ============================================================
-- END OF FILE
-- ============================================================
