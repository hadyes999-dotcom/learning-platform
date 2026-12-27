-- Retail Revenue & Margin (SQLite; import 05-retail-orders.csv as orders)
SELECT (month-1)/3+1 AS quarter, COUNT(*) AS orders,
       ROUND(SUM(revenue_usd)) AS revenue_usd,
       ROUND(100.0*(SUM(revenue_usd)-SUM(cost_usd))/SUM(revenue_usd),1) AS gross_margin_pct
FROM orders GROUP BY quarter;
SELECT category, COUNT(*) AS orders, ROUND(SUM(revenue_usd)) AS revenue_usd,
       ROUND(100.0*(SUM(revenue_usd)-SUM(cost_usd))/SUM(revenue_usd),1) AS gross_margin_pct,
       ROUND(100.0*AVG(returned),1) AS return_pct
FROM orders GROUP BY category ORDER BY gross_margin_pct;
