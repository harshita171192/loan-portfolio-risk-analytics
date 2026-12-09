-- =====================================================================
-- Day 4: staging table + dimension tables (Databricks SQL)
-- Project: Loan Portfolio Risk Analytics
-- Run ONE step at a time (highlight it, then Ctrl+Enter) and check the
-- result before moving on.
-- =====================================================================


-- =====================================================================
-- STEP 1: stg_loans  (clean, typed, 2014-2018 only)
-- What happens here:
--   * footer rows removed (issue_d is NULL for them)
--   * text columns turned into numbers and dates (TRY_CAST = NULL if a
--     value cannot be converted, instead of failing the whole query)
--   * missing emp_title / emp_length labelled 'Unknown'
--   * status_group, is_default, validity flags and bands added
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.stg_loans AS
WITH typed AS (
  SELECT
    id                                                     AS loan_id,
    TO_DATE(issue_d, 'MMM-yyyy')                           AS issue_date,
    TRY_CAST(loan_amnt        AS DOUBLE)                   AS loan_amnt,
    TRY_CAST(funded_amnt      AS DOUBLE)                   AS funded_amnt,
    TRY_CAST(TRIM(REPLACE(term, 'months', '')) AS INT)     AS term_months,
    TRY_CAST(int_rate         AS DOUBLE)                   AS int_rate,
    TRY_CAST(installment      AS DOUBLE)                   AS installment,
    grade,
    sub_grade,
    COALESCE(NULLIF(TRIM(emp_title), ''), 'Unknown')       AS emp_title,
    COALESCE(emp_length, 'Unknown')                        AS emp_length,
    home_ownership,
    TRY_CAST(annual_inc       AS DOUBLE)                   AS annual_inc,
    verification_status,
    loan_status,
    purpose,
    LEFT(zip_code, 3)                                      AS zip3,
    addr_state,
    TRY_CAST(dti              AS DOUBLE)                   AS dti,
    TRY_CAST((TRY_CAST(fico_range_low AS DOUBLE)
            + TRY_CAST(fico_range_high AS DOUBLE)) / 2 AS INT) AS fico_score,
    application_type,
    TRY_CAST(total_pymnt      AS DOUBLE)                   AS total_pymnt,
    TRY_CAST(total_rec_prncp  AS DOUBLE)                   AS total_rec_prncp,
    TRY_CAST(recoveries       AS DOUBLE)                   AS recoveries,
    TO_DATE(last_pymnt_d, 'MMM-yyyy')                      AS last_pymnt_date
  FROM workspace.default.raw_loans
  WHERE issue_d IS NOT NULL
),
labelled AS (
  SELECT
    *,
    CASE
      WHEN loan_status IN ('Fully Paid',
                           'Does not meet the credit policy. Status:Fully Paid')  THEN 'Paid'
      WHEN loan_status IN ('Charged Off', 'Default',
                           'Does not meet the credit policy. Status:Charged Off') THEN 'Defaulted'
      WHEN loan_status IN ('Late (31-120 days)', 'Late (16-30 days)',
                           'In Grace Period')                                     THEN 'Delinquent'
      WHEN loan_status = 'Current'                                                THEN 'Current'
      ELSE 'Other'
    END AS status_group,
    COALESCE(annual_inc > 0 AND annual_inc <= 1000000, FALSE) AS income_valid,
    COALESCE(dti >= 0 AND dti <= 100, FALSE)                  AS dti_valid
  FROM typed
  WHERE YEAR(issue_date) BETWEEN 2014 AND 2018
)
SELECT
  *,
  CASE status_group WHEN 'Defaulted' THEN 1 WHEN 'Paid' THEN 0 END AS is_default,  -- NULL = still open
  CASE
    WHEN NOT income_valid      THEN 'Invalid'
    WHEN annual_inc <  40000   THEN '1. <40k'
    WHEN annual_inc <  60000   THEN '2. 40-60k'
    WHEN annual_inc <  80000   THEN '3. 60-80k'
    WHEN annual_inc < 100000   THEN '4. 80-100k'
    WHEN annual_inc < 150000   THEN '5. 100-150k'
    ELSE                            '6. 150k+'
  END AS income_band,
  CASE
    WHEN fico_score IS NULL THEN 'Unknown'
    WHEN fico_score < 660   THEN '1. <660'
    WHEN fico_score < 700   THEN '2. 660-699'
    WHEN fico_score < 740   THEN '3. 700-739'
    WHEN fico_score < 780   THEN '4. 740-779'
    ELSE                         '5. 780+'
  END AS fico_band,
  CASE
    WHEN NOT dti_valid THEN 'Invalid or missing'
    WHEN dti < 10      THEN '1. 0-10'
    WHEN dti < 20      THEN '2. 10-20'
    WHEN dti < 30      THEN '3. 20-30'
    WHEN dti < 40      THEN '4. 30-40'
    ELSE                    '5. 40+'
  END AS dti_band
FROM labelled;

-- CHECK 1a: row count. Expect 2,029,952 (the 2014-2018 total from Day 2).
SELECT COUNT(*) AS stg_rows FROM workspace.default.stg_loans;

-- CHECK 1b: no loan should land in 'Other'. Expect 0.
SELECT COUNT(*) AS other_status FROM workspace.default.stg_loans WHERE status_group = 'Other';

-- CHECK 1c: status groups and default rate on closed loans.
SELECT status_group,
       COUNT(*) AS loans,
       ROUND(100.0 * COUNT(*) / SUM(COUNT(*)) OVER (), 1) AS pct_of_loans
FROM workspace.default.stg_loans
GROUP BY status_group
ORDER BY loans DESC;

SELECT ROUND(100.0 * SUM(is_default) / COUNT(is_default), 1) AS default_rate_closed_pct
FROM workspace.default.stg_loans;   -- COUNT(is_default) skips NULLs = closed loans only

-- CHECK 1d: conversions that failed (should all be 0 or tiny).
SELECT
  SUM(CASE WHEN loan_amnt   IS NULL THEN 1 ELSE 0 END) AS bad_loan_amnt,
  SUM(CASE WHEN int_rate    IS NULL THEN 1 ELSE 0 END) AS bad_int_rate,
  SUM(CASE WHEN term_months IS NULL THEN 1 ELSE 0 END) AS bad_term,
  SUM(CASE WHEN fico_score  IS NULL THEN 1 ELSE 0 END) AS bad_fico
FROM workspace.default.stg_loans;


-- =====================================================================
-- STEP 2: dim_date  (one row per calendar day, 2014-2019)
-- 2019 is included so last payment dates also fit.
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.dim_date AS
WITH days AS (
  SELECT EXPLODE(SEQUENCE(DATE'2014-01-01', DATE'2019-12-31', INTERVAL 1 DAY)) AS full_date
)
SELECT
  CAST(DATE_FORMAT(full_date, 'yyyyMMdd') AS INT) AS date_key,
  full_date,
  YEAR(full_date)                    AS year,
  QUARTER(full_date)                 AS quarter,
  MONTH(full_date)                   AS month,
  DATE_FORMAT(full_date, 'MMM')      AS month_name,
  DATE_FORMAT(full_date, 'yyyy-MM')  AS year_month
FROM days;

-- CHECK 2: expect 2,191 days (6 years incl. 2016 leap year) and no duplicate keys.
SELECT COUNT(*) AS days, COUNT(DISTINCT date_key) AS distinct_keys FROM workspace.default.dim_date;


-- =====================================================================
-- STEP 3: dim_grade  (one row per sub-grade)
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.dim_grade AS
WITH g AS (
  SELECT DISTINCT grade, sub_grade
  FROM workspace.default.stg_loans
)
SELECT ROW_NUMBER() OVER (ORDER BY sub_grade) AS grade_key,
       grade,
       sub_grade
FROM g;

-- CHECK 3: expect 35 rows (A1 to G5) and 35 distinct sub-grades.
SELECT COUNT(*) AS grade_rows, COUNT(DISTINCT sub_grade) AS distinct_sub_grades
FROM workspace.default.dim_grade;


-- =====================================================================
-- STEP 4: dim_purpose  (one row per loan purpose)
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.dim_purpose AS
WITH p AS (
  SELECT DISTINCT purpose FROM workspace.default.stg_loans
)
SELECT ROW_NUMBER() OVER (ORDER BY purpose) AS purpose_key,
       purpose
FROM p;

-- CHECK 4
SELECT * FROM workspace.default.dim_purpose ORDER BY purpose_key;


-- =====================================================================
-- STEP 5: dim_geography  (one row per state + 3-digit zip)
-- Region = US Census Bureau regions.
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.dim_geography AS
WITH geo AS (
  SELECT DISTINCT addr_state, zip3 FROM workspace.default.stg_loans
)
SELECT ROW_NUMBER() OVER (ORDER BY addr_state, zip3) AS geography_key,
       addr_state,
       zip3,
       CASE
         WHEN addr_state IN ('CT','ME','MA','NH','RI','VT','NJ','NY','PA') THEN 'Northeast'
         WHEN addr_state IN ('IL','IN','MI','OH','WI','IA','KS','MN','MO','NE','ND','SD') THEN 'Midwest'
         WHEN addr_state IN ('DE','FL','GA','MD','NC','SC','VA','DC','WV','AL','KY','MS','TN',
                             'AR','LA','OK','TX') THEN 'South'
         WHEN addr_state IN ('AZ','CO','ID','MT','NV','NM','UT','WY','AK','CA','HI','OR','WA') THEN 'West'
         ELSE 'Unknown'
       END AS region
FROM geo;

-- CHECK 5: key must be unique, and how many rows fell into 'Unknown' region?
SELECT COUNT(*) AS geo_rows,
       COUNT(DISTINCT addr_state, zip3) AS distinct_combos,
       SUM(CASE WHEN region = 'Unknown' THEN 1 ELSE 0 END) AS unknown_region
FROM workspace.default.dim_geography;


-- =====================================================================
-- STEP 6: dim_loan_status  (one row per source status)
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.dim_loan_status AS
WITH s AS (
  SELECT DISTINCT loan_status, status_group FROM workspace.default.stg_loans
)
SELECT ROW_NUMBER() OVER (ORDER BY status_group, loan_status) AS loan_status_key,
       loan_status,
       status_group,
       status_group IN ('Paid', 'Defaulted') AS is_closed
FROM s;

-- CHECK 6
SELECT * FROM workspace.default.dim_loan_status ORDER BY loan_status_key;


-- =====================================================================
-- STEP 7: dim_borrower_profile  (one row per combination of borrower attributes)
-- =====================================================================
CREATE OR REPLACE TABLE workspace.default.dim_borrower_profile AS
WITH bp AS (
  SELECT DISTINCT emp_length, home_ownership, verification_status,
                  application_type, income_band, fico_band, dti_band
  FROM workspace.default.stg_loans
)
SELECT ROW_NUMBER() OVER (ORDER BY emp_length, home_ownership, verification_status,
                                   application_type, income_band, fico_band, dti_band)
         AS borrower_profile_key,
       *
FROM bp;

-- CHECK 7: how many profiles, and is the combination unique?
SELECT COUNT(*) AS profiles,
       COUNT(DISTINCT emp_length, home_ownership, verification_status,
                      application_type, income_band, fico_band, dti_band) AS distinct_combos
FROM workspace.default.dim_borrower_profile;


-- =====================================================================
-- FINAL CHECK: every table and its row count
-- =====================================================================
SELECT 'stg_loans' AS table_name, COUNT(*) AS rows FROM workspace.default.stg_loans
UNION ALL SELECT 'dim_date',             COUNT(*) FROM workspace.default.dim_date
UNION ALL SELECT 'dim_grade',            COUNT(*) FROM workspace.default.dim_grade
UNION ALL SELECT 'dim_purpose',          COUNT(*) FROM workspace.default.dim_purpose
UNION ALL SELECT 'dim_geography',        COUNT(*) FROM workspace.default.dim_geography
UNION ALL SELECT 'dim_loan_status',      COUNT(*) FROM workspace.default.dim_loan_status
UNION ALL SELECT 'dim_borrower_profile', COUNT(*) FROM workspace.default.dim_borrower_profile;
