# POS Adoption & Merchant Growth Analysis (SQL)

Portfolio project by **Fadhil Rahman** — how a Business Lead can use SQL to turn QRIS merchants into daily Point-of-Sale (POS) users.

> All data is **synthetic** and the merchant app is **fictional**. No real company data is used.

## Business questions

| # | Question | Key result |
|---|----------|-----------|
| Q1 | How many QRIS merchants activate POS, make a first sale and become daily users? | 22.9% activate; 21% of activated merchants never make a first sale |
| Q2 | How well do monthly POS cohorts retain? | Month-3 retention ranges from 57% to 76% |
| Q3 | What is a POS merchant worth over its lifetime, by segment? | F&B lifetime value is ~43x Warung |
| Q4 | Which acquisition channel brings merchants that activate and stay? | Field sales leads on activation; referral leads on retention (77% at month 3) |
| Q5 | Which support issues are concentrated among churned merchants? | "Setup too complex" is raised ~7x more by churned than retained merchants |
| Q6 | Where are the best POS prospects? | Top-quartile QRIS users without POS in Retail and F&B, Jakarta/Surabaya/Bandung |
| Q7 | Is the POS base still growing? | Month-on-month growth slowed to 0.6% in the latest month |

The full findings and a 5-priority go-to-market plan are in the **Insights & GTM** tab of the Excel workbook.

## Files

| File | What it is |
|------|-----------|
| `SQL_Portfolio_POS_Adoption_queries.sql` | All seven queries, each with its business question |
| `SQL_Portfolio_POS_Adoption_data.db` | SQLite database with the synthetic dataset (5,000 merchants, Jan–Nov 2026) |
| `SQL_Portfolio_POS_Adoption_Merchant_Growth.xlsx` | Results, charts, insights and go-to-market plan |

## Data model

- `merchants` — merchant_id, city, segment (Warung, F&B, Retail, Services), acquisition_channel, qris_onboard_date
- `qris_monthly` — monthly QRIS transactions and payment volume per merchant
- `pos_events` — `pos_activated` and `first_pos_sale` events
- `pos_monthly` — monthly POS active days, transactions and GMV
- `support_tickets` — merchant support tickets by category

## SQL techniques

CTEs · joins · conditional aggregation (`CASE WHEN`) · funnel and cohort logic · window functions (`LEAD`, `LAG`, `NTILE`) · correlated subqueries (`EXISTS`) · `UNION ALL` totals · `NULLIF`-safe ratios · parameter CTE

## How to run

1. Download `SQL_Portfolio_POS_Adoption_data.db` and `SQL_Portfolio_POS_Adoption_queries.sql`.
2. Open the database in [DB Browser for SQLite](https://sqlitebrowser.org/) (free).
3. Go to **Execute SQL**, paste any query and run it.

Written in SQLite; ports to BigQuery or PostgreSQL with small changes to date functions.

## Assumptions

Analysis month is November 2026. A daily POS user has 15 or more active days in the month. Revenue = POS GMV × 0.7% (illustrative take rate).
