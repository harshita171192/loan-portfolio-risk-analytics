-- Day 10: SQL practice - confidence intervals in SQL

-- Practice 1 (medium): default rate by grade with 95% confidence interval
WITH by_grade AS (
  SELECT g.grade,
         COUNT(f.is_default)                     AS n,
         SUM(f.is_default) / COUNT(f.is_default) AS p
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
  GROUP BY g.grade
)
SELECT grade,
       n,
       ROUND(100 * p, 2)                                  AS default_rate_pct,
       ROUND(100 * (p - 1.96 * SQRT(p * (1 - p) / n)), 2) AS ci_low_pct,
       ROUND(100 * (p + 1.96 * SQRT(p * (1 - p) / n)), 2) AS ci_high_pct
FROM by_grade
ORDER BY grade;
-- Result: matches the pandas notebook exactly (A 6.00-6.21 ... G 51.41-53.64). No grade CIs overlap.

-- Practice 2 (hard): states whose 95% CI lies entirely above the portfolio default rate
WITH by_state AS (
  SELECT g.addr_state,
         COUNT(f.is_default) AS n,
         SUM(f.is_default)   AS defaults
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_geography g ON f.geography_key = g.geography_key
  GROUP BY g.addr_state
),
with_ci AS (
  SELECT addr_state,
         n,
         defaults / n                                  AS p,
         SQRT((defaults / n) * (1 - defaults / n) / n) AS se,
         SUM(defaults) OVER () / SUM(n) OVER ()        AS portfolio_rate
  FROM by_state
  WHERE n > 0
)
SELECT addr_state,
       n                               AS closed_loans,
       ROUND(100 * p, 1)               AS default_rate_pct,
       ROUND(100 * (p - 1.96 * se), 1) AS ci_low_pct,
       ROUND(100 * (p + 1.96 * se), 1) AS ci_high_pct,
       ROUND(100 * portfolio_rate, 1)  AS portfolio_rate_pct
FROM with_ci
WHERE p - 1.96 * se > portfolio_rate
ORDER BY p - 1.96 * se DESC;
-- Result: 19 states significantly above the 20.9% portfolio rate, led by MS (CI 25.1-27.2), AR, AL, OK, LA.
-- NE (25.1%) ranks below LA (24.6%) because NE's CI is wider (3,578 vs 12,795 closed loans).
-- OH (21.4%, CI 21.0-21.8) passes: statistically real but only ~0.5 pts above average - significant is not the same as important.
