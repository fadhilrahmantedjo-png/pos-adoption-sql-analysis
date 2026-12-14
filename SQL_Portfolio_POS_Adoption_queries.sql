-- =====================================================================
-- POS Adoption & Merchant Growth Analysis - SQL portfolio (Fadhil Rahman)
-- Fictional merchant app, synthetic data. Dialect: SQLite (portable to
-- BigQuery / PostgreSQL with small changes to date functions).
-- Tables: merchants, qris_monthly, pos_events, pos_monthly, support_tickets
-- Analysis month: 2026-11 (latest complete month)
-- =====================================================================

-- @@ Q1 | QRIS-to-POS adoption funnel by segment
-- Question: Of merchants actively using QRIS, how many activate POS, make a first POS sale,
-- and become daily POS users (>= 15 active days in the latest month)?
WITH qris_active AS (
    SELECT DISTINCT merchant_id
    FROM qris_monthly
    WHERE month BETWEEN '2026-09' AND '2026-11' AND qris_txn_count > 0
),
flags AS (
    SELECT
        m.segment,
        q.merchant_id,
        MAX(CASE WHEN e.event_type = 'pos_activated'  THEN 1 ELSE 0 END) AS activated,
        MAX(CASE WHEN e.event_type = 'first_pos_sale' THEN 1 ELSE 0 END) AS first_sale,
        MAX(CASE WHEN p.pos_active_days >= 15 THEN 1 ELSE 0 END)          AS daily_user
    FROM qris_active q
    JOIN merchants m       ON m.merchant_id = q.merchant_id
    LEFT JOIN pos_events e ON e.merchant_id = q.merchant_id
    LEFT JOIN pos_monthly p ON p.merchant_id = q.merchant_id AND p.month = '2026-11'
    GROUP BY m.segment, q.merchant_id
),
by_segment AS (
    SELECT segment, COUNT(*) AS qris_active, SUM(activated) AS pos_activated,
           SUM(first_sale) AS first_pos_sale, SUM(daily_user) AS daily_pos_users
    FROM flags GROUP BY segment
    UNION ALL
    SELECT 'All segments', COUNT(*), SUM(activated), SUM(first_sale), SUM(daily_user) FROM flags
)
SELECT segment, qris_active, pos_activated, first_pos_sale, daily_pos_users,
       ROUND(1.0 * pos_activated   / qris_active, 3)              AS activation_rate,
       ROUND(1.0 * first_pos_sale  / NULLIF(pos_activated, 0), 3) AS first_sale_rate,
       ROUND(1.0 * daily_pos_users / NULLIF(first_pos_sale, 0), 3) AS daily_use_rate,
       ROUND(1.0 * daily_pos_users / qris_active, 3)              AS qris_to_daily_pos
FROM by_segment
ORDER BY CASE WHEN segment = 'All segments' THEN 1 ELSE 0 END, activation_rate DESC;

-- @@ Q2 | Monthly POS cohort retention
-- Question: Of merchants who made a first POS sale in a given month, what share is still
-- using POS 1, 2 and 3 months later?
WITH cohort AS (
    SELECT merchant_id, substr(event_date, 1, 7) AS cohort_month
    FROM pos_events WHERE event_type = 'first_pos_sale'
),
activity AS (
    SELECT c.cohort_month, c.merchant_id,
           (CAST(substr(p.month, 1, 4) AS INTEGER) * 12 + CAST(substr(p.month, 6, 2) AS INTEGER))
         - (CAST(substr(c.cohort_month, 1, 4) AS INTEGER) * 12 + CAST(substr(c.cohort_month, 6, 2) AS INTEGER)) AS month_offset
    FROM cohort c
    JOIN pos_monthly p ON p.merchant_id = c.merchant_id
)
SELECT cohort_month,
       COUNT(DISTINCT merchant_id) AS cohort_size,
       ROUND(1.0 * COUNT(DISTINCT CASE WHEN month_offset = 1 THEN merchant_id END) / COUNT(DISTINCT merchant_id), 3) AS m1_retention,
       ROUND(1.0 * COUNT(DISTINCT CASE WHEN month_offset = 2 THEN merchant_id END) / COUNT(DISTINCT merchant_id), 3) AS m2_retention,
       ROUND(1.0 * COUNT(DISTINCT CASE WHEN month_offset = 3 THEN merchant_id END) / COUNT(DISTINCT merchant_id), 3) AS m3_retention
FROM activity
WHERE cohort_month BETWEEN '2026-02' AND '2026-08'   -- cohorts with 3 full months observed
GROUP BY cohort_month
ORDER BY cohort_month;

-- @@ Q3 | Monthly churn and merchant lifetime value (LTV) by segment
-- Question: How much is a POS merchant worth over its lifetime, by segment?
-- Assumption: revenue = POS GMV x 0.7% blended take rate (illustrative).
WITH params AS (SELECT 0.007 AS take_rate),
merchant_months AS (
    SELECT p.merchant_id, m.segment, p.month, p.pos_gmv,
           LEAD(p.month) OVER (PARTITION BY p.merchant_id ORDER BY p.month) AS next_month
    FROM pos_monthly p
    JOIN merchants m ON m.merchant_id = p.merchant_id
),
observed AS (   -- only months where we can see whether the merchant came back next month
    SELECT * FROM merchant_months WHERE month < '2026-11'
)
SELECT o.segment,
       COUNT(DISTINCT o.merchant_id)                                   AS pos_merchants,
       ROUND(AVG(o.pos_gmv), 0)                                        AS avg_monthly_gmv,
       ROUND(AVG(o.pos_gmv) * MAX(pr.take_rate), 0)                    AS avg_monthly_revenue,
       ROUND(1.0 * SUM(CASE WHEN o.next_month IS NULL THEN 1 ELSE 0 END) / COUNT(*), 3) AS monthly_churn,
       ROUND(1.0 / (1.0 * SUM(CASE WHEN o.next_month IS NULL THEN 1 ELSE 0 END) / COUNT(*)), 1) AS expected_lifetime_months,
       ROUND(AVG(o.pos_gmv) * MAX(pr.take_rate)
             / (1.0 * SUM(CASE WHEN o.next_month IS NULL THEN 1 ELSE 0 END) / COUNT(*)), 0) AS ltv_idr
FROM observed o CROSS JOIN params pr
GROUP BY o.segment
ORDER BY ltv_idr DESC;

-- @@ Q4 | Acquisition channel effectiveness
-- Question: Which acquisition channel brings merchants that activate POS AND stay?
WITH base AS (
    SELECT m.merchant_id, m.acquisition_channel,
           MAX(CASE WHEN e.event_type = 'pos_activated'  THEN 1 ELSE 0 END) AS activated,
           MAX(CASE WHEN e.event_type = 'first_pos_sale' THEN 1 ELSE 0 END) AS first_sale,
           MIN(CASE WHEN e.event_type = 'first_pos_sale' THEN substr(e.event_date, 1, 7) END) AS sale_month
    FROM merchants m
    LEFT JOIN pos_events e ON e.merchant_id = m.merchant_id
    GROUP BY m.merchant_id, m.acquisition_channel
),
retained AS (   -- merchants whose first sale was by Aug and who are still active 3 months later
    SELECT b.merchant_id
    FROM base b
    JOIN pos_monthly p ON p.merchant_id = b.merchant_id
    WHERE b.sale_month <= '2026-08'
      AND (CAST(substr(p.month, 6, 2) AS INTEGER) - CAST(substr(b.sale_month, 6, 2) AS INTEGER)) = 3
)
SELECT b.acquisition_channel,
       COUNT(*)                                       AS merchants,
       SUM(b.activated)                               AS pos_activated,
       ROUND(1.0 * SUM(b.activated) / COUNT(*), 3)    AS activation_rate,
       ROUND(1.0 * SUM(b.first_sale) / NULLIF(SUM(b.activated), 0), 3) AS first_sale_rate,
       ROUND(1.0 * COUNT(r.merchant_id) / NULLIF(SUM(CASE WHEN b.sale_month <= '2026-08' THEN 1 ELSE 0 END), 0), 3) AS m3_retention
FROM base b
LEFT JOIN retained r ON r.merchant_id = b.merchant_id
GROUP BY b.acquisition_channel
ORDER BY activation_rate DESC;

-- @@ Q5 | Merchant pain points: what churned merchants complain about
-- Question: Which support issues are concentrated among merchants who stopped using POS?
WITH pos_users AS (
    SELECT DISTINCT e.merchant_id, m.segment,
           CASE WHEN EXISTS (SELECT 1 FROM pos_monthly p
                             WHERE p.merchant_id = e.merchant_id AND p.month = '2026-11')
                THEN 'Retained' ELSE 'Churned / never used' END AS status
    FROM pos_events e
    JOIN merchants m ON m.merchant_id = e.merchant_id
    WHERE e.event_type = 'pos_activated'
),
counts AS (
    SELECT u.status, COUNT(DISTINCT u.merchant_id) AS merchants FROM pos_users u GROUP BY u.status
)
SELECT t.category,
       SUM(CASE WHEN u.status = 'Churned / never used' THEN 1 ELSE 0 END) AS tickets_churned,
       SUM(CASE WHEN u.status = 'Retained' THEN 1 ELSE 0 END)             AS tickets_retained,
       ROUND(100.0 * SUM(CASE WHEN u.status = 'Churned / never used' THEN 1 ELSE 0 END)
             / (SELECT merchants FROM counts WHERE status = 'Churned / never used'), 1) AS per_100_churned,
       ROUND(100.0 * SUM(CASE WHEN u.status = 'Retained' THEN 1 ELSE 0 END)
             / (SELECT merchants FROM counts WHERE status = 'Retained'), 1)             AS per_100_retained,
       GROUP_CONCAT(DISTINCT u.segment)                                   AS segments_affected
FROM support_tickets t
JOIN pos_users u ON u.merchant_id = t.merchant_id
GROUP BY t.category
ORDER BY per_100_churned DESC;

-- @@ Q6 | Go-to-market target list: high-usage QRIS merchants not yet on POS
-- Question: Where are the best POS prospects? Top-quartile QRIS users (within their segment)
-- who have not activated POS, by segment and city.
WITH usage AS (
    SELECT q.merchant_id, m.segment, m.city,
           AVG(q.qris_txn_count) AS avg_txn, AVG(q.qris_gpv) AS avg_gpv
    FROM qris_monthly q
    JOIN merchants m ON m.merchant_id = q.merchant_id
    WHERE q.month BETWEEN '2026-09' AND '2026-11'
    GROUP BY q.merchant_id, m.segment, m.city
),
ranked AS (
    SELECT u.*, NTILE(4) OVER (PARTITION BY u.segment ORDER BY u.avg_txn DESC) AS usage_quartile
    FROM usage u
    WHERE u.merchant_id NOT IN (SELECT merchant_id FROM pos_events WHERE event_type = 'pos_activated')
)
SELECT segment, city,
       COUNT(*)                     AS high_usage_non_pos_merchants,
       ROUND(AVG(avg_txn), 0)       AS avg_qris_txn_per_month,
       ROUND(SUM(avg_gpv), 0)       AS monthly_qris_gpv_idr
FROM ranked
WHERE usage_quartile = 1
GROUP BY segment, city
ORDER BY monthly_qris_gpv_idr DESC
LIMIT 12;

-- @@ Q7 | Monthly POS trend with month-on-month growth
-- Question: Is the POS base growing, and how fast?
WITH monthly AS (
    SELECT month,
           COUNT(DISTINCT merchant_id)                                       AS active_pos_merchants,
           SUM(CASE WHEN pos_active_days >= 15 THEN 1 ELSE 0 END)            AS daily_pos_merchants,
           SUM(pos_gmv)                                                      AS pos_gmv_idr
    FROM pos_monthly
    GROUP BY month
)
SELECT month, active_pos_merchants, daily_pos_merchants, pos_gmv_idr,
       ROUND(1.0 * active_pos_merchants / LAG(active_pos_merchants) OVER (ORDER BY month) - 1, 3) AS mom_merchant_growth,
       ROUND(1.0 * pos_gmv_idr / LAG(pos_gmv_idr) OVER (ORDER BY month) - 1, 3)                   AS mom_gmv_growth
FROM monthly
ORDER BY month;
