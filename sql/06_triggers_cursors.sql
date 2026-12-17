
-- =============================================================================
-- PROJECT 03 : DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- File       : sql/06_triggers_cursors.sql
-- Student    : Aashutosh Soni | ERP No.: RU-25-10018 | PostgreSQL 18.6
-- Covers     : Q22 (wallet balance trigger), Q23 (double-entry trigger),
--              Q24 (suspicious_login cursor)
-- =============================================================================

-- ============================================================
-- Q22. TRIGGER: UPDATE WALLET BALANCE
-- AFTER INSERT trigger on ledger_entries.
-- Updates wallet balance and blocks personal wallet overdrafts.
-- ============================================================

-- STEP 1: Create trigger function

CREATE OR REPLACE FUNCTION fn_update_wallet_balance()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_wallet_type VARCHAR(10);
BEGIN
    SELECT wallet_type
    INTO v_wallet_type
    FROM wallets
    WHERE wallet_id = NEW.wallet_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Wallet % does not exist', NEW.wallet_id;
    END IF;

    -- Debit entry
    IF NEW.direction = 'D' THEN

        IF v_wallet_type = 'personal' AND NEW.wallet_id <> 1 THEN

            UPDATE wallets
            SET balance = balance - NEW.amount
            WHERE wallet_id = NEW.wallet_id
              AND balance >= NEW.amount;

            IF NOT FOUND THEN
                RAISE EXCEPTION
                    'Insufficient balance in personal wallet %',
                    NEW.wallet_id;
            END IF;

        ELSE
            UPDATE wallets
            SET balance = balance - NEW.amount
            WHERE wallet_id = NEW.wallet_id;
        END IF;

    -- Credit entry
    ELSIF NEW.direction = 'C' THEN

        UPDATE wallets
        SET balance = balance + NEW.amount
        WHERE wallet_id = NEW.wallet_id;

    END IF;

    RETURN NEW;
END;
$$;


-- STEP 2: Create AFTER INSERT trigger

DROP TRIGGER IF EXISTS trg_update_wallet_balance
ON ledger_entries;

CREATE TRIGGER trg_update_wallet_balance
AFTER INSERT ON ledger_entries
FOR EACH ROW
EXECUTE FUNCTION fn_update_wallet_balance();



-- ============================================================
-- Q23. TRIGGER: DOUBLE-ENTRY LEDGER VALIDATION
-- Deferred constraint trigger.
-- Checks at COMMIT that total debits equal total credits.
-- ============================================================

-- STEP 1: Create validation function

CREATE OR REPLACE FUNCTION fn_check_double_entry()
RETURNS TRIGGER
LANGUAGE plpgsql
AS $$
DECLARE
    v_debits NUMERIC(14,2);
    v_credits NUMERIC(14,2);
    v_txn_id INT;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_txn_id := OLD.txn_id;
    ELSE
        v_txn_id := NEW.txn_id;
    END IF;

    SELECT
        COALESCE(SUM(amount) FILTER (WHERE direction = 'D'), 0),
        COALESCE(SUM(amount) FILTER (WHERE direction = 'C'), 0)
    INTO v_debits, v_credits
    FROM ledger_entries
    WHERE txn_id = v_txn_id;

    IF v_debits <> v_credits THEN
        RAISE EXCEPTION
            'Double-entry validation failed for transaction %. Debits: %, Credits: %',
            v_txn_id, v_debits, v_credits;
    END IF;

    RETURN NULL;
END;
$$;


-- STEP 2: Create deferred constraint trigger

DROP TRIGGER IF EXISTS trg_validate_double_entry
ON ledger_entries;

CREATE CONSTRAINT TRIGGER trg_validate_double_entry
AFTER INSERT OR UPDATE OR DELETE
ON ledger_entries
DEFERRABLE INITIALLY DEFERRED
FOR EACH ROW
EXECUTE FUNCTION fn_check_double_entry();



-- ============================================================
-- Q24. CURSOR: SUSPICIOUS LOGIN DETECTION
-- Find users with 3 or more failed logins followed by a
-- successful login from a different city within 30 minutes.
-- Insert suspicious_login fraud flags for their next transaction.
-- ============================================================

DO $$
DECLARE
    suspicious_cursor CURSOR FOR
        WITH suspicious_users AS (
            SELECT DISTINCT ON (s.user_id)
                s.user_id,
                s.login_at
            FROM login_events s
            JOIN users u ON u.user_id = s.user_id
            WHERE s.success = TRUE
              AND s.city <> u.city
              AND (
                  SELECT COUNT(*)
                  FROM login_events f
                  WHERE f.user_id = s.user_id
                    AND f.success = FALSE
                    AND f.login_at <= s.login_at
                    AND f.login_at >= s.login_at - INTERVAL '30 minutes'
              ) >= 3
            ORDER BY s.user_id, s.login_at ASC
        )
        SELECT
            su.user_id,
            su.login_at,
            next_txn.txn_id
        FROM suspicious_users su
        JOIN wallets w ON w.user_id = su.user_id
        JOIN LATERAL (
            SELECT t.txn_id
            FROM transactions t
            WHERE t.from_wallet_id = w.wallet_id
              AND t.created_at >= su.login_at
            ORDER BY t.created_at, t.txn_id
            LIMIT 1
        ) next_txn ON TRUE;

    v_record RECORD;
    v_inserted_count INT := 0;

BEGIN
    OPEN suspicious_cursor;

    LOOP
        FETCH suspicious_cursor INTO v_record;
        EXIT WHEN NOT FOUND;

        INSERT INTO fraud_flags (
            txn_id,
            rule_name,
            risk_score,
            flagged_at,
            reviewed_by,
            outcome
        )
        SELECT
            v_record.txn_id,
            'suspicious_login',
            90,
            v_record.login_at,
            'system',
            'pending'
        WHERE NOT EXISTS (
            SELECT 1
            FROM fraud_flags ff
            WHERE ff.txn_id = v_record.txn_id
              AND ff.rule_name = 'suspicious_login'
        );

        IF FOUND THEN
            v_inserted_count := v_inserted_count + 1;
        END IF;

    END LOOP;

    CLOSE suspicious_cursor;

    RAISE NOTICE
        'Suspicious login flags inserted: %',
        v_inserted_count;
END;
$$;


-- STEP 2: Diagnostic query (3+ failed logins within 30 mins followed by success in non-home city)
SELECT
    s.user_id,
    u.city AS home_city,
    s.event_id AS successful_event_id,
    s.login_at AS successful_login,
    s.city AS success_city,
    COUNT(f.event_id) AS failed_attempts
FROM login_events s
JOIN users u ON u.user_id = s.user_id
JOIN login_events f
    ON f.user_id = s.user_id
   AND f.success = FALSE
   AND f.login_at <= s.login_at
   AND f.login_at >= s.login_at - INTERVAL '30 minutes'
WHERE s.success = TRUE
  AND s.city <> u.city
GROUP BY s.user_id, u.city, s.event_id, s.login_at, s.city
HAVING COUNT(f.event_id) >= 3
ORDER BY s.login_at
LIMIT 25;

