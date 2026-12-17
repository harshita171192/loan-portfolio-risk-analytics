-- Day 12: SQL practice - regression functions in Databricks SQL
-- CORR(y, x), REGR_SLOPE(y, x), REGR_INTERCEPT(y, x), REGR_R2(y, x): y first, then x.

-- Practice 1 (medium): simple regression of interest rate on FICO (582 special-rate loans excluded)
SELECT COUNT(*)                                             AS loans,
       ROUND(CORR(f.int_rate, f.fico_score), 3)             AS correlation,
       ROUND(REGR_SLOPE(f.int_rate, f.fico_score), 4)       AS slope_per_fico_point,
       ROUND(100 * REGR_SLOPE(f.int_rate, f.fico_score), 2) AS slope_per_100_fico,
       ROUND(REGR_R2(f.int_rate, f.fico_score), 3)          AS r_squared
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
WHERE NOT (f.int_rate = 6.00 AND g.grade <> 'A');
-- Result: 2,029,370 loans; correlation -0.40; +100 FICO = 5.89 points lower; R2 0.16.
-- Close to the multiple-regression coefficient (-5.75), so FICO's effect barely overlaps with term, income and DTI.

-- Practice 2 (hard): rate vs FICO within each grade
SELECT g.grade,
       COUNT(*)                                             AS loans,
       ROUND(100 * REGR_SLOPE(f.int_rate, f.fico_score), 2) AS slope_per_100_fico,
       ROUND(REGR_R2(f.int_rate, f.fico_score), 3)          AS r_squared_within_grade
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
WHERE NOT (f.int_rate = 6.00 AND g.grade <> 'A')
GROUP BY g.grade
ORDER BY g.grade;
-- Result: within-grade slopes -0.75 (A) to +1.22 (G); R2 0 to 0.085.
-- Portfolio-wide -5.89 vs about 0 within grades: FICO works by moving borrowers between grades.
-- Slope turns positive in E-G (higher FICO, slightly higher rate within grade) - Simpson's paradox again.
