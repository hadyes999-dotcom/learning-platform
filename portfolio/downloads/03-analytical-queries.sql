-- End-to-End Analytics Pipeline: why did SLA fall 14.5 pts in Q3?
-- Database: 03-analytics-pipeline.db (raw_requests = dirty extract,
-- clean_requests = deduplicated view). Every query below runs as-is.

-- 1) Data-quality audit (full defect census, not just nulls)
SELECT COUNT(*) AS raw_rows,
       SUM(region IS NULL) AS missing_region,
       SUM(cost_usd IS NULL) AS missing_cost,
       COUNT(*) - COUNT(DISTINCT request_id) AS duplicate_ids,
       SUM(cost_usd < 0) AS negative_cost,
       SUM(penalty_usd < 0) AS negative_penalty,
       SUM(closed_at < created_at) AS closed_before_created,
       SUM(status NOT IN ('Closed','Open','In Progress','On Hold')) AS invalid_status,
       SUM(priority NOT IN ('P1 Critical','P2 High','P3 Medium','P4 Low')) AS invalid_priority,
       SUM(department IN ('FIELD SERVICES','TECHNICAL SUPPORT','LOGISTICS','QUALITY ASSURANCE','CUSTOMER OPERATIONS')) AS shouty_labels
FROM raw_requests;

-- 2) Quarterly SLA with LAG (the drop, quantified)
WITH q AS (
  SELECT quarter, COUNT(*) AS n,
         ROUND(100.0*AVG(CASE WHEN status='Closed' THEN sla_met END),1) AS sla_pct
  FROM clean_requests GROUP BY quarter)
SELECT quarter, n, sla_pct,
       ROUND(sla_pct - LAG(sla_pct) OVER (ORDER BY quarter),1) AS change_pts
FROM q;

-- 3) Department scorecard with RANK + NTILE
--    (this is the exact result table shown on the portfolio page)
WITH d AS (
  SELECT department, COUNT(*) AS requests,
         ROUND(100.0*AVG(CASE WHEN status='Closed' THEN sla_met END),1) AS sla_pct,
         ROUND(SUM(penalty_usd)) AS penalty_usd
  FROM clean_requests GROUP BY department)
SELECT department, requests, sla_pct,
       RANK() OVER (ORDER BY sla_pct DESC) AS sla_rank,
       penalty_usd,
       NTILE(2) OVER (ORDER BY penalty_usd DESC) AS penalty_half
FROM d ORDER BY sla_pct;

-- 4) Root cause: Q3 category x department (JOIN to SLA policy)
SELECT c.department, c.category, COUNT(*) AS n,
       ROUND(100.0*AVG(c.sla_met),1) AS sla_pct, p.sla_target_h
FROM clean_requests c
JOIN (SELECT 'P1 Critical' AS priority, 8 AS sla_target_h
      UNION ALL SELECT 'P2 High', 24
      UNION ALL SELECT 'P3 Medium', 72
      UNION ALL SELECT 'P4 Low', 120) p
  ON p.priority = c.priority
WHERE c.quarter = 3 AND c.status = 'Closed'
GROUP BY c.department, c.category
HAVING n >= 15
ORDER BY sla_pct ASC
LIMIT 12;

-- 5) Backlog aging cohorts (as-of = latest activity in the data,
--    so the query stays correct when new extracts land)
WITH asof AS (SELECT MAX(created_at) AS d FROM clean_requests)
SELECT CASE WHEN julianday((SELECT d FROM asof)) - julianday(created_at) <= 7  THEN '0-7d'
            WHEN julianday((SELECT d FROM asof)) - julianday(created_at) <= 30 THEN '8-30d'
            WHEN julianday((SELECT d FROM asof)) - julianday(created_at) <= 90 THEN '31-90d'
            ELSE '90d+' END AS aging_bucket,
       COUNT(*) AS open_requests
FROM clean_requests
WHERE status <> 'Closed'
GROUP BY 1;

-- 6) Monthly breaches with running total (the Q3 accumulation, visible)
SELECT month,
       SUM(status='Closed' AND sla_met=0) AS breaches,
       SUM(SUM(status='Closed' AND sla_met=0)) OVER (ORDER BY month) AS cumulative_breaches
FROM clean_requests
GROUP BY month
ORDER BY month;
