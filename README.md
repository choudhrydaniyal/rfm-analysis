# RFM Customer Segmentation Analysis

**Tools:** Google BigQuery · Power BI  
**Dataset:** Synthetic retail sales data (Jan–Dec 2025, 287 customers)

---

## What is RFM?

RFM is a behaviour-based segmentation framework that scores customers on three dimensions:

| Dimension     | Question it answers        |
| ------------- | -------------------------- |
| **Recency**   | How recently did they buy? |
| **Frequency** | How often do they buy?     |
| **Monetary**  | How much do they spend?    |

Combining these scores lets you move beyond treating all customers the same and take targeted action for each group.

---

## Pipeline Overview

```
Monthly Sales Tables (x12)
        │
        ▼
  [Step 1] UNION ALL → Consolidated sales2025 table
        │
        ▼
  [Step 2] Aggregate per customer → recency, frequency, monetary + row_number() ranks
        │
        ▼
  [Step 3] NTILE(10) on each rank → decile scores (1=worst, 10=best)
        │
        ▼
  [Step 4] Sum three scores → rfm_total_score (max 30)
        │
        ▼
  [Step 5] CASE logic → segment label
        │
        ▼
  Power BI Dashboard
```

---

## SQL Walkthrough

### Step 1 — Consolidate monthly tables

```sql
CREATE OR REPLACE TABLE `rfm-analysis-490421.sales.sales2025` AS
SELECT * FROM `rfm-analysis-490421.sales.sales-202501`
UNION ALL SELECT * FROM `rfm-analysis-490421.sales.sales-202502`
-- ... through 202512
```

Twelve monthly tables landed as separate files; a single `UNION ALL` chain brings them into one place without any ETL tooling.

---

### Step 2 — Compute raw RFM metrics

```sql
CREATE OR REPLACE VIEW `rfm-analysis-490421.sales.rfm_metrics` AS
WITH rfm AS (
  SELECT
    CustomerID,
    MAX(OrderDate)                                    AS last_order_date,
    DATE_DIFF(CURRENT_DATE(), MAX(OrderDate), DAY)    AS recency,
    COUNT(*)                                          AS frequency,
    SUM(OrderValue)                                   AS monetary
  FROM `rfm-analysis-490421.sales.sales2025`
  GROUP BY CustomerID
)
SELECT
  rfm.*,
  ROW_NUMBER() OVER (ORDER BY recency   ASC)  AS recency_rank,
  ROW_NUMBER() OVER (ORDER BY frequency DESC) AS frequency_rank,
  ROW_NUMBER() OVER (ORDER BY monetary  DESC) AS monetary_rank
FROM rfm;
```

`DATE_DIFF` against `CURRENT_DATE()` keeps recency live — re-running the query tomorrow gives fresh numbers automatically. `ROW_NUMBER()` ranks are intermediate; they feed directly into the scoring step.

---

### Step 3 — Convert ranks to decile scores

```sql
CREATE OR REPLACE VIEW `rfm-analysis-490421.sales.rfm_scores` AS
SELECT
  *,
  NTILE(10) OVER (ORDER BY recency_rank  DESC) AS recency_score,
  NTILE(10) OVER (ORDER BY frequency_rank DESC) AS frequency_score,
  NTILE(10) OVER (ORDER BY monetary_rank  DESC) AS monetary_score
FROM `rfm-analysis-490421.sales.rfm_metrics`;
```

`NTILE(10)` buckets customers into ten equal groups. A customer ranked first (most recent buyer) gets score 10; last gets 1. Same logic applies to frequency and monetary independently.

> **Note on recency direction:** A _lower_ recency value (fewer days since last order) is _better_, so the rank order is reversed (`recency_rank DESC`) before `NTILE` to ensure score 10 = most recent.

---

### Step 4 — Total score

```sql
CREATE OR REPLACE VIEW `rfm-analysis-490421.sales.rfm_total_scores` AS
SELECT
  CustomerID,
  recency, frequency, monetary,
  recency_score, frequency_score, monetary_score,
  (recency_score + frequency_score + monetary_score) AS rfm_total_score
FROM `rfm-analysis-490421.sales.rfm_scores`
ORDER BY rfm_total_score DESC;
```

Simple additive model. Max possible score is 30 (10+10+10).

---

### Step 5 — Segment labels

```sql
CREATE OR REPLACE TABLE `rfm-analysis-490421.sales.rfm_segments_final` AS
SELECT
  *,
  CASE
    WHEN rfm_total_score >= 28 THEN 'Champions'
    WHEN rfm_total_score >= 24 THEN 'Loyal VIPs'
    WHEN rfm_total_score >= 20 THEN 'Potential Loyalists'
    WHEN rfm_total_score >= 16 THEN 'Promising'
    WHEN rfm_total_score >= 12 THEN 'Engaged'
    WHEN rfm_total_score >= 8  THEN 'Requires Attention'
    WHEN rfm_total_score >= 4  THEN 'At Risk'
    ELSE                            'Lost/Inactive'
  END AS rfm_segment
FROM `rfm-analysis-490421.sales.rfm_total_scores`
ORDER BY rfm_total_score DESC;
```

---

## Segment Definitions & Suggested Actions

| Segment             | Score Range | Count | Suggested Action                         |
| ------------------- | ----------- | ----- | ---------------------------------------- |
| Champions           | 28–30       | 22    | Reward, ask for referrals, early access  |
| Loyal VIPs          | 24–27       | 41    | Upsell, loyalty programme                |
| Potential Loyalists | 20–23       | 41    | Nurture with personalised offers         |
| Promising           | 16–19       | 45    | Onboarding sequences, incentivise repeat |
| Engaged             | 12–15       | 61    | Keep warm, cross-sell                    |
| Requires Attention  | 8–11        | 32    | Win-back campaign                        |
| At Risk             | 4–7         | 38    | Urgent re-engagement, discount offer     |
| Lost/Inactive       | 0–3         | 7     | Low-cost reactivation or sunset          |

---

## Dashboard

Built in Power BI after importing the final BigQuery table.

![RFM Analysis Dashboard](dashboard.png)

Key visuals:

- **KPI card** — total customer count (287)
- **Horizontal bar chart** — customer count per segment
- **Detailed table** — full per-customer breakdown with all scores and segment label

---

## Key Design Decisions

- **NTILE over fixed thresholds for scoring** — percentile-based scoring adapts to the data distribution rather than requiring manual calibration per dataset.
- **Views for intermediate steps** — Steps 2–4 are views, not tables, so they always reflect the latest data. Only the final segment table is materialised for BI import performance.
- **Additive scoring (equal weights)** — Recency, frequency, and monetary are weighted equally. In a real business context, these weights could be adjusted based on what the company values most.

---

## How to Reproduce

1. Load your sales data into BigQuery (one table per month, schema: `CustomerID`, `OrderDate`, `OrderValue`)
2. Run steps 1–5 in order
3. Connect the `rfm_segments_final` table to Power BI via the BigQuery connector
4. Rebuild or adapt the dashboard visuals

---

## Files

```
├── queries/
│   ├── working_queries.sql
├── dashboard.png
├── README.md
└── rfm-analysis.pdf
```
