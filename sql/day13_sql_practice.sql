-- Day 13: SQL practice - testing grade as a confounder of the term effect (closed loans)

-- Practice 1 (medium): default rate by term within each grade (pivot with MAX(CASE WHEN ...))
WITH by_grade_term AS (
  SELECT g.grade,
         f.term_months,
         COUNT(f.is_default)                     AS closed_loans,
         SUM(f.is_default) / COUNT(f.is_default) AS default_rate
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
  WHERE f.is_default IS NOT NULL
  GROUP BY g.grade, f.term_months
)
SELECT grade,
       MAX(CASE WHEN term_months = 36 THEN closed_loans END)                 AS closed_36m,
       MAX(CASE WHEN term_months = 60 THEN closed_loans END)                 AS closed_60m,
       ROUND(100 * MAX(CASE WHEN term_months = 36 THEN default_rate END), 1) AS rate_36m_pct,
       ROUND(100 * MAX(CASE WHEN term_months = 60 THEN default_rate END), 1) AS rate_60m_pct,
       ROUND(MAX(CASE WHEN term_months = 60 THEN default_rate END)
           / MAX(CASE WHEN term_months = 36 THEN default_rate END), 2)       AS ratio_60_vs_36
FROM by_grade_term
GROUP BY grade
ORDER BY grade;
-- Result: within-grade ratio 1.09 (G) to 1.87 (A); mostly 1.3-1.4 for B-F. Smaller than the overall 2x.
-- 60-month loans are concentrated in C-G (most F and G loans are 60-month).

-- Practice 2 (hard): direct standardisation - 60-month rate re-weighted to the 36-month grade mix
WITH by_grade_term AS (
  SELECT g.grade,
         f.term_months,
         COUNT(f.is_default)                     AS closed_loans,
         SUM(f.is_default) / COUNT(f.is_default) AS default_rate
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
  WHERE f.is_default IS NOT NULL
  GROUP BY g.grade, f.term_months
),
pivoted AS (
  SELECT grade,
         MAX(CASE WHEN term_months = 36 THEN closed_loans END) AS n36,
         MAX(CASE WHEN term_months = 60 THEN closed_loans END) AS n60,
         MAX(CASE WHEN term_months = 36 THEN default_rate END) AS r36,
         MAX(CASE WHEN term_months = 60 THEN default_rate END) AS r60
  FROM by_grade_term
  GROUP BY grade
)
SELECT ROUND(100 * SUM(n36 * r36) / SUM(n36), 1) AS rate_36m_actual_pct,
       ROUND(100 * SUM(n60 * r60) / SUM(n60), 1) AS rate_60m_actual_pct,
       ROUND(100 * SUM(n36 * r60) / SUM(n36), 1) AS rate_60m_if_36m_grade_mix_pct
FROM pivoted;
-- Result: 36m 16.7% | 60m 33.9% | 60m at 36m grade mix 23.3%.
-- Raw gap 17.2 pts; with grade held constant 6.6 pts (1.40x). About 62% of the raw gap is grade mix.
-- Consistent with the Day 11 equal-age test (1.56x): the term effect is real but about 1.4-1.6x, not 2x.
