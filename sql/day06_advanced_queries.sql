-- Day 6: advanced business queries Q8-Q15 on the star schema
-- Default rate = defaults / closed loans. COUNT(is_default) skips open loans (is_default is NULL).
-- Ranking uses RANK on the unrounded rate; shares of the whole are calculated before any filter.

-- Q8 step 1: vintage summary by issue-year cohort
SELECT d.year                                                          AS vintage,
       COUNT(*)                                                        AS loans,
       SUM(CASE WHEN f.is_default IS NULL THEN 1 ELSE 0 END)           AS still_open,
       SUM(f.is_default)                                               AS defaults,
       ROUND(100.0 * SUM(CASE WHEN f.is_default IS NULL THEN 1 ELSE 0 END)
             / COUNT(*), 1)                                            AS pct_open,
       ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1)      AS default_rate_closed_pct,
       ROUND(100.0 * SUM(f.is_default) / COUNT(*), 1)                 AS cumulative_default_pct
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_date d ON f.issue_date_key = d.date_key
GROUP BY d.year
ORDER BY d.year;
-- Result: % open 2014 5.3 | 2015 10.8 | 2016 32.5 | 2017 61.8 | 2018 88.6
-- Cumulative default 17.5 | 18.0 | 15.7 | 8.8 | 1.8 -> not comparable: cohorts are different ages.

-- Q8 step 2: cumulative default rate at the same age (12/24/36/48 months)
-- dim_date is joined twice (role-playing): issue date and last payment date.
-- Default timing is approximated by months from issue to last payment.
WITH loans AS (
  SELECT d.year AS vintage,
         f.is_default,
         COALESCE(CAST(FLOOR(MONTHS_BETWEEN(lp.full_date, d.full_date)) AS INT), 0) AS months_to_last_pymnt
  FROM workspace.default.fact_loan f
  JOIN      workspace.default.dim_date d  ON f.issue_date_key      = d.date_key
  LEFT JOIN workspace.default.dim_date lp ON f.last_pymnt_date_key = lp.date_key
)
SELECT vintage,
       COUNT(*) AS loans,
       CASE WHEN vintage <= 2017 THEN ROUND(100.0 * SUM(CASE WHEN is_default = 1 AND months_to_last_pymnt <= 12 THEN 1 ELSE 0 END) / COUNT(*), 1) END AS cdr_12m,
       CASE WHEN vintage <= 2016 THEN ROUND(100.0 * SUM(CASE WHEN is_default = 1 AND months_to_last_pymnt <= 24 THEN 1 ELSE 0 END) / COUNT(*), 1) END AS cdr_24m,
       CASE WHEN vintage <= 2015 THEN ROUND(100.0 * SUM(CASE WHEN is_default = 1 AND months_to_last_pymnt <= 36 THEN 1 ELSE 0 END) / COUNT(*), 1) END AS cdr_36m,
       CASE WHEN vintage <= 2014 THEN ROUND(100.0 * SUM(CASE WHEN is_default = 1 AND months_to_last_pymnt <= 48 THEN 1 ELSE 0 END) / COUNT(*), 1) END AS cdr_48m
FROM loans
GROUP BY vintage
ORDER BY vintage;
-- Result 12m: 2014 5.3 | 2015 6.1 | 2016 6.9 | 2017 6.3
-- Result 24m: 2014 12.0 | 2015 13.4 | 2016 13.6 ; 36m: 2014 16.1 | 2015 17.4 ; 48m: 2014 17.2

-- Q9: monthly originations with a rolling 3-month average
WITH monthly AS (
  SELECT d.year_month,
         COUNT(*)         AS loans,
         SUM(f.loan_amnt) AS loan_amnt
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_date d ON f.issue_date_key = d.date_key
  GROUP BY d.year_month
)
SELECT year_month,
       loans,
       loan_amnt,
       CASE WHEN COUNT(*) OVER (ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW) = 3
            THEN ROUND(AVG(loan_amnt) OVER (ORDER BY year_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0)
       END AS rolling_3m_avg_amnt
FROM monthly
ORDER BY year_month;
-- Result: 60 rows (no missing months, so ROWS is safe). 2014-03 rolling avg = 236,188,350.

-- Q10: top 3 riskiest purposes within each grade (min 500 closed loans)
WITH by_grade_purpose AS (
  SELECT g.grade,
         p.purpose,
         COUNT(*)                                                   AS loans,
         COUNT(f.is_default)                                        AS closed_loans,
         SUM(f.is_default)                                          AS defaults,
         SUM(f.is_default) / COUNT(f.is_default)                    AS default_rate,
         ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1) AS default_rate_closed_pct
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_grade   g ON f.grade_key   = g.grade_key
  JOIN workspace.default.dim_purpose p ON f.purpose_key = p.purpose_key
  GROUP BY g.grade, p.purpose
),
ranked AS (
  SELECT *, RANK() OVER (PARTITION BY grade ORDER BY default_rate DESC) AS rnk
  FROM by_grade_purpose
  WHERE closed_loans >= 500
)
SELECT grade, purpose, loans, closed_loans, defaults, default_rate_closed_pct, rnk
FROM ranked
WHERE rnk <= 3
ORDER BY grade, rnk;
-- Result: small_business #1 in grades A-D (A 11.6% vs grade A 6.1%).
-- credit_card is #1-2 in C, D, E though it looks safe overall (Simpson's paradox: mostly good grades).

-- Q11: concentration - top 10 states' share of exposure
WITH by_state AS (
  SELECT g.addr_state,
         SUM(f.loan_amnt) AS exposure
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_geography g ON f.geography_key = g.geography_key
  GROUP BY g.addr_state
),
ranked AS (
  SELECT *,
         ROUND(100.0 * exposure / SUM(exposure) OVER (), 1) AS share_pct,
         ROUND(100.0 * SUM(exposure) OVER (ORDER BY exposure DESC ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
               / SUM(exposure) OVER (), 1)                   AS cum_share_pct,
         RANK() OVER (ORDER BY exposure DESC)                AS rnk
  FROM by_state
)
SELECT *
FROM ranked
WHERE rnk <= 10
ORDER BY rnk;
-- Result: CA 13.9% | TX 8.7% | NY 8.1% | FL 6.9% ... top 10 = 58.4% of exposure

-- Q12: month-over-month and year-over-year origination growth
WITH monthly AS (
  SELECT d.year_month,
         SUM(f.loan_amnt) AS loan_amnt
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_date d ON f.issue_date_key = d.date_key
  GROUP BY d.year_month
),
with_prev AS (
  SELECT *,
         LAG(loan_amnt)     OVER (ORDER BY year_month) AS prev_month_amnt,
         LAG(loan_amnt, 12) OVER (ORDER BY year_month) AS same_month_last_year
  FROM monthly
)
SELECT year_month,
       loan_amnt,
       ROUND(100.0 * (loan_amnt - prev_month_amnt)      / prev_month_amnt, 1)      AS mom_pct,
       ROUND(100.0 * (loan_amnt - same_month_last_year) / same_month_last_year, 1) AS yoy_pct
FROM with_prev
ORDER BY year_month;
-- Result: MoM spikes every quarter-start month in 2014-15 (2014-10 +259%, 2015-01 +237%).
-- YoY inherits spikes when the base month was unusual (2015-12 +322%). 2018: YoY positive every month.

-- Q13: net loss by grade
WITH by_grade AS (
  SELECT g.grade,
         COUNT(f.is_default)                                                               AS closed_loans,
         SUM(CASE WHEN f.is_default IS NOT NULL THEN f.funded_amnt ELSE 0 END)             AS closed_funded,
         SUM(CASE WHEN f.is_default = 1 THEN f.funded_amnt - f.total_rec_prncp ELSE 0 END) AS gross_loss,
         SUM(CASE WHEN f.is_default = 1 THEN f.recoveries ELSE 0 END)                      AS recoveries
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
  GROUP BY g.grade
)
SELECT grade,
       closed_loans,
       ROUND(closed_funded, 0)                                     AS closed_funded,
       ROUND(gross_loss, 0)                                        AS gross_loss,
       ROUND(recoveries, 0)                                        AS recoveries,
       ROUND(gross_loss - recoveries, 0)                           AS net_loss,
       ROUND(100.0 * recoveries / gross_loss, 1)                   AS recovery_rate_pct,
       ROUND(100.0 * (gross_loss - recoveries) / closed_funded, 1) AS net_loss_rate_pct
FROM by_grade
ORDER BY grade;
-- Result: recovery ~10-11% for every grade; net loss rate A 3.3% ... G 40.8%; total net loss ~$2.38B, grade C largest ($710M)
-- Lesson: rates without the CASE filter included open-loan balances (A showed 35.8%).

-- Q14: stretched borrowers (DTI > 35) vs the rest, valid DTI only
SELECT CASE WHEN f.dti > 35 THEN 'DTI > 35' ELSE 'DTI <= 35' END   AS dti_group,
       COUNT(*)                                                    AS loans,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)          AS share_of_loans_pct,
       COUNT(f.is_default)                                         AS closed_loans,
       SUM(f.is_default)                                           AS defaults,
       ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1)  AS default_rate_closed_pct
FROM workspace.default.fact_loan f
WHERE f.dti_valid = true
GROUP BY dti_group
ORDER BY dti_group;
-- Result: DTI <= 35 20.6% (96.0% of loans) | DTI > 35 30.9% (4.0%). 4,274 invalid DTIs excluded.

-- Q15: default rate by employment length, natural order
WITH by_emp AS (
  SELECT b.emp_length,
         CASE WHEN b.emp_length = '< 1 year'  THEN 0
              WHEN b.emp_length = '10+ years' THEN 10
              WHEN b.emp_length = 'Unknown'   THEN 99
              ELSE CAST(LEFT(b.emp_length, 1) AS INT)
         END                                                         AS sort_key,
         COUNT(*)                                                    AS loans,
         ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1)          AS share_of_loans_pct,
         COUNT(f.is_default)                                         AS closed_loans,
         SUM(f.is_default)                                           AS defaults,
         ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1)  AS default_rate_closed_pct
  FROM workspace.default.fact_loan f
  JOIN workspace.default.dim_borrower_profile b ON f.borrower_profile_key = b.borrower_profile_key
  GROUP BY b.emp_length
)
SELECT emp_length, loans, share_of_loans_pct, closed_loans, defaults, default_rate_closed_pct
FROM by_emp
ORDER BY sort_key;
-- Result: < 1 year to 10+ years 19.4-21.7% (flat) | Unknown 27.8% (6.8% of loans): missing value is the signal.
