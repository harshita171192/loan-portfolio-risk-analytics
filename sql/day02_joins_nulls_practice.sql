-- =====================================================================
-- Day 2: Joins, fan-out and NULL traps (Databricks SQL)
-- Uses loans_practice from Day 1 plus a small policy table created below.
-- Try each exercise first. Solutions are at the bottom of this file.
-- =====================================================================

-- ---------- SETUP ----------
CREATE OR REPLACE TABLE workspace.default.grade_policy (
  grade       STRING,
  risk_band   STRING,
  max_amount  INT
);

INSERT INTO workspace.default.grade_policy VALUES
 ('A', 'Low',    40000),
 ('B', 'Low',    35000),
 ('B', 'Medium', 35000),   -- duplicate grade B (on purpose)
 ('C', 'Medium', 30000),
 ('E', 'High',   20000),   -- grade E has no loans
 (NULL,'Unknown', 0);      -- a NULL grade (on purpose)
-- Note: grade D has no policy row.

-- ---------- EXERCISES ----------
-- J1  Total loan_amnt per grade using an INNER JOIN between loans_practice and
--     grade_policy on grade. Compare with the true totals from loans_practice alone.
--     Why is grade B too high, and where did grade D go?

-- J2  (a) List loans whose grade has NO policy row (anti-join).
--     (b) List policy grades that have NO loans.

-- J3  Count loans whose grade is NOT IN the policy table's grades.
--     You expect the 5 grade-D loans. What do you actually get, and why?
--     Rewrite it with NOT EXISTS so it returns 5.

-- J4  Fix J1 so grade B is counted once: give each grade one policy row
--     (keep the highest-risk band) BEFORE joining. Totals must match loans_practice.

-- E9  (from Day 1) Split loans into 4 interest-rate quartiles with NTILE(4)
--     and show the default rate (Charged Off share, %) for each quartile.

-- E10 (from Day 1) Cumulative default rate by month: cumulative Charged Off loans
--     divided by cumulative loans issued, in % (1 decimal).


-- =====================================================================
-- SOLUTIONS
-- =====================================================================

-- J1  Inflated by the duplicate B policy row (fan-out), D dropped by INNER JOIN.
SELECT l.grade, SUM(l.loan_amnt) AS joined_total
FROM workspace.default.loans_practice l
JOIN workspace.default.grade_policy p ON l.grade = p.grade
GROUP BY l.grade
ORDER BY l.grade;
-- True totals for comparison:
SELECT grade, SUM(loan_amnt) AS true_total
FROM workspace.default.loans_practice
GROUP BY grade
ORDER BY grade;

-- J2a Loans with no policy
SELECT l.loan_id, l.grade
FROM workspace.default.loans_practice l
LEFT JOIN workspace.default.grade_policy p ON l.grade = p.grade
WHERE p.grade IS NULL
ORDER BY l.loan_id;

-- J2b Policy grades with no loans
SELECT p.grade, p.risk_band
FROM workspace.default.grade_policy p
LEFT JOIN workspace.default.loans_practice l ON p.grade = l.grade
WHERE l.loan_id IS NULL;

-- J3  NOT IN returns 0 rows because the subquery contains a NULL:
--     "grade NOT IN ('A','B','C','E',NULL)" can never be TRUE.
SELECT COUNT(*) AS not_in_count
FROM workspace.default.loans_practice
WHERE grade NOT IN (SELECT grade FROM workspace.default.grade_policy);

SELECT COUNT(*) AS not_exists_count
FROM workspace.default.loans_practice l
WHERE NOT EXISTS (SELECT 1 FROM workspace.default.grade_policy p WHERE p.grade = l.grade);

-- J4  One policy row per grade first, then join (LEFT JOIN keeps grade D)
WITH one_policy AS (
  SELECT grade, risk_band
  FROM workspace.default.grade_policy
  WHERE grade IS NOT NULL
  QUALIFY ROW_NUMBER() OVER (
            PARTITION BY grade
            ORDER BY CASE risk_band WHEN 'High' THEN 1 WHEN 'Medium' THEN 2 ELSE 3 END) = 1
)
SELECT l.grade, p.risk_band, SUM(l.loan_amnt) AS total
FROM workspace.default.loans_practice l
LEFT JOIN one_policy p ON l.grade = p.grade
GROUP BY l.grade, p.risk_band
ORDER BY l.grade;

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
       ROUND(100.0 * SUM(defaults) OVER (ORDER BY issue_month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW)
                   / SUM(loans)    OVER (ORDER BY issue_month ROWS BETWEEN UNBOUNDED PRECEDING AND CURRENT ROW), 1) AS cum_default_rate_pct
FROM m
ORDER BY issue_month;
