-- =====================================================================
-- Day 5: fact_loan (Databricks SQL)
-- Project: Loan Portfolio Risk Analytics
-- Grain: one row per loan issued 2014-2018, as at the end-2018 snapshot.
-- Run ONE step at a time and check each result.
-- =====================================================================


-- =====================================================================
-- STEP 1: build fact_loan
-- * Every join is a LEFT JOIN, so no loan can be lost.
-- * <=> is the NULL-safe "equals": NULL <=> NULL is TRUE (plain = gives
--   UNKNOWN, see the J3 exercise). Used where a column may be NULL.
-- * Each dimension is unique on its join columns (checked on Day 4),
--   so no join can multiply rows (no fan-out, see J1).
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.fact_loan AS
SELECT
  s.loan_id,                                                        -- degenerate dimension
  CAST(DATE_FORMAT(s.issue_date, 'yyyyMMdd') AS INT)       AS issue_date_key,
  CAST(DATE_FORMAT(s.last_pymnt_date, 'yyyyMMdd') AS INT)  AS last_pymnt_date_key,  -- role-playing date
  g.grade_key,
  bp.borrower_profile_key,
  p.purpose_key,
  geo.geography_key,
  ls.loan_status_key,
  s.term_months,
  -- additive measures
  s.loan_amnt,
  s.funded_amnt,
  s.installment,
  s.total_pymnt,
  s.total_rec_prncp,
  s.recoveries,
  -- non-additive measures
  s.int_rate,
  s.annual_inc,
  s.dti,
  s.fico_score,
  -- flags
  s.is_default,
  s.income_valid,
  s.dti_valid
FROM workspace.default.stg_loans s
LEFT JOIN workspace.default.dim_grade g
       ON s.sub_grade = g.sub_grade
LEFT JOIN workspace.default.dim_purpose p
       ON s.purpose <=> p.purpose
LEFT JOIN workspace.default.dim_geography geo
       ON  s.addr_state <=> geo.addr_state
       AND s.zip3       <=> geo.zip3
LEFT JOIN workspace.default.dim_loan_status ls
       ON s.loan_status = ls.loan_status
LEFT JOIN workspace.default.dim_borrower_profile bp
       ON  s.emp_length          <=> bp.emp_length
       AND s.home_ownership      <=> bp.home_ownership
       AND s.verification_status <=> bp.verification_status
       AND s.application_type    <=> bp.application_type
       AND s.income_band         <=> bp.income_band
       AND s.fico_band           <=> bp.fico_band
       AND s.dti_band            <=> bp.dti_band;


-- =====================================================================
-- STEP 2: checks
-- =====================================================================

-- CHECK 2a: row count and unique loans. Both must be 2,029,952.
--           More = fan-out from a join. Fewer = loans lost.
SELECT COUNT(*) AS fact_rows, COUNT(DISTINCT loan_id) AS distinct_loans
FROM workspace.default.fact_loan;

-- CHECK 2b: every loan found its dimensions (orphan keys). All must be 0.
SELECT
  SUM(CASE WHEN grade_key            IS NULL THEN 1 ELSE 0 END) AS no_grade,
  SUM(CASE WHEN borrower_profile_key IS NULL THEN 1 ELSE 0 END) AS no_borrower_profile,
  SUM(CASE WHEN purpose_key          IS NULL THEN 1 ELSE 0 END) AS no_purpose,
  SUM(CASE WHEN geography_key        IS NULL THEN 1 ELSE 0 END) AS no_geography,
  SUM(CASE WHEN loan_status_key      IS NULL THEN 1 ELSE 0 END) AS no_loan_status,
  SUM(CASE WHEN d.date_key           IS NULL THEN 1 ELSE 0 END) AS no_issue_date
FROM workspace.default.fact_loan f
LEFT JOIN workspace.default.dim_date d ON f.issue_date_key = d.date_key;

-- CHECK 2c: money reconciles to staging. Difference must be 0.
SELECT
  (SELECT SUM(loan_amnt) FROM workspace.default.stg_loans) AS stg_loan_amnt,
  (SELECT SUM(loan_amnt) FROM workspace.default.fact_loan) AS fact_loan_amnt,
  (SELECT SUM(loan_amnt) FROM workspace.default.stg_loans)
- (SELECT SUM(loan_amnt) FROM workspace.default.fact_loan) AS difference;

-- CHECK 2d: the star works end to end. Default rate by grade through the
--           star joins. The total over all grades should be 20.9%.
SELECT g.grade,
       COUNT(*)                                                     AS loans,
       ROUND(100.0 * SUM(f.is_default) / COUNT(f.is_default), 1)   AS default_rate_closed_pct
FROM workspace.default.fact_loan f
JOIN workspace.default.dim_grade g ON f.grade_key = g.grade_key
GROUP BY g.grade
ORDER BY g.grade;
