-- Day 6: data-quality checks DQ1-DQ5 on fact_loan
-- All five passed on 08-Dec-2026.

-- DQ1: NULL counts in key fact columns
SELECT
  COUNT(*)                                                       AS total_rows,
  SUM(CASE WHEN loan_id             IS NULL THEN 1 ELSE 0 END)   AS null_loan_id,
  SUM(CASE WHEN issue_date_key      IS NULL THEN 1 ELSE 0 END)   AS null_issue_date_key,
  SUM(CASE WHEN grade_key           IS NULL THEN 1 ELSE 0 END)   AS null_grade_key,
  SUM(CASE WHEN loan_status_key     IS NULL THEN 1 ELSE 0 END)   AS null_loan_status_key,
  SUM(CASE WHEN loan_amnt           IS NULL THEN 1 ELSE 0 END)   AS null_loan_amnt,
  SUM(CASE WHEN funded_amnt         IS NULL THEN 1 ELSE 0 END)   AS null_funded_amnt,
  SUM(CASE WHEN int_rate            IS NULL THEN 1 ELSE 0 END)   AS null_int_rate,
  SUM(CASE WHEN term_months         IS NULL THEN 1 ELSE 0 END)   AS null_term_months,
  SUM(CASE WHEN is_default          IS NULL THEN 1 ELSE 0 END)   AS null_is_default,
  SUM(CASE WHEN last_pymnt_date_key IS NULL THEN 1 ELSE 0 END)   AS null_last_pymnt_date_key
FROM workspace.default.fact_loan;
-- Result: 2,029,952 rows; 0 NULLs in every core field.
-- null_is_default = 912,559 (open loans, by design); null_last_pymnt_date_key = 2,194.

-- DQ1b: who has no payment date?
SELECT CASE WHEN is_default = 1 THEN 'Defaulted' WHEN is_default = 0 THEN 'Paid' ELSE 'Open' END AS outcome,
       COUNT(*) AS loans_with_no_payment_date
FROM workspace.default.fact_loan
WHERE last_pymnt_date_key IS NULL
GROUP BY 1;
-- Result: Defaulted 2,092 (first-payment defaults: never paid once) | Open 102 | Paid 0

-- DQ2: duplicate loan IDs
SELECT COUNT(*) AS fact_rows, COUNT(DISTINCT loan_id) AS distinct_loans
FROM workspace.default.fact_loan;
-- Result: 2,029,952 = 2,029,952 (no duplicates)

-- DQ3: raw (2014-2018) vs fact - loan count and total amount
WITH raw AS (
  SELECT COUNT(*)                        AS loans,
         SUM(CAST(loan_amnt AS DOUBLE))  AS loan_amnt
  FROM workspace.default.raw_loans
  WHERE YEAR(TO_DATE(issue_d, 'MMM-yyyy')) BETWEEN 2014 AND 2018
),
fact AS (
  SELECT COUNT(*)        AS loans,
         SUM(loan_amnt)  AS loan_amnt
  FROM workspace.default.fact_loan
)
SELECT raw.loans                       AS raw_loans,
       fact.loans                      AS fact_loans,
       raw.loans - fact.loans          AS loan_diff,
       raw.loan_amnt                   AS raw_amnt,
       fact.loan_amnt                  AS fact_amnt,
       raw.loan_amnt - fact.loan_amnt  AS amnt_diff
FROM raw CROSS JOIN fact;
-- Result: 2,029,952 vs 2,029,952; $30,843,238,275 vs $30,843,238,275; differences 0 and 0

-- DQ4: valid ranges
SELECT
  MIN(int_rate)   AS min_rate,  MAX(int_rate)   AS max_rate,
  MIN(loan_amnt)  AS min_amnt,  MAX(loan_amnt)  AS max_amnt,
  MIN(fico_score) AS min_fico,  MAX(fico_score) AS max_fico,
  SUM(CASE WHEN int_rate  <= 0 OR int_rate > 40           THEN 1 ELSE 0 END) AS bad_int_rate,
  SUM(CASE WHEN loan_amnt <= 0 OR loan_amnt > 40000       THEN 1 ELSE 0 END) AS bad_loan_amnt,
  SUM(CASE WHEN funded_amnt > loan_amnt                   THEN 1 ELSE 0 END) AS funded_above_requested,
  SUM(CASE WHEN term_months NOT IN (36, 60)               THEN 1 ELSE 0 END) AS bad_term,
  SUM(CASE WHEN fico_score < 300 OR fico_score > 850      THEN 1 ELSE 0 END) AS bad_fico,
  SUM(CASE WHEN total_rec_prncp > funded_amnt + 1         THEN 1 ELSE 0 END) AS repaid_above_funded,
  SUM(CASE WHEN dti_valid    = false OR dti_valid IS NULL THEN 1 ELSE 0 END) AS flagged_dti,
  SUM(CASE WHEN income_valid = false                      THEN 1 ELSE 0 END) AS flagged_income
FROM workspace.default.fact_loan;
-- Result: rate 5.31-30.99 | amount 1,000-40,000 | FICO 662-847
-- All bad_* = 0; flagged_dti 4,274; flagged_income 2,218 (kept, flagged, excluded from their analyses)

-- DQ5: orphan keys between fact and dimensions
SELECT
  SUM(CASE WHEN grade_key            IS NULL THEN 1 ELSE 0 END) AS no_grade,
  SUM(CASE WHEN borrower_profile_key IS NULL THEN 1 ELSE 0 END) AS no_borrower_profile,
  SUM(CASE WHEN purpose_key          IS NULL THEN 1 ELSE 0 END) AS no_purpose,
  SUM(CASE WHEN geography_key        IS NULL THEN 1 ELSE 0 END) AS no_geography,
  SUM(CASE WHEN loan_status_key      IS NULL THEN 1 ELSE 0 END) AS no_loan_status,
  SUM(CASE WHEN d.date_key           IS NULL THEN 1 ELSE 0 END) AS no_issue_date
FROM workspace.default.fact_loan f
LEFT JOIN workspace.default.dim_date d ON f.issue_date_key = d.date_key;
-- Result: 0 for every dimension
