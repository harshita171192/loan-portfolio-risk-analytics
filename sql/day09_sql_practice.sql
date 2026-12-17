-- Day 9: SQL practice on the project tables

-- Practice 1 (medium): median and 90th-percentile income by grade (valid incomes only)
WITH valid_income AS (
  SELECT f.annual_inc,
         f.loan_amnt,
         g.grade
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
  WHERE f.income_valid = true
)
SELECT grade,
       COUNT(*)                    AS loans_valid_income,
       PERCENTILE(annual_inc, 0.5) AS median_income,
       PERCENTILE(annual_inc, 0.9) AS pct90_income,
       PERCENTILE(loan_amnt, 0.5)  AS median_loan_amnt
FROM valid_income
GROUP BY grade
ORDER BY grade;
-- Result: median income A $75,000 -> D-G ~$60,000; median loan A $12,000 -> G $19,200.
-- Loan / income roughly doubles from A (16%) to G (31%): candidate model feature.
-- Check: 2,027,734 loans = 2,029,952 - 2,218 invalid incomes.

-- Practice 2 (hard): breaks in the risk ladder (sub-grade defaulting more than the next riskier one)
WITH by_sub_grade AS (
  SELECT g.sub_grade,
         COUNT(f.is_default)                     AS closed_loans,
         SUM(f.is_default) / COUNT(f.is_default) AS default_rate
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
  GROUP BY g.sub_grade
),
with_next AS (
  SELECT *,
         LEAD(sub_grade)    OVER (ORDER BY sub_grade) AS next_sub_grade,
         LEAD(default_rate) OVER (ORDER BY sub_grade) AS next_default_rate,
         LEAD(closed_loans) OVER (ORDER BY sub_grade) AS next_closed_loans
  FROM by_sub_grade
)
SELECT sub_grade,
       closed_loans,
       ROUND(100 * default_rate, 1)                       AS default_rate_pct,
       next_sub_grade,
       next_closed_loans,
       ROUND(100 * next_default_rate, 1)                  AS next_default_rate_pct,
       ROUND(100 * (default_rate - next_default_rate), 1) AS gap_pts
FROM with_next
WHERE default_rate > next_default_rate
ORDER BY sub_grade;
-- Result: 32 of 34 steps in order. Breaks: F2 48.4% > F3 48.1% (gap 0.3, within noise);
-- F5 52.0% > G1 49.9% (gap 2.1, 3,115 vs 2,451 closed loans - borderline). Grades blur at the top.
