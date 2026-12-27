-- End-to-End Analytics Pipeline: why did SLA fall 14.5 pts in Q3?
-- Database: 03-analytics-pipeline.db (raw_requests = dirty extract, clean_requests = deduplicated view)

-- 1) Data-quality audit
SELECT COUNT(*) AS raw_rows,
       SUM(region IS NULL) AS missing_region,
       SUM(cost_usd IS NULL) AS missing_cost,
       COUNT(*) - COUNT(DISTINCT request_id) AS duplicate_ids
FROM raw_requests;

-- 2) Quarterly SLA with LAG (the drop, quantified)
WITH q AS (
  SELECT quarter, COUNT(*) n,
         ROUND(100.0*AVG(CASE WHEN status='Closed' THEN sla_met END),1) AS sla_pct
  FROM clean_requests GROUP BY quarter)
SELECT quarter, n, sla_pct,
       ROUND(sla_pct - LAG(sla_pct) OVER (ORDER BY quarter),1) AS change_pts
FROM q;

-- 3) Department scorecard with RANK + NTILE
WITH d AS (
  SELECT department, COUNT(*) n,
         ROUND(100.0*AVG(CASE WHEN status='Closed' THEN sla_met END),1) sla_pct,
         ROUND(SUM(penalty_usd)) penalty
  FROM clean_requests GROUP BY department)
SELECT *, RANK() OVER (ORDER BY sla_pct DESC) AS sla_rank,
       NTILE(2) OVER (ORDER BY penalty DESC) AS penalty_half
FROM d ORDER BY sla_pct;

-- 4) Root cause: Q3 category x department (JOIN to SLA policy)
SELECT c.department, c.category, COUNT(*) n,
       ROUND(100.0*AVG(c.sla_met),1) sla_pct, p.sla_target_h
FROM clean_requests c
JOIN (SELECT 'P1 Critical' priority,8 sla_target_h UNION ALL SELECT 'P2 High',24
      UNION ALL SELECT 'P3 Medium',72 UNION ALL SELECT 'P4 Low',120) p
  ON p.priority=c.priority
WHERE c.quarter=3 AND c.status='Closed'
GROUP BY c.department,c.category
HAVING n>=15 ORDER BY sla_pct ASC LIMIT 12;

-- 5) Backlog aging cohorts + running total of breaches by month
SELECT CASE WHEN julianday('2025-12-31')-julianday(created_at)<=7 THEN '0-7d'
            WHEN julianday('2025-12-31')-julianday(created_at)<=30 THEN '8-30d'
            WHEN julianday('2025-12-31')-julianday(created_at)<=90 THEN '31-90d'
            ELSE '90d+' END AS aging_bucket, COUNT(*) open_requests
FROM clean_requests WHERE status<>'Closed' GROUP BY 1;

SELECT month, SUM(status='Closed' AND sla_met=0) AS breaches,
       SUM(SUM(status='Closed' AND sla_met=0)) OVER (ORDER BY month) AS cumulative_breaches,
       LEAD(month) OVER (ORDER BY month) AS next_month
FROM clean_requests GROUP BY month;
