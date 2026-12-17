-- =============================================================================
-- PROJECT 03 : DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- File       : sql/05_functions_procedures.sql
-- Student    : Aashutosh Soni | ERP No.: RU-25-10018 | PostgreSQL 18.6
-- Covers     : Q18 (fn_wallet_balance), Q19 (fn_daily_spent),
--              Q20 (sp_transfer), Q21 (sp_bulk_payout)
-- =============================================================================

-- Q18. FUNCTION: fn_wallet_balance


CREATE OR REPLACE FUNCTION fn_wallet_balance(
    p_wallet_id INT,
    p_as_of TIMESTAMP
)
RETURNS NUMERIC(14,2)
LANGUAGE SQL
STABLE
AS $$
    SELECT COALESCE(
        (
            SELECT le.balance_after
            FROM ledger_entries le
            WHERE le.wallet_id = p_wallet_id
              AND le.created_at <= p_as_of
            ORDER BY le.created_at DESC, le.entry_id DESC
            LIMIT 1
        ),
        0.00
    );
$$;



-- Q19. FUNCTION: fn_daily_spent

CREATE OR REPLACE FUNCTION fn_daily_spent(
    p_wallet_id INT,
    p_day DATE
)
RETURNS NUMERIC(14,2)
LANGUAGE SQL
STABLE
AS $$
    SELECT COALESCE(SUM(le.amount), 0.00)
    FROM ledger_entries le
    JOIN transactions t ON t.txn_id = le.txn_id
    WHERE le.wallet_id = p_wallet_id
      AND le.direction = 'D'
      AND t.status = 'success'
      AND le.created_at >= p_day::TIMESTAMP
      AND le.created_at < (p_day + 1)::TIMESTAMP;
$$;



-- ============================================================
-- Q20. PROCEDURE: TRANSFER
-- Lock both wallets in ID order, check balance, status and
-- daily limit, insert transaction and two ledger rows.
-- Repeated idempotency keys return the earlier transaction.
-- ============================================================

-- STEP 1: Create and initialize sequences

CREATE SEQUENCE IF NOT EXISTS transactions_txn_id_seq;

SELECT setval(
    'transactions_txn_id_seq',
    (SELECT COALESCE(MAX(txn_id), 0) + 1 FROM transactions),
    FALSE
);

CREATE SEQUENCE IF NOT EXISTS ledger_entries_entry_id_seq;

SELECT setval(
    'ledger_entries_entry_id_seq',
    (SELECT COALESCE(MAX(entry_id), 0) + 1 FROM ledger_entries),
    FALSE
);


-- STEP 2: Create transfer procedure

CREATE OR REPLACE PROCEDURE sp_transfer(
    IN p_from_wallet INT,
    IN p_to_wallet INT,
    IN p_amount NUMERIC(12,2),
    IN p_idempotency_key VARCHAR(20),
    INOUT p_txn_id INT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_from_balance NUMERIC(14,2);
    v_to_balance NUMERIC(14,2);
    v_from_status VARCHAR(10);
    v_to_status VARCHAR(10);
    v_daily_limit NUMERIC(10,2);
    v_daily_spent NUMERIC(14,2);
    v_now TIMESTAMP;
BEGIN
    -- Validate inputs
    IF p_from_wallet = p_to_wallet THEN
        RAISE EXCEPTION 'Sender and receiver wallets cannot be the same';
    END IF;

    IF p_amount IS NULL OR p_amount <= 0 THEN
        RAISE EXCEPTION 'Transfer amount must be greater than zero';
    END IF;

    IF p_idempotency_key IS NULL
       OR LENGTH(p_idempotency_key) = 0 THEN
        RAISE EXCEPTION 'Idempotency key cannot be empty';
    END IF;

    -- Serialize requests using the same idempotency key
    PERFORM pg_advisory_xact_lock(
        hashtext(p_idempotency_key)
    );

    -- Return the previous transaction for a repeated key
    SELECT txn_id
    INTO p_txn_id
    FROM transactions
    WHERE idempotency_key = p_idempotency_key;

    IF FOUND THEN
        RETURN;
    END IF;

    -- Lock both wallets in ascending ID order
    PERFORM wallet_id
    FROM wallets
    WHERE wallet_id IN (p_from_wallet, p_to_wallet)
    ORDER BY wallet_id
    FOR UPDATE;

    -- Read sender details
    SELECT balance, status, daily_limit
    INTO v_from_balance, v_from_status, v_daily_limit
    FROM wallets
    WHERE wallet_id = p_from_wallet;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Sender wallet does not exist';
    END IF;

    -- Read receiver details
    SELECT balance, status
    INTO v_to_balance, v_to_status
    FROM wallets
    WHERE wallet_id = p_to_wallet;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Receiver wallet does not exist';
    END IF;

    -- Validate wallet status
    IF v_from_status <> 'active' THEN
        RAISE EXCEPTION 'Sender wallet is not active';
    END IF;

    IF v_to_status <> 'active' THEN
        RAISE EXCEPTION 'Receiver wallet is not active';
    END IF;

    -- Validate sender balance (allow Bank Settlement contra-wallet wallet_id = 1)
    IF p_from_wallet <> 1 AND v_from_balance < p_amount THEN
        RAISE EXCEPTION 'Insufficient wallet balance';
    END IF;

    -- Validate daily spending limit
    v_now := clock_timestamp();

    v_daily_spent := fn_daily_spent(
        p_from_wallet,
        v_now::DATE
    );

    IF v_daily_spent + p_amount > v_daily_limit THEN
        RAISE EXCEPTION 'Daily spending limit exceeded';
    END IF;

    -- Insert transaction record
    p_txn_id := nextval('transactions_txn_id_seq');

    INSERT INTO transactions (
        txn_id,
        type_id,
        from_wallet_id,
        to_wallet_id,
        amount,
        created_at,
        status,
        idempotency_key,
        channel,
        is_fraud
    )
    VALUES (
        p_txn_id,
        1,
        p_from_wallet,
        p_to_wallet,
        p_amount,
        v_now,
        'success',
        p_idempotency_key,
        'app',
        FALSE
    );

    -- Insert sender debit ledger entry
    INSERT INTO ledger_entries (
        entry_id,
        txn_id,
        wallet_id,
        direction,
        amount,
        created_at,
        balance_after
    )
    VALUES (
        nextval('ledger_entries_entry_id_seq'),
        p_txn_id,
        p_from_wallet,
        'D',
        p_amount,
        v_now,
        v_from_balance - p_amount
    );

    -- Insert receiver credit ledger entry
    INSERT INTO ledger_entries (
        entry_id,
        txn_id,
        wallet_id,
        direction,
        amount,
        created_at,
        balance_after
    )
    VALUES (
        nextval('ledger_entries_entry_id_seq'),
        p_txn_id,
        p_to_wallet,
        'C',
        p_amount,
        v_now,
        v_to_balance + p_amount
    );

    RAISE NOTICE 'Transfer completed. Transaction ID: %', p_txn_id;

END;
$$;


-- STEP 3: Test transfer
-- Previously used test key: TEST_Q20_001
-- Repeating the same key should return the original transaction.

-- CALL sp_transfer(2, 3, 10.00, 'TEST_Q20_001', NULL);



-- ============================================================
-- Q21. PROCEDURE: BULK PAYOUT
-- Process multiple salary transfers.
-- Failed rows are logged and remaining rows continue.
-- ============================================================

-- STEP 1: Create failed payout log table

CREATE TABLE IF NOT EXISTS bulk_payout_failures (
    failure_id BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    from_wallet_id INT,
    to_wallet_id INT,
    amount NUMERIC(12,2),
    idempotency_key VARCHAR(20),
    error_message TEXT,
    failed_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);


-- STEP 2: Create composite type for payout items

DO $$
BEGIN
    CREATE TYPE payout_item AS (
        to_wallet_id INT,
        amount NUMERIC(12,2),
        idempotency_key VARCHAR(20)
    );
EXCEPTION
    WHEN duplicate_object THEN
        NULL;
END;
$$;


-- STEP 3: Create bulk payout procedure

CREATE OR REPLACE PROCEDURE sp_bulk_payout(
    IN p_from_wallet INT,
    IN p_payouts payout_item[]
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_item payout_item;
    v_txn_id INT;
BEGIN
    FOREACH v_item IN ARRAY p_payouts
    LOOP
        BEGIN
            v_txn_id := NULL;

            -- Process each payout independently
            CALL sp_transfer(
                p_from_wallet,
                v_item.to_wallet_id,
                v_item.amount,
                v_item.idempotency_key,
                v_txn_id
            );

            RAISE NOTICE
                'Payout successful. Receiver: %, Transaction: %',
                v_item.to_wallet_id,
                v_txn_id;

        EXCEPTION
            WHEN OTHERS THEN

                -- Log failure and continue with next payout
                INSERT INTO bulk_payout_failures (
                    from_wallet_id,
                    to_wallet_id,
                    amount,
                    idempotency_key,
                    error_message
                )
                VALUES (
                    p_from_wallet,
                    v_item.to_wallet_id,
                    v_item.amount,
                    v_item.idempotency_key,
                    SQLERRM
                );

                RAISE NOTICE
                    'Payout failed for receiver %: %',
                    v_item.to_wallet_id,
                    SQLERRM;
        END;
    END LOOP;

END;
$$;


-- STEP 4: Example bulk payout call
-- Example uses wallet 2 as sender.
-- Review balances and limits before executing.

-- CALL sp_bulk_payout(
--     2,
--     ARRAY[
--         ROW(3, 5.00, 'BULK_Q21_001')::payout_item,
--         ROW(999999, 5.00, 'BULK_Q21_002')::payout_item,
--         ROW(4, 5.00, 'BULK_Q21_003')::payout_item
--     ]
-- );

-- Check failed payouts
-- SELECT * FROM bulk_payout_failures ORDER BY failure_id;

