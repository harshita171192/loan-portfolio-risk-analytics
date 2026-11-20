-- =====================================================================
-- Day 1: Solutions. Try the exercises first!
-- =====================================================================

-- E1
SELECT loan_id, grade, loan_amnt,
       ROW_NUMBER() OVER (PARTITION BY grade ORDER BY loan_amnt DESC) AS row_num,
       RANK()       OVER (PARTITION BY grade ORDER BY loan_amnt DESC) AS rnk,
       DENSE_RANK() OVER (PARTITION BY grade ORDER BY loan_amnt DESC) AS dense_rnk
FROM workspace.default.loans_practice
ORDER BY grade, loan_amnt DESC, loan_id;
-- Ties (B: three loans of 15,000 and C: three of 12,000): ROW_NUMBER gives each a
-- different number (arbitrary order), RANK gives the same number then skips,
-- DENSE_RANK gives the same number with no gap.

-- E2
SELECT loan_id, grade, loan_amnt
FROM workspace.default.loans_practice
QUALIFY ROW_NUMBER() OVER (PARTITION BY grade ORDER BY loan_amnt DESC, loan_id) <= 2
ORDER BY grade, loan_amnt DESC;

-- E3
WITH m AS (
  SELECT issue_month, SUM(loan_amnt) AS amt
  FROM workspace.default.loans_practice
  GROUP BY issue_month
)
SELECT issue_month, amt,
       SUM(amt) OVER (ORDER BY issue_month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW) AS running_total
FROM m
ORDER BY issue_month;

-- E4
WITH m AS (
  SELECT issue_month, SUM(loan_amnt) AS amt
  FROM workspace.default.loans_practice
  GROUP BY issue_month
)
SELECT issue_month, amt,
       amt - LAG(amt) OVER (ORDER BY issue_month) AS mom_change,
       ROUND(100.0 * (amt - LAG(amt) OVER (ORDER BY issue_month))
                   / LAG(amt) OVER (ORDER BY issue_month), 1) AS mom_change_pct
FROM m
ORDER BY issue_month;

-- E5
SELECT loan_id, grade, loan_amnt,
       ROUND(AVG(loan_amnt) OVER (PARTITION BY grade), 0) AS grade_avg,
       ROUND(100.0 * (loan_amnt / AVG(loan_amnt) OVER (PARTITION BY grade) - 1), 1) AS pct_vs_grade_avg
FROM workspace.default.loans_practice
ORDER BY grade, loan_id;

-- E6
WITH m AS (
  SELECT issue_month, SUM(loan_amnt) AS amt
  FROM workspace.default.loans_practice
  GROUP BY issue_month
)
SELECT issue_month, amt,
       ROUND(AVG(amt) OVER (ORDER BY issue_month ROWS BETWEEN 2 PRECEDING AND CURRENT ROW), 0) AS moving_avg_3m
FROM m
ORDER BY issue_month;
-- Note: months 1 and 2 average fewer than 3 months. Say so in an interview.

-- E7
SELECT state,
       SUM(loan_amnt) AS exposure,
       ROUND(100.0 * SUM(loan_amnt) / SUM(SUM(loan_amnt)) OVER (), 1) AS share_pct
FROM workspace.default.loans_practice
GROUP BY state
ORDER BY exposure DESC;

-- E8
SELECT loan_id, grade, issue_month,
       FIRST_VALUE(loan_id) OVER (PARTITION BY grade ORDER BY issue_month, loan_id) AS first_loan,
       LAST_VALUE(loan_id)  OVER (PARTITION BY grade ORDER BY issue_month, loan_id
                                  ROWS BETWEEN UNBOUNDED PRECEDING AND UNBOUNDED FOLLOWING) AS last_loan
FROM workspace.default.loans_practice
ORDER BY grade, issue_month, loan_id;
-- The trap: with ORDER BY and no frame, the default frame ends at the CURRENT ROW,
-- so LAST_VALUE just returns the current row's loan_id. Set the frame explicitly.

-- E9
WITH q AS (
  SELECT loan_id, int_rate, loan_status,
         NTILE(4) OVER (ORDER BY int_rate) AS rate_quartile
  FROM workspace.default.loans_practice
)
SELECT rate_quartile,
       COUNT(*) AS loans,
       MIN(int_rate) AS min_rate, MAX(int_rate) AS max_rate,
       ROUND(100.0 * SUM(CASE WHEN loan_status = 'Charged Off' THEN 1 ELSE 0 END) / COUNT(*), 1) AS default_rate_pct
FROM q
GROUP BY rate_quartile
ORDER BY rate_quartile;

-- E10
WITH m AS (
  SELECT issue_month,
         COUNT(*) AS loans,
         SUM(CASE WHEN loan_status = 'Charged Off' THEN 1 ELSE 0 END) AS defaults
  FROM workspace.default.loans_practice
  GROUP BY issue_month
)
SELECT issue_month, loans, defaults,
       SUM(defaults) OVER (ORDER BY issue_month) AS cum_defaults,
       SUM(loans)    OVER (ORDER BY issue_month) AS cum_loans,
       ROUND(100.0 * SUM(defaults) OVER (ORDER BY issue_month)
                   / SUM(loans)    OVER (ORDER BY issue_month), 1) AS cum_default_rate_pct
FROM m
ORDER BY issue_month;
