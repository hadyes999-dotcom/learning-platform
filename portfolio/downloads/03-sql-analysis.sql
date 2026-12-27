-- Data Intelligence Lab — analytical SQL (SQLite)
-- Run against 03-data-intelligence-lab.db. Every query below was executed;
-- the portfolio shows the real output of Query 1.

-- ── Query 1 · Team scorecard: backlog, SLA, owner load, rank ──────────────
WITH closed AS (
    SELECT team,
           COUNT(*)                                            AS closed_n,
           SUM(sla_met = 'Yes')                                AS sla_met_n,
           ROUND(100.0 * SUM(sla_met = 'Yes') / COUNT(*), 1)   AS sla_pct
    FROM requests
    WHERE status = 'Closed'
    GROUP BY team
),
open_work AS (
    SELECT r.team,
           COUNT(*)                                            AS backlog,
           SUM(r.priority = 'Critical')                        AS critical_open
    FROM requests r
    JOIN owners o ON o.owner = r.owner
    WHERE r.status <> 'Closed'
    GROUP BY r.team
)
SELECT o.team, o.backlog, o.critical_open, c.sla_pct,
       RANK() OVER (ORDER BY o.backlog DESC)        AS backlog_rank
FROM open_work o
JOIN closed c USING (team)
ORDER BY o.backlog DESC;

-- ── Query 2 · Monthly trend with month-over-month change (LAG) ─────────────
WITH monthly AS (
    SELECT substr(created, 1, 7) AS month,
           COUNT(*)               AS created_n,
           SUM(status = 'Closed') AS closed_n
    FROM requests
    GROUP BY month
)
SELECT month, created_n, closed_n,
       created_n - LAG(created_n) OVER (ORDER BY month) AS created_delta,
       ROUND(100.0 * closed_n / created_n, 1)           AS close_rate_pct
FROM monthly
ORDER BY month;

-- ── Query 3 · Owner league table with share of team backlog ────────────────
SELECT owner, team, backlog,
       ROUND(100.0 * backlog / SUM(backlog) OVER (PARTITION BY team), 1)
           AS pct_of_team_backlog,
       RANK() OVER (PARTITION BY team ORDER BY backlog DESC) AS rank_in_team
FROM (
    SELECT owner, team, COUNT(*) AS backlog
    FROM requests
    WHERE status <> 'Closed'
    GROUP BY owner, team
)
ORDER BY team, backlog DESC;

-- ── Query 4 · Aging buckets: where is the backlog rotting? ─────────────────
SELECT CASE
           WHEN julianday('now') - julianday(created) <= 7  THEN '0-7 days'
           WHEN julianday('now') - julianday(created) <= 30 THEN '8-30 days'
           ELSE '30+ days'
       END AS age_bucket,
       COUNT(*) AS open_requests,
       SUM(priority = 'Critical') AS critical
FROM requests
WHERE status <> 'Closed'
GROUP BY age_bucket
ORDER BY MIN(julianday('now') - julianday(created));

-- ── Query 5 · Data-quality audit before trusting any KPI ───────────────────
SELECT
    SUM(owner IS NULL OR owner = '') AS missing_owner,
    SUM(status = 'Closed' AND (closed = '' OR closed IS NULL))
                                     AS closed_without_date,
    SUM(status = 'Closed' AND sla_met NOT IN ('Yes', 'No'))
                                     AS closed_without_sla_flag,
    SUM(due < created)               AS due_before_created,
    COUNT(*) - COUNT(DISTINCT id)    AS duplicate_ids
FROM requests;
