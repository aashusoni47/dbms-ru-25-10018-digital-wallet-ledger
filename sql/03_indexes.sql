
-- ============================================================
-- PROJECT 3: DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- FILE: sql/03_indexes.sql
-- STUDENT: Aashutosh Soni | ERP NO.: RU-25-10018 | PostgreSQL 18.6
-- PURPOSE: Index creation and query optimization
-- ============================================================

CREATE INDEX IF NOT EXISTS idx_wallets_user
ON wallets(user_id);

CREATE INDEX IF NOT EXISTS idx_transactions_sender
ON transactions(from_wallet_id);

CREATE INDEX IF NOT EXISTS idx_transactions_receiver
ON transactions(to_wallet_id);

CREATE INDEX IF NOT EXISTS idx_transactions_type
ON transactions(type_id);

CREATE INDEX IF NOT EXISTS idx_transactions_created
ON transactions(created_at);

CREATE INDEX IF NOT EXISTS idx_transactions_status
ON transactions(status);

CREATE INDEX IF NOT EXISTS idx_ledger_wallet
ON ledger_entries(wallet_id);

CREATE INDEX IF NOT EXISTS idx_ledger_transaction
ON ledger_entries(txn_id);

CREATE INDEX IF NOT EXISTS idx_ledger_created
ON ledger_entries(created_at);

CREATE INDEX IF NOT EXISTS idx_fraud_transaction
ON fraud_flags(txn_id);

CREATE INDEX IF NOT EXISTS idx_login_user
ON login_events(user_id);

CREATE INDEX IF NOT EXISTS idx_login_timestamp
ON login_events(login_at);

-- Update table statistics for the query planner
ANALYZE users, merchants, transaction_types, wallets, beneficiaries, transactions, ledger_entries, fraud_flags, login_events;
