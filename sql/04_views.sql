-- =============================================================================
-- PROJECT 03 : DIGITAL WALLET AND BANKING LEDGER SYSTEM
-- File       : sql/04_views.sql
-- Student    : Aashutosh Soni | ERP No.: RU-25-10018 | PostgreSQL 18.6
-- Covers     : Q15 (v_wallet_statement), Q16 (v_daily_risk_summary),
--              Q17 (mv_hourly_merchant_volume)
-- =============================================================================

-- Q15. VIEW: WALLET STATEMENT


CREATE OR REPLACE VIEW v_wallet_statement AS

WITH signed_entries AS (
    SELECT
        entry_id,
        wallet_id,
        txn_id,
        direction,
        amount,
        created_at,
        balance_after,
        CASE
            WHEN direction = 'D' THEN -amount
            WHEN direction = 'C' THEN amount
        END AS signed_amount
    FROM ledger_entries
),

balance_calculation AS (
    SELECT
        wallet_id,
        txn_id,
        direction,
        amount,
        created_at,

        FIRST_VALUE(balance_after - signed_amount) OVER (
            PARTITION BY wallet_id
            ORDER BY created_at, entry_id
        ) AS opening_balance,

        SUM(signed_amount) OVER (
            PARTITION BY wallet_id
            ORDER BY created_at, entry_id
            ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW
        ) AS cumulative_change

    FROM signed_entries
)

SELECT
    wallet_id,
    txn_id,
    direction,
    amount,
    created_at,
    opening_balance + cumulative_change AS running_balance
FROM balance_calculation;



-- Q16. VIEW: DAILY RISK SUMMARY

CREATE OR REPLACE VIEW v_daily_risk_summary AS

SELECT
    DATE(t.created_at) AS transaction_date,

    COUNT(*) AS total_transactions,

    ROUND(
        100.0 * COUNT(*) FILTER (
            WHERE t.status = 'failed'
        ) / NULLIF(COUNT(*), 0),
        2
    ) AS failed_percentage,

    COUNT(*) FILTER (
        WHERE t.is_fraud = TRUE
    ) AS fraud_count,

    COUNT(*) FILTER (
        WHERE EXISTS (
            SELECT 1
            FROM fraud_flags ff
            WHERE ff.txn_id = t.txn_id
        )
    ) AS flagged_count

FROM transactions t

GROUP BY DATE(t.created_at);



-- Q17. MATERIALIZED VIEW:

DROP MATERIALIZED VIEW IF EXISTS mv_hourly_merchant_volume;

CREATE MATERIALIZED VIEW mv_hourly_merchant_volume AS

SELECT
    DATE_TRUNC('hour', t.created_at) AS transaction_hour,
    m.category AS merchant_category,

    COUNT(*) AS total_transactions,

    SUM(t.amount) AS total_amount,

    ROUND(AVG(t.amount), 2) AS average_amount

FROM transactions t

JOIN wallets w
    ON t.to_wallet_id = w.wallet_id

JOIN merchants m
    ON w.user_id = m.user_id

WHERE t.status = 'success'
  AND t.type_id = 2

GROUP BY
    DATE_TRUNC('hour', t.created_at),
    m.category;

