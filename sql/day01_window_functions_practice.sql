-- =====================================================================
-- Day 1: Window functions practice (Databricks SQL)
-- Run the SETUP block once in the Databricks SQL editor, then try each
-- exercise yourself. Check your answers in day01_solutions.sql AFTER.
-- =====================================================================

-- ---------- SETUP: a small loans table shaped like Lending Club ----------
CREATE OR REPLACE TABLE workspace.default.loans_practice (
  loan_id      INT,
  issue_month  DATE,
  grade        STRING,
  state        STRING,
  loan_amnt    INT,
  int_rate     DOUBLE,
  term_months  INT,
  loan_status  STRING
);

INSERT INTO workspace.default.loans_practice VALUES
 (1,  DATE'2018-01-01','A','CA',10000, 6.5,36,'Fully Paid'),
 (2,  DATE'2018-01-01','B','TX',15000,10.2,36,'Fully Paid'),
 (3,  DATE'2018-01-01','C','NY',12000,14.1,60,'Charged Off'),
 (4,  DATE'2018-01-01','A','CA',20000, 6.9,36,'Fully Paid'),
 (5,  DATE'2018-02-01','B','FL',15000,10.9,36,'Current'),
 (6,  DATE'2018-02-01','D','CA', 8000,19.5,60,'Charged Off'),
 (7,  DATE'2018-02-01','C','TX',18000,13.6,36,'Fully Paid'),
 (8,  DATE'2018-02-01','A','NY',20000, 7.1,36,'Current'),
 (9,  DATE'2018-03-01','B','CA',25000,11.4,60,'Charged Off'),
 (10, DATE'2018-03-01','C','FL',12000,15.0,60,'Current'),
 (11, DATE'2018-03-01','D','TX', 6000,21.0,36,'Charged Off'),
 (12, DATE'2018-03-01','A','CA',30000, 6.2,36,'Fully Paid'),
 (13, DATE'2018-04-01','B','NY', 9000, 9.9,36,'Fully Paid'),
 (14, DATE'2018-04-01','C','CA',22000,14.8,60,'Charged Off'),
 (15, DATE'2018-04-01','A','TX',15000, 7.5,36,'Current'),
 (16, DATE'2018-04-01','D','FL',10000,20.2,60,'Current'),
 (17, DATE'2018-05-01','B','CA',15000,10.5,36,'Current'),
 (18, DATE'2018-05-01','C','NY',12000,13.9,36,'Fully Paid'),
 (19, DATE'2018-05-01','A','FL',25000, 6.8,36,'Current'),
 (20, DATE'2018-05-01','D','CA', 7000,22.5,60,'Charged Off'),
 (21, DATE'2018-06-01','B','TX',20000,11.0,60,'Current'),
 (22, DATE'2018-06-01','C','CA',16000,14.4,36,'Current'),
 (23, DATE'2018-06-01','A','NY',10000, 6.6,36,'Fully Paid'),
 (24, DATE'2018-06-01','D','TX', 9000,19.9,36,'Current');

-- ---------- EXERCISES ----------
-- E1  Rank loans by loan_amnt (largest first) within each grade.
--     Show ROW_NUMBER, RANK and DENSE_RANK side by side.
--     Then explain in one line why grades B and C show different numbers in each column.

-- E2  Return only the 2 largest loans per grade. Use QUALIFY.
--     Ties: break them by the lowest loan_id.

-- E3  Monthly total loan amount, plus a running total across the months.

-- E4  Monthly total loan amount, the change vs the previous month (LAG),
--     and that change as a % of the previous month (1 decimal).

-- E5  For every loan: its grade's average loan amount, and how far above or
--     below that average the loan is, in % (1 decimal).

-- E6  Monthly total loan amount and its 3-month moving average.

-- E7  Exposure (total loan_amnt) by state and each state's % share of the total.
--     Hint: SUM(SUM(loan_amnt)) OVER ().

-- E8  For each grade, show the first loan_id and the last loan_id issued
--     (order by issue_month, then loan_id) on every row.
--     Watch out: LAST_VALUE has a trap. Find it.

-- E9  Split loans into 4 interest-rate quartiles with NTILE(4)
--     and show the default rate (Charged Off share) for each quartile.

-- E10 Cumulative default rate by month: cumulative Charged Off loans divided
--     by cumulative loans issued, in % (1 decimal).
