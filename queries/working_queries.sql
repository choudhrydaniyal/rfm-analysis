-- Step 1. Append all monthly sales together

create or replace table `rfm-analysis-490421.sales.sales2025` as
select * from `rfm-analysis-490421.sales.sales-202501`
union all select * from `rfm-analysis-490421.sales.sales-202502`
union all select * from `rfm-analysis-490421.sales.sales-202503`
union all select * from `rfm-analysis-490421.sales.sales-202504`
union all select * from `rfm-analysis-490421.sales.sales-202505`
union all select * from `rfm-analysis-490421.sales.sales-202506`
union all select * from `rfm-analysis-490421.sales.sales-202507`
union all select * from `rfm-analysis-490421.sales.sales-202508`
union all select * from `rfm-analysis-490421.sales.sales-202509`
union all select * from `rfm-analysis-490421.sales.sales-202510`
union all select * from `rfm-analysis-490421.sales.sales-202511`
union all select * from `rfm-analysis-490421.sales.sales-202512`;


-- Step 2. Calculate recency, frequency, monetary values (rfm)

create or replace view `rfm-analysis-490421.sales.rfm_metrics` as
with rfm as (
  select 
    CustomerID,
    max(OrderDate) as last_order_date,
    date_diff(current_date(), max(OrderDate), DAY) as recency,
    count(*) as frequency,
    sum(OrderValue) as monetary,
  from `rfm-analysis-490421.sales.sales2025`
  group by CustomerID
)
select 
  rfm.*,
  row_number() over(order by recency asc) as recency_rank,
  row_number() over(order by frequency desc) as frequency_rank,
  row_number() over(order by monetary desc) as monetary_rank
from rfm;


-- Step 3. Assigning deciles (10=best - 1=worst)

create or replace view `rfm-analysis-490421.sales.rfm_scores` as
select
  *,
  ntile(10) over(order by recency_rank desc) as recency_score,
  ntile(10) over(order by frequency_rank desc) as frequency_score,
  ntile(10) over(order by monetary_rank desc) as monetary_score
from `rfm-analysis-490421.sales.rfm_metrics`;

  
-- Step 4. Total scores

create or replace view `rfm-analysis-490421.sales.rfm_total_scores` as
select 
  CustomerID,
  recency,
  frequency,
  monetary,
  recency_score,
  frequency_score,
  monetary_score,
  (recency_score + frequency_score + monetary_score) as rfm_total_score
from `rfm-analysis-490421.sales.rfm_scores`
order by rfm_total_score desc;


-- Step 5. Create segments for BI

create or replace table `rfm-analysis-490421.sales.rfm_segments_final`
as
select 
  CustomerID,
  recency, 
  frequency,
  monetary,
  recency_score,
  frequency_score,
  monetary_score,
  rfm_total_score,
  case 
    when rfm_total_score >= 28 then 'Champions'
    when rfm_total_score >= 24 then 'Loyal VIPs'
    when rfm_total_score >= 20 then 'Potential Loyalists'
    when rfm_total_score >= 16 then 'Promising'
    when rfm_total_score >= 12 then 'Engaged'
    when rfm_total_score >= 8 then 'Requires Attention'
    when rfm_total_score >= 4 then 'At Risk'
    else 'Lost/Inactive'
  end as rfm_segment
from `rfm-analysis-490421.sales.rfm_total_scores`
order by rfm_total_score desc;
