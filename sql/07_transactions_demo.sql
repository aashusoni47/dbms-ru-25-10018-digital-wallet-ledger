/*
===============================================================================
QUESTION 25 - TRANSACTION MANAGEMENT & CONCURRENCY EXPERIMENTS
Student: Aashutosh Soni | ERP: RU-25-10018

HOW TO RUN TWO-SESSION EXPERIMENTS MANUALLY IN pgAdmin / psql:
1. Open TWO Query Tool / psql tabs connected to digital_wallet_db (Session A & B).
2. Run the commented Session A and Session B blocks below in exact step order.
3. When project.sql runs top-to-bottom, it safely creates q25_wallet_demo and
   sp_transfer_with_retry() without transaction-state warnings.
===============================================================================
*/

-- STEP 0: Safe isolated demo table for two-session concurrency testing
DROP TABLE IF EXISTS q25_wallet_demo;

CREATE TABLE q25_wallet_demo (
    wallet_id INT PRIMARY KEY,
    balance   NUMERIC(12, 2) NOT NULL
);

INSERT INTO q25_wallet_demo (wallet_id, balance)
VALUES (1, 100.00), (2, 100.00);

/*
-------------------------------------------------------------------------------
STEP 1 - LOST UPDATE UNDER READ COMMITTED (Two Sessions)
-------------------------------------------------------------------------------
-- SESSION A:
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT balance FROM q25_wallet_demo WHERE wallet_id = 1; -- reads 100.00

-- SESSION B:
BEGIN TRANSACTION ISOLATION LEVEL READ COMMITTED;
SELECT balance FROM q25_wallet_demo WHERE wallet_id = 1; -- reads 100.00

-- SESSION A:
UPDATE q25_wallet_demo SET balance = 90.00 WHERE wallet_id = 1;
COMMIT;

-- SESSION B:
UPDATE q25_wallet_demo SET balance = 90.00 WHERE wallet_id = 1; -- overwrites A!
COMMIT;

-- VERIFY: balance = 90.00 (Session A's deduction was lost instead of 80.00).

-------------------------------------------------------------------------------
STEP 2 - PREVENT LOST UPDATE USING SERIALIZABLE
-------------------------------------------------------------------------------
-- RESET:
UPDATE q25_wallet_demo SET balance = 100.00 WHERE wallet_id = 1;

-- SESSION A:
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT balance FROM q25_wallet_demo WHERE wallet_id = 1;

-- SESSION B:
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
SELECT balance FROM q25_wallet_demo WHERE wallet_id = 1;

-- SESSION A:
UPDATE q25_wallet_demo SET balance = 90.00 WHERE wallet_id = 1;
COMMIT;

-- SESSION B:
UPDATE q25_wallet_demo SET balance = 90.00 WHERE wallet_id = 1;
-- FAILS with SQLSTATE 40001: ERROR: could not serialize access due to concurrent update
ROLLBACK;
-- Retry cleanly:
BEGIN TRANSACTION ISOLATION LEVEL SERIALIZABLE;
UPDATE q25_wallet_demo SET balance = balance - 10.00 WHERE wallet_id = 1;
COMMIT; -- balance = 80.00

-------------------------------------------------------------------------------
STEP 3 - NON-REPEATABLE READ UNDER READ COMMITTED vs SERIALIZABLE
-------------------------------------------------------------------------------
-- Under READ COMMITTED: Session A reads 100.00, Session B updates to 120.00 & commits,
-- Session A re-reads and observes 120.00 (non-repeatable read).
-- Under SERIALIZABLE: Session A continues reading 100.00 from its snapshot until COMMIT.

-------------------------------------------------------------------------------
STEP 4 - DEADLOCK WITH OPPOSITE TRANSFERS & RETRY
-------------------------------------------------------------------------------
-- SESSION A: BEGIN; UPDATE q25_wallet_demo SET balance = balance - 10 WHERE wallet_id = 1;
-- SESSION B: BEGIN; UPDATE q25_wallet_demo SET balance = balance - 10 WHERE wallet_id = 2;
-- SESSION A: UPDATE q25_wallet_demo SET balance = balance + 10 WHERE wallet_id = 2; (waits)
-- SESSION B: UPDATE q25_wallet_demo SET balance = balance + 10 WHERE wallet_id = 1; (SQLSTATE 40P01)
-- Prevention: sp_transfer locks wallets in ascending wallet_id order (ORDER BY wallet_id FOR UPDATE).
*/

-- STEP 5: Automated PL/pgSQL retry wrapper for SQLSTATE 40001 / 40P01
CREATE OR REPLACE PROCEDURE sp_transfer_with_retry(
    IN    p_from_wallet     INT,
    IN    p_to_wallet       INT,
    IN    p_amount          NUMERIC(12, 2),
    IN    p_idempotency_key VARCHAR(20),
    IN    p_max_retries     INT DEFAULT 3,
    INOUT p_txn_id          INT DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_attempt INT := 0;
BEGIN
    LOOP
        v_attempt := v_attempt + 1;
        BEGIN
            CALL sp_transfer(p_from_wallet, p_to_wallet, p_amount, p_idempotency_key, p_txn_id);
            RETURN;
        EXCEPTION
            WHEN serialization_failure OR deadlock_detected THEN
                IF v_attempt >= p_max_retries THEN
                    RAISE EXCEPTION 'Transfer aborted after % retries: %', v_attempt, SQLERRM;
                END IF;
                PERFORM pg_sleep(0.05 * v_attempt);
        END;
    END LOOP;
END;
$$;
