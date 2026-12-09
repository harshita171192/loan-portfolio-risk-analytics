-- =====================================================================
-- Day 2 build: load the Lending Club file into a table and profile it
-- Project: Loan Portfolio Risk Analytics (Databricks SQL)
-- Run each step on its own (highlight it, then Ctrl+Enter).
-- =====================================================================

-- STEP 1: Load the raw file into a Delta table (run once, takes a few minutes).
-- Every column is kept as text here on purpose: raw = exactly what the source sent.
-- Types are cleaned in the staging step (Day 4).
CREATE OR REPLACE TABLE workspace.default.raw_loans AS
SELECT *
FROM read_files(
  '/Volumes/workspace/default/raw/accepted_2007_to_2018Q4.csv.gz',
  format          => 'csv',
  header          => true,
  inferColumnTypes => false,
  multiLine       => true,
  escape          => '"'
);

-- STEP 2: Row count. Expect about 2.26 million rows.
SELECT COUNT(*) AS total_rows FROM workspace.default.raw_loans;

-- STEP 3: Look at the dates. issue_d is text like 'Dec-2015'.
SELECT issue_d, COUNT(*) AS loans
FROM workspace.default.raw_loans
GROUP BY issue_d
ORDER BY loans DESC
LIMIT 10;

-- STEP 4: Loans per issue year (convert the text date first).
SELECT YEAR(TO_DATE(issue_d, 'MMM-yyyy')) AS issue_year,
       COUNT(*) AS loans
FROM workspace.default.raw_loans
GROUP BY YEAR(TO_DATE(issue_d, 'MMM-yyyy'))
ORDER BY issue_year;
-- Rows with a NULL year = issue_d missing or not a real date. Note how many.

-- STEP 5: Find the rows that are not real loans (NULL year from Step 4).
SELECT id, member_id, loan_amnt, issue_d
FROM workspace.default.raw_loans
WHERE TO_DATE(issue_d, 'MMM-yyyy') IS NULL
LIMIT 20;

-- STEP 6: Null check on the key columns (as % of all rows).
SELECT
  COUNT(*) AS total_rows,
  ROUND(100.0 * SUM(CASE WHEN id          IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS id_null_pct,
  ROUND(100.0 * SUM(CASE WHEN loan_amnt   IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS loan_amnt_null_pct,
  ROUND(100.0 * SUM(CASE WHEN int_rate    IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS int_rate_null_pct,
  ROUND(100.0 * SUM(CASE WHEN grade       IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS grade_null_pct,
  ROUND(100.0 * SUM(CASE WHEN loan_status IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS loan_status_null_pct,
  ROUND(100.0 * SUM(CASE WHEN annual_inc  IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS annual_inc_null_pct,
  ROUND(100.0 * SUM(CASE WHEN dti         IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS dti_null_pct,
  ROUND(100.0 * SUM(CASE WHEN emp_title   IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS emp_title_null_pct,
  ROUND(100.0 * SUM(CASE WHEN emp_length  IS NULL THEN 1 ELSE 0 END) / COUNT(*), 2) AS emp_length_null_pct
FROM workspace.default.raw_loans;

-- STEP 7: What loan statuses exist? (decides how we define "default" on Day 4)
SELECT loan_status, COUNT(*) AS loans
FROM workspace.default.raw_loans
GROUP BY loan_status
ORDER BY loans DESC;

-- STEP 8: Value ranges of the main numbers (cast text to numbers to check).
SELECT
  MIN(CAST(loan_amnt AS DOUBLE))  AS min_amt,  MAX(CAST(loan_amnt AS DOUBLE))  AS max_amt,
  MIN(CAST(int_rate AS DOUBLE))   AS min_rate, MAX(CAST(int_rate AS DOUBLE))   AS max_rate,
  MIN(CAST(annual_inc AS DOUBLE)) AS min_inc,  MAX(CAST(annual_inc AS DOUBLE)) AS max_inc,
  MIN(CAST(dti AS DOUBLE))        AS min_dti,  MAX(CAST(dti AS DOUBLE))        AS max_dti
FROM workspace.default.raw_loans;

-- STEP 9: Duplicate loan IDs? (should be 0)
SELECT COUNT(*) - COUNT(DISTINCT id) AS duplicate_ids
FROM workspace.default.raw_loans;

-- STEP 10: Small categorical columns: what values do they hold?
SELECT term, COUNT(*) AS loans FROM workspace.default.raw_loans GROUP BY term ORDER BY loans DESC;
SELECT grade, COUNT(*) AS loans FROM workspace.default.raw_loans GROUP BY grade ORDER BY grade;
SELECT emp_length, COUNT(*) AS loans FROM workspace.default.raw_loans GROUP BY emp_length ORDER BY loans DESC;
SELECT purpose, COUNT(*) AS loans FROM workspace.default.raw_loans GROUP BY purpose ORDER BY loans DESC;
