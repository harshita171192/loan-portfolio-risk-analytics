-- Day 5: business queries on the star schema (fact_loan + dimensions)
-- Default rate = defaults / closed loans. COUNT(is_default) skips open loans (is_default is NULL).
-- Shares of the whole portfolio are calculated in a CTE BEFORE any filter (window functions run after WHERE/HAVING).

-- Q1: portfolio by issue year
SELECT d.year,
       COUNT(*)                    AS loans,
       SUM(f.loan_amnt)            AS total_loan_amnt,
       ROUND(AVG(f.loan_amnt), 0)  AS avg_loan_amnt
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_date d ON f.issue_date_key = d.date_key
GROUP BY d.year
ORDER BY d.year;
-- Result: 2014 235,629 | 2015 421,095 | 2016 434,407 | 2017 443,579 | 2018 495,242 (avg loan $16,025 in 2018)
-- Lesson: without ORDER BY the 2016 and 2017 rows came back swapped.

-- Q2: default rate by grade (closed loans only)
SELECT g.grade,
       COUNT(*)                                                   AS loans,
       ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1) AS default_rate_closed_pct
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
GROUP BY g.grade
ORDER BY g.grade;
-- Result: A 6.1 | B 13.9 | C 23.3 | D 32.0 | E 40.4 | F 48.1 | G 52.5

-- Q3: default rate by term (closed loans only)
SELECT term_months,
       COUNT(*)                                               AS loans,
       COUNT(is_default)                                      AS closed_loans,
       SUM(is_default)                                        AS defaults,
       ROUND(100.0 * SUM(is_default) / COUNT(is_default), 1)  AS default_rate_closed_pct
FROM workspace.default.fact_loan
GROUP BY term_months
ORDER BY term_months;
-- Result: 36 months 16.7% | 60 months 33.9%
-- Lesson: dividing by COUNT(*) gave 9.9% / 15.4%, which is wrong because it includes open loans.

-- Q4: default rate by purpose, only purposes with at least 1,000 closed loans
WITH by_purpose AS (
  SELECT p.purpose,
         COUNT(*)                                                   AS loans,
         COUNT(f.is_default)                                        AS closed_loans,
         SUM(f.is_default)                                          AS defaults,
         ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1) AS default_rate_closed_pct,
         ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)         AS share_of_loans_pct
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_purpose p ON f.purpose_key = p.purpose_key
  GROUP BY p.purpose
)
SELECT *
FROM by_purpose
WHERE closed_loans >= 1000
ORDER BY default_rate_closed_pct DESC;
-- Result: small_business 31.3 (highest) ... car 15.9 (lowest); debt_consolidation 56.5% of loans, 62% of defaults
-- Excluded (too few closed loans): renewable_energy 708, wedding 15, educational 1
-- Lesson: with HAVING in the same query, the share total covered only the surviving rows (6.7% became 6.8%).

-- Q5: top 10 states by default rate (min 1,000 closed loans); RANK keeps boundary ties
WITH by_state AS (
  SELECT g.addr_state,
         COUNT(*)                                                   AS loans,
         COUNT(f.is_default)                                        AS closed_loans,
         SUM(f.is_default)                                          AS defaults,
         SUM(f.is_default) / COUNT(f.is_default)                    AS default_rate,
         ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1) AS default_rate_closed_pct,
         ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)         AS share_of_loans_pct
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_geography g ON f.geography_key = g.geography_key
  GROUP BY g.addr_state
),
ranked AS (
  SELECT *, RANK() OVER (ORDER BY default_rate DESC) AS rnk
  FROM by_state
  WHERE closed_loans >= 1000
)
SELECT addr_state, loans, closed_loans, defaults, default_rate_closed_pct, share_of_loans_pct, rnk
FROM ranked
WHERE rnk <= 10
ORDER BY rnk;
-- Result: MS 26.1 | AR 25.6 | NE 25.1 | AL 24.8 | OK 24.7 | LA 24.6 | NY 23.3 | NV 22.5 | MD/NM 22.4
-- Lesson: DENSE_RANK on the rounded rate returned 12 states (MO and SD tied at 22.3%); LIMIT 10 silently dropped them.

-- Q6: simple vs loan-weighted interest rate by year and grade
SELECT d.year,
       g.grade,
       COUNT(*)                                                    AS loans,
       ROUND(AVG(f.int_rate), 2)                                   AS avg_int_rate,
       ROUND(SUM(f.int_rate * f.loan_amnt) / SUM(f.loan_amnt), 2)  AS weighted_avg_int_rate
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_date  d ON f.issue_date_key = d.date_key
JOIN workspace.default.dim_grade g ON f.grade_key      = g.grade_key
GROUP BY d.year, g.grade
ORDER BY d.year, g.grade;
-- Result: grade A 7.48% (2014) -> 7.04% (2018); grade G 25.87% -> 30.81%; E-G up about 5 points

-- Q6b: simple vs weighted rate by year only (grades mixed)
SELECT d.year,
       COUNT(*)                                                    AS loans,
       ROUND(AVG(f.int_rate), 2)                                   AS avg_int_rate,
       ROUND(SUM(f.int_rate * f.loan_amnt) / SUM(f.loan_amnt), 2)  AS weighted_avg_int_rate,
       ROUND(SUM(f.int_rate * f.loan_amnt) / SUM(f.loan_amnt)
             - AVG(f.int_rate), 2)                                 AS gap
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_date d ON f.issue_date_key = d.date_key
GROUP BY d.year
ORDER BY d.year;
-- Result: weighted is 0.29-0.42 points higher in 2014-2017 (bigger loans carry higher rates); gap 0.01 in 2018

-- Q7: default rate by income band (valid incomes only: flag, don't delete)
WITH by_income AS (
  SELECT b.income_band,
         COUNT(*)                                                   AS loans,
         COUNT(f.is_default)                                        AS closed_loans,
         SUM(f.is_default)                                          AS defaults,
         ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1) AS default_rate_closed_pct,
         ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)         AS share_of_loans_pct
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_borrower_profile b ON f.borrower_profile_key = b.borrower_profile_key
  GROUP BY b.income_band
)
SELECT *
FROM by_income
WHERE income_band <> 'Invalid'
ORDER BY income_band;
-- Result: <40K 24.9 | 40-60K 22.7 | 60-80K 21.0 | 80-100K 19.3 | 100-150K 17.2 | 150K+ 15.5
-- 2,218 loans have income_band = 'Invalid' (income 0 or above $1M) and are left out of this ranking.
