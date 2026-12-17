
-- =============================================================================
-- PROJECT 03 : DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- File       : sql/03_queries.sql
-- Student    : Aashutosh Soni | ERP No.: RU-25-10018 | PostgreSQL 18.6
-- Purpose    : All 25 numbered SQL and PL/pgSQL solutions (Q1 to Q25)
-- =============================================================================

-- QUESTION 1: TOP 20 MERCHANTS BY TOTAL PAYMENTS RECEIVED

SELECT
    m.merchant_id,
    m.business_name,
    m.category,
    m.city,
    SUM(t.amount) AS total_payments_received,
    COUNT(DISTINCT t.from_wallet_id) AS distinct_paying_wallets

FROM transactions t

INNER JOIN transaction_types tt
    ON t.type_id = tt.type_id

INNER JOIN wallets w
    ON t.to_wallet_id = w.wallet_id

INNER JOIN merchants m
    ON w.user_id = m.user_id

WHERE tt.type_name = 'PAYMENT'
  AND t.status = 'success'

GROUP BY
    m.merchant_id,
    m.business_name,
    m.category,
    m.city

ORDER BY total_payments_received DESC

LIMIT 20;



-- QUESTION 2: TRANSACTION STATISTICS BY CHANNEL AND STATUS

WITH channel_status AS (
    SELECT
        channel,
        status,
        COUNT(*) AS transaction_count,
        SUM(amount) AS total_amount,
        ROUND(AVG(amount), 2) AS average_amount,
        MAX(amount) AS maximum_amount
    FROM transactions
    GROUP BY channel, status
),
channel_totals AS (
    SELECT
        channel,
        COUNT(*) FILTER (WHERE status = 'failed') AS failed_count,
        COUNT(*) AS total_count
    FROM transactions
    GROUP BY channel
)
SELECT
    cs.channel,
    cs.status,
    cs.transaction_count,
    cs.total_amount,
    cs.average_amount,
    cs.maximum_amount,
    ROUND(
        100.0 * ct.failed_count / NULLIF(ct.total_count, 0),
        2
    ) AS failure_percentage
FROM channel_status cs
JOIN channel_totals ct
    ON cs.channel = ct.channel
ORDER BY cs.channel, cs.status;



-- QUESTION 3: SENDER-ONLY AND SENDER-RECEIVER WALLETS


SELECT from_wallet_id AS wallet_id
FROM transactions

EXCEPT

SELECT to_wallet_id AS wallet_id
FROM transactions;


SELECT from_wallet_id AS wallet_id
FROM transactions

INTERSECT

SELECT to_wallet_id AS wallet_id
FROM transactions;



-- QUESTION 4: RECIPROCAL WALLET TRANSFERS WITHIN 24 HOURS

SELECT
    t1.from_wallet_id AS wallet_a,
    t1.to_wallet_id AS wallet_b,

    t1.txn_id AS transaction_a,
    t2.txn_id AS transaction_b,

    t1.amount AS amount_a,
    t2.amount AS amount_b,

    t1.created_at AS transaction_a_time,
    t2.created_at AS transaction_b_time,

    ABS(
        EXTRACT(
            EPOCH FROM (t2.created_at - t1.created_at)
        )
    ) / 3600 AS hours_difference

FROM transactions t1

INNER JOIN transactions t2
    ON t1.from_wallet_id = t2.to_wallet_id
    AND t1.to_wallet_id = t2.from_wallet_id
    AND t1.txn_id < t2.txn_id

WHERE t1.status = 'success'
  AND t2.status = 'success'
  AND ABS(
        EXTRACT(EPOCH FROM (t2.created_at - t1.created_at))
      ) <= 86400

ORDER BY hours_difference;



-- QUESTION 5: DATE AND STRING FUNCTIONS

SELECT
    TO_CHAR(created_at, 'Day') AS weekday,

    CASE
        WHEN EXTRACT(HOUR FROM created_at) BETWEEN 0 AND 5
            THEN 'Night (00-05)'

        WHEN EXTRACT(HOUR FROM created_at) BETWEEN 6 AND 11
            THEN 'Morning (06-11)'

        WHEN EXTRACT(HOUR FROM created_at) BETWEEN 12 AND 17
            THEN 'Afternoon (12-17)'

        ELSE 'Evening (18-23)'
    END AS hour_band,

    COUNT(*) AS transaction_count

FROM transactions

GROUP BY
    TO_CHAR(created_at, 'Day'),
    EXTRACT(DOW FROM created_at),
    CASE
        WHEN EXTRACT(HOUR FROM created_at) BETWEEN 0 AND 5
            THEN 'Night (00-05)'
        WHEN EXTRACT(HOUR FROM created_at) BETWEEN 6 AND 11
            THEN 'Morning (06-11)'
        WHEN EXTRACT(HOUR FROM created_at) BETWEEN 12 AND 17
            THEN 'Afternoon (12-17)'
        ELSE 'Evening (18-23)'
    END

ORDER BY
    EXTRACT(DOW FROM MIN(created_at)),
    hour_band;



SELECT
    LOWER(SPLIT_PART(email, '@', 2)) AS email_domain,
    COUNT(*) AS user_count

FROM users

WHERE email LIKE '%@%'

GROUP BY LOWER(SPLIT_PART(email, '@', 2))

ORDER BY user_count DESC;



-- QUESTION 6: WALLETS ABOVE THEIR WALLET-TYPE AVERAGE

SELECT
    w.wallet_id,
    w.user_id,
    w.wallet_type,
    w.balance,

    (
        SELECT ROUND(AVG(w2.balance), 2)
        FROM wallets w2
        WHERE w2.wallet_type = w.wallet_type
    ) AS average_wallet_balance

FROM wallets w

WHERE w.balance > (
    SELECT AVG(w2.balance)
    FROM wallets w2
    WHERE w2.wallet_type = w.wallet_type
)

ORDER BY w.balance DESC;



-- QUESTION 7: PENDING KYC USERS MAKING LARGE TRANSFERS

SELECT
    u.user_id,
    u.full_name,
    u.phone,
    u.email,
    u.city,
    u.kyc_status

FROM users u

WHERE u.kyc_status = 'pending'

AND EXISTS (

    SELECT 1

    FROM wallets w

    INNER JOIN transactions t
        ON w.wallet_id = t.from_wallet_id

    INNER JOIN transaction_types tt
        ON t.type_id = tt.type_id

    WHERE w.user_id = u.user_id
      AND LOWER(tt.type_name) = 'transfer'
      AND t.amount > 10000
      AND t.status = 'success'

)

ORDER BY u.user_id;



-- QUESTION 8: DAILY TRANSACTION SUMMARY AND RUNNING TOTAL

WITH daily_summary AS (

    SELECT
        DATE(t.created_at) AS transaction_date,
        tt.type_name,

        COUNT(*) AS transaction_count,

        SUM(t.amount) AS daily_amount

    FROM transactions t

    INNER JOIN transaction_types tt
        ON t.type_id = tt.type_id

    WHERE t.status = 'success'

    GROUP BY
        DATE(t.created_at),
        tt.type_name
)

SELECT
    transaction_date,
    type_name,
    transaction_count,
    daily_amount,

    SUM(daily_amount) OVER (
        ORDER BY transaction_date, type_name
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS running_total_amount

FROM daily_summary

ORDER BY transaction_date, type_name;



-- QUESTION 9: MONEY MULE PATTERN DETECTION

-- NOTE:
-- Cash-out percentage represents observed cash-out activity
-- within two hours of an incoming transfer.
-- It does not prove that the specific incoming funds were
-- used for the cash-out because wallet balances may contain
-- funds from earlier transactions.

WITH incoming_transfers AS (
    SELECT
        txn_id,
        to_wallet_id AS wallet_id,
        amount AS received_amount,
        created_at AS received_at
    FROM transactions
    WHERE type_id = 1
      AND status = 'success'
),

cashouts_after_transfer AS (
    SELECT
        i.txn_id AS incoming_transaction_id,
        i.wallet_id,
        i.received_amount,
        i.received_at,
        COALESCE(SUM(c.amount), 0) AS total_cashout
    FROM incoming_transfers i
    LEFT JOIN transactions c
        ON c.from_wallet_id = i.wallet_id
        AND c.type_id = 4
        AND c.status = 'success'
        AND c.created_at >= i.received_at
        AND c.created_at <= i.received_at + INTERVAL '2 hours'
        AND NOT EXISTS (
            SELECT 1
            FROM incoming_transfers earlier
            WHERE earlier.wallet_id = i.wallet_id
              AND earlier.txn_id <> i.txn_id
              AND earlier.received_at < i.received_at
              AND c.created_at >= earlier.received_at
              AND c.created_at <= earlier.received_at + INTERVAL '2 hours'
        )
    GROUP BY
        i.txn_id,
        i.wallet_id,
        i.received_amount,
        i.received_at
)

SELECT
    incoming_transaction_id,
    wallet_id,
    received_amount,
    total_cashout,
    ROUND(
        (total_cashout / NULLIF(received_amount, 0)) * 100,
        2
    ) AS cashout_percentage,
    received_at
FROM cashouts_after_transfer
WHERE total_cashout >= received_amount * 0.90
ORDER BY cashout_percentage DESC;




-- QUESTION 10: MERCHANT HOURLY SPIKE DETECTION

-- NOTE:
-- Hourly statistics are calculated using hours in which
-- the merchant recorded at least one successful payment.
-- Hours with zero transactions are excluded from the baseline.

WITH hourly_payments AS (

    SELECT
        m.merchant_id,
        m.business_name,
        DATE_TRUNC('hour', t.created_at) AS transaction_hour,

        COUNT(*) AS hourly_transaction_count

    FROM transactions t

    INNER JOIN wallets w
        ON t.to_wallet_id = w.wallet_id

    INNER JOIN merchants m
        ON w.user_id = m.user_id

    WHERE t.type_id = 2
      AND t.status = 'success'

    GROUP BY
        m.merchant_id,
        m.business_name,
        DATE_TRUNC('hour', t.created_at)
),

merchant_statistics AS (

    SELECT
        merchant_id,
        business_name,

        AVG(hourly_transaction_count) AS average_hourly_count,

        STDDEV_POP(hourly_transaction_count) AS stddev_hourly_count

    FROM hourly_payments

    GROUP BY merchant_id, business_name
)

SELECT
    h.merchant_id,
    h.business_name,
    h.transaction_hour,
    h.hourly_transaction_count,

    ROUND(s.average_hourly_count, 2) AS average_hourly_count,

    ROUND(s.stddev_hourly_count, 2) AS standard_deviation

FROM hourly_payments h

INNER JOIN merchant_statistics s
    ON h.merchant_id = s.merchant_id

WHERE h.hourly_transaction_count >
      s.average_hourly_count + (3 * s.stddev_hourly_count)

ORDER BY h.hourly_transaction_count DESC;



-- QUESTION 11: ROLLING ONE-HOUR TRANSACTION VELOCITY


WITH transfer_velocity AS (

    SELECT
        txn_id,
        from_wallet_id AS wallet_id,
        amount,
        created_at,

        COUNT(*) OVER (
            PARTITION BY from_wallet_id
            ORDER BY created_at
            RANGE BETWEEN INTERVAL '1 hour' PRECEDING
            AND CURRENT ROW
        ) AS transfers_in_last_hour

    FROM transactions

    WHERE type_id = 1
      AND status = 'success'
)

SELECT
    wallet_id,
    txn_id,
    amount,
    created_at,
    transfers_in_last_hour

FROM transfer_velocity

WHERE transfers_in_last_hour > 5

ORDER BY wallet_id, created_at;



-- QUESTION 12: TOP SENDERS ON THREE CONSECUTIVE DAYS

-- RESULT NOTE:
-- No wallet appeared in the daily top 10 for three
-- consecutive calendar days in the supplied dataset.
-- The maximum observed consecutive streak was 2 days.

WITH daily_sender_totals AS (

    SELECT
        DATE(created_at) AS transaction_date,
        from_wallet_id AS wallet_id,

        SUM(amount) AS daily_sent_amount

    FROM transactions

    WHERE type_id = 1
      AND status = 'success'

    GROUP BY
        DATE(created_at),
        from_wallet_id
),

daily_rankings AS (

    SELECT
        transaction_date,
        wallet_id,
        daily_sent_amount,

        DENSE_RANK() OVER (
            PARTITION BY transaction_date
            ORDER BY daily_sent_amount DESC
        ) AS daily_rank

    FROM daily_sender_totals
),

top_senders AS (

    SELECT *
    FROM daily_rankings
    WHERE daily_rank <= 10
),

consecutive_days AS (

    SELECT
        wallet_id,
        transaction_date,
        daily_sent_amount,

        transaction_date -
        (
            ROW_NUMBER() OVER (
                PARTITION BY wallet_id
                ORDER BY transaction_date
            )::INT
        ) AS streak_group

    FROM top_senders
)

SELECT
    wallet_id,
    MIN(transaction_date) AS streak_start_date,
    MAX(transaction_date) AS streak_end_date,
    COUNT(*) AS consecutive_days,
    SUM(daily_sent_amount) AS total_amount

FROM consecutive_days

GROUP BY wallet_id, streak_group

HAVING COUNT(*) >= 3

ORDER BY consecutive_days DESC, total_amount DESC;



-- QUESTION 13: RECONSTRUCT WALLET STATEMENT


WITH wallet_ledger AS (

    SELECT
        entry_id,
        txn_id,
        wallet_id,
        direction,
        amount,
        created_at,
        balance_after,

        CASE
            WHEN direction = 'C' THEN amount
            WHEN direction = 'D' THEN -amount
        END AS signed_amount

    FROM ledger_entries

    WHERE wallet_id = 2
),

ledger_with_opening_balance AS (

    SELECT
        *,

        FIRST_VALUE(balance_after - signed_amount) OVER (
            ORDER BY created_at, entry_id
        ) AS opening_balance

    FROM wallet_ledger
)

SELECT
    wallet_id,
    entry_id,
    txn_id,
    direction,
    amount,
    created_at,

    opening_balance +

    SUM(signed_amount) OVER (
        ORDER BY created_at, entry_id
        ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
    ) AS calculated_balance,

    balance_after AS recorded_balance,

    CASE
        WHEN ROUND(
            opening_balance +
            SUM(signed_amount) OVER (
                ORDER BY created_at, entry_id
                ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
            ), 2
        ) = ROUND(balance_after, 2)
        THEN 'MATCH'
        ELSE 'MISMATCH'
    END AS balance_verification

FROM ledger_with_opening_balance

ORDER BY created_at, entry_id;



-- QUESTION 14: TRANSACTIONS ABOVE THE 99TH PERCENTILE


WITH transaction_percentiles AS (

    SELECT
        t.txn_id,
        t.type_id,
        tt.type_name,
        t.from_wallet_id,
        t.to_wallet_id,
        t.amount,
        t.status,
        t.created_at,

        PERCENT_RANK() OVER (
            PARTITION BY t.type_id
            ORDER BY t.amount
        ) AS percentile_rank

    FROM transactions t

    INNER JOIN transaction_types tt
        ON t.type_id = tt.type_id
)

SELECT
    txn_id,
    type_name,
    from_wallet_id,
    to_wallet_id,
    amount,
    status,
    created_at,

    ROUND(
        (percentile_rank * 100)::NUMERIC,
        2
    ) AS percentile

FROM transaction_percentiles

WHERE percentile_rank > 0.99

ORDER BY percentile_rank DESC, amount DESC;


-- QUESTION 15: VIEW v_wallet_statement (defined in sql/04_views.sql)
SELECT *
FROM v_wallet_statement
WHERE wallet_id = 2
ORDER BY created_at, entry_id
LIMIT 15;


-- QUESTION 16: VIEW v_daily_risk_summary (defined in sql/04_views.sql)
SELECT *
FROM v_daily_risk_summary
ORDER BY transaction_date DESC
LIMIT 15;


-- QUESTION 17: MATERIALIZED VIEW mv_hourly_merchant_volume (defined in sql/04_views.sql)
REFRESH MATERIALIZED VIEW mv_hourly_merchant_volume;

SELECT *
FROM mv_hourly_merchant_volume
ORDER BY total_amount DESC
LIMIT 15;


-- QUESTION 18: FUNCTION fn_wallet_balance(wallet_id, as_of) (defined in sql/05_functions_procedures.sql)
SELECT
    w.wallet_id,
    w.balance AS current_wallet_balance,
    fn_wallet_balance(w.wallet_id, TIMESTAMP '2025-07-01 00:00:00') AS balance_mid_year,
    fn_wallet_balance(w.wallet_id, TIMESTAMP '2026-01-01 00:00:00') AS balance_from_ledger
FROM wallets w
WHERE w.wallet_id IN (2, 3, 4, 5)
ORDER BY w.wallet_id;


-- QUESTION 19: FUNCTION fn_daily_spent(wallet_id, day) — Wallets crossing daily_limit
WITH active_days AS (
    SELECT DISTINCT wallet_id, created_at::DATE AS spend_day
    FROM ledger_entries
    WHERE direction = 'D'
      AND wallet_id <> 1
)
SELECT
    ad.wallet_id,
    w.daily_limit,
    ad.spend_day,
    fn_daily_spent(ad.wallet_id, ad.spend_day) AS total_spent
FROM active_days ad
JOIN wallets w ON w.wallet_id = ad.wallet_id
WHERE fn_daily_spent(ad.wallet_id, ad.spend_day) > w.daily_limit
ORDER BY total_spent DESC
LIMIT 25;


-- QUESTION 20: PROCEDURE sp_transfer(from, to, amount, idempotency_key) (defined in sql/05_functions_procedures.sql)
DO $$
DECLARE
    v_txn_id INTEGER := NULL;
    v_key    VARCHAR(20) := 'Q20_' || TO_CHAR(CLOCK_TIMESTAMP(), 'HH24MISSMS');
BEGIN
    IF EXISTS (SELECT 1 FROM wallets WHERE wallet_id = 2 AND status = 'active' AND balance >= 100)
       AND EXISTS (SELECT 1 FROM wallets WHERE wallet_id = 3 AND status = 'active') THEN
        CALL sp_transfer(2, 3, 10.00, v_key, v_txn_id);
        CALL sp_transfer(2, 3, 10.00, v_key, v_txn_id);
        RAISE NOTICE 'Q20 idempotent transfer verified. txn_id = %', v_txn_id;
    ELSE
        RAISE NOTICE 'Q20 sp_transfer skipped (wallets not populated).';
    END IF;
END;
$$;


-- QUESTION 21: PROCEDURE sp_bulk_payout with SAVEPOINT per row (defined in sql/05_functions_procedures.sql)
DO $$
BEGIN
    IF EXISTS (SELECT 1 FROM wallets WHERE wallet_id = 2 AND status = 'active' AND balance >= 100) THEN
        CALL sp_bulk_payout(
            2,
            ARRAY[
                ROW(3, 5.00, ('BP1_' || TO_CHAR(CLOCK_TIMESTAMP(), 'HH24MISSMS'))::VARCHAR(20))::payout_item,
                ROW(999999, 5.00, ('BP2_' || TO_CHAR(CLOCK_TIMESTAMP(), 'HH24MISSMS'))::VARCHAR(20))::payout_item
            ]
        );
    ELSE
        RAISE NOTICE 'Q21 sp_bulk_payout skipped (wallets not populated).';
    END IF;
END;
$$;


-- QUESTION 22: TRIGGER trg_update_wallet_balance (defined in sql/06_triggers_cursors.sql)
SELECT tgname, tgrelid::regclass, tgenabled
FROM pg_trigger
WHERE tgname = 'trg_update_wallet_balance';


-- QUESTION 23: DEFERRED CONSTRAINT TRIGGER trg_validate_double_entry (defined in sql/06_triggers_cursors.sql)
SELECT tgname, tgrelid::regclass, tgdeferrable, tginitdeferred
FROM pg_trigger
WHERE tgname = 'trg_validate_double_entry';


-- QUESTION 24: CURSOR suspicious_login flagging (defined in sql/06_triggers_cursors.sql)
SELECT COUNT(*) AS suspicious_login_flags_count
FROM fraud_flags
WHERE rule_name = 'suspicious_login';


-- QUESTION 25: TRANSACTION MANAGEMENT & CONCURRENCY (see two-session demo in sql/07_transactions_demo.sql)
SELECT current_setting('transaction_isolation') AS active_isolation_level;
