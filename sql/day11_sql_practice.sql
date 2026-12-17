-- Day 11: SQL practice - the chi-square test built in SQL

-- Practice 1 (medium): observed vs expected counts (term x default), closed loans
WITH obs AS (
  SELECT term_months, is_default, COUNT(*) AS observed
  FROM workspace.default.fact_loan
  WHERE is_default IS NOT NULL
  GROUP BY term_months, is_default
),
with_totals AS (
  SELECT *,
         SUM(observed) OVER (PARTITION BY term_months) AS row_total,
         SUM(observed) OVER (PARTITION BY is_default)  AS col_total,
         SUM(observed) OVER ()                         AS grand_total
  FROM obs
)
SELECT term_months,
       is_default,
       observed,
       ROUND(row_total * col_total / grand_total, 0)            AS expected,
       observed - ROUND(row_total * col_total / grand_total, 0) AS obs_minus_exp
FROM with_totals
ORDER BY term_months, is_default;
-- Result: 60-month defaults observed 91,492 vs expected 56,283 (+35,209, about 63% more than chance).
-- In a 2x2 table all four differences are the same size (+/-35,209).

-- Practice 2 (hard): chi-square statistic and Cramer's V
WITH obs AS (
  SELECT term_months, is_default, COUNT(*) AS observed
  FROM workspace.default.fact_loan
  WHERE is_default IS NOT NULL
  GROUP BY term_months, is_default
),
with_expected AS (
  SELECT *,
         SUM(observed) OVER (PARTITION BY term_months)
       * SUM(observed) OVER (PARTITION BY is_default)
       / SUM(observed) OVER ()                         AS expected,
         SUM(observed) OVER ()                         AS n
  FROM obs
)
SELECT ROUND(SUM(POWER(observed - expected, 2) / expected), 0)          AS chi_square,
       ROUND(SQRT(SUM(POWER(observed - expected, 2) / expected) / MAX(n)), 3) AS cramers_v
FROM with_expected;
-- Result: chi-square 36,690, V 0.181. Python gave 36,689: scipy applies Yates' continuity correction to 2x2 tables.
-- Lesson: splitting the expected formula into two columns made expected a proportion (~0.79), giving V = 849.
-- V must lie between 0 and 1 - a value outside the range means a code bug. Check the CTE output first.
