-- Day 8: SQL practice on the project tables

-- Practice 1 (medium): most common purpose in each state (ties kept)
WITH by_state_purpose AS (
  SELECT g.addr_state,
         p.purpose,
         COUNT(*) AS loans
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_purpose   p ON f.purpose_key   = p.purpose_key
  JOIN workspace.default.dim_geography g ON f.geography_key = g.geography_key
  GROUP BY g.addr_state, p.purpose
),
ranked AS (
  SELECT *,
         SUM(loans) OVER (PARTITION BY addr_state)                           AS state_loans,
         ROUND(100.0 * loans / SUM(loans) OVER (PARTITION BY addr_state), 1) AS share_of_state_pct,
         RANK()     OVER (PARTITION BY addr_state ORDER BY loans DESC)       AS rnk
  FROM by_state_purpose
)
SELECT addr_state, purpose, loans, state_loans, share_of_state_pct
FROM ranked
WHERE rnk = 1
ORDER BY addr_state;
-- Result: debt_consolidation tops all 50 states + DC (51.8% DC to 59.7% HI). IA has only 1 loan in the data.
-- Lesson: adding loan_status to GROUP BY split the groups and gave ~25% shares - grain must match the question.

-- Practice 2 (hard): for each year, the grade whose weighted rate rose most vs the previous year
WITH rate_by_year_grade AS (
  SELECT d.year,
         g.grade,
         SUM(f.int_rate * f.loan_amnt) / SUM(f.loan_amnt) AS weighted_rate
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_date  d ON f.issue_date_key = d.date_key
  JOIN workspace.default.dim_grade g ON f.grade_key      = g.grade_key
  GROUP BY d.year, g.grade
),
with_prev AS (
  SELECT *,
         LAG(weighted_rate) OVER (PARTITION BY grade ORDER BY year) AS prev_year_rate
  FROM rate_by_year_grade
),
ranked AS (
  SELECT *,
         weighted_rate - prev_year_rate                                                AS increase,
         RANK() OVER (PARTITION BY year ORDER BY weighted_rate - prev_year_rate DESC)  AS rnk
  FROM with_prev
  WHERE prev_year_rate IS NOT NULL
)
SELECT year,
       grade,
       ROUND(weighted_rate, 2)  AS rate_pct,
       ROUND(prev_year_rate, 2) AS prev_year_rate_pct,
       ROUND(increase, 2)       AS increase_pts
FROM ranked
WHERE rnk = 1
ORDER BY year;
-- Result: 2015 G +0.95 | 2016 E +3.14 | 2017 F +3.94 | 2018 D +0.74
