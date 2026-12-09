# Data dictionary

Star schema in Databricks (`workspace.default`), loans issued 2014-2018. Drafted with AI (Claude), then checked against the tables: column types from `DESCRIBE TABLE`, values and counts from the profiling, fact checks and DQ1-DQ5 queries.

## fact_loan
One row per loan issued 2014-2018, as at the end-2018 snapshot. 2,029,952 rows.

| Column | Type | Description | Checked against data |
| --- | --- | --- | --- |
| loan_id | string | Lending Club loan ID. Degenerate dimension (no separate table) | Unique: 2,029,952 distinct (DQ2) |
| issue_date_key | int | Issue month as yyyyMMdd (first day of month); joins to dim_date | 0 NULLs, 0 orphans (DQ1, DQ5) |
| last_pymnt_date_key | int | Date of last payment received, yyyyMMdd; joins to dim_date as a second role | NULL for 2,194 loans: 2,092 defaulted without any payment, 102 open (DQ1) |
| grade_key | int | Joins to dim_grade | 0 NULLs, 0 orphans |
| borrower_profile_key | int | Joins to dim_borrower_profile | 0 orphans |
| purpose_key | int | Joins to dim_purpose | 0 orphans |
| geography_key | int | Joins to dim_geography (state + zip3) | 0 orphans |
| loan_status_key | int | Joins to dim_loan_status | 0 NULLs, 0 orphans |
| term_months | int | Loan term: 36 or 60 | Only 36 and 60 present (DQ4) |
| loan_amnt | double | Amount the borrower applied for, USD. Additive | $1,000-$40,000; total $30,843,238,275 matches raw (DQ3, DQ4) |
| funded_amnt | double | Amount funded, USD. Never above loan_amnt. Additive | 0 rows above loan_amnt (DQ4) |
| installment | double | Monthly payment, USD | |
| total_pymnt | double | Total received so far (principal + interest), USD | |
| total_rec_prncp | double | Principal repaid so far, USD | Never above funded_amnt (DQ4) |
| recoveries | double | Amount recovered after charge-off, USD | About 10-11% of gross loss for every grade (Q13) |
| int_rate | double | Interest rate in percent (12.5 means 12.5%). Non-additive: use loan-weighted average | 5.31-30.99 (DQ4) |
| annual_inc | double | Self-reported annual income, USD. Non-additive | 0 or above $1M flagged by income_valid |
| dti | double | Debt-to-income ratio in percent. Non-additive | Negative, above 100 or missing flagged by dti_valid |
| fico_score | int | Midpoint of the FICO range at application. Non-additive | 662-847 (DQ4) |
| is_default | int | 1 = Defaulted, 0 = Paid, NULL = still open (outcome unknown) | NULL for 912,559 open loans (DQ1) |
| income_valid | boolean | false when annual_inc is 0 or above $1,000,000 | 2,218 false (DQ4) |
| dti_valid | boolean | false when dti is below 0, above 100 or missing | 4,274 not valid (DQ4) |

Default rate is always defaults / closed loans: `SUM(is_default) / COUNT(is_default)`.

## dim_date
One row per calendar day, 2014-01-01 to 2019-12-31. 2,191 rows.

| Column | Type | Description |
| --- | --- | --- |
| date_key | int | yyyyMMdd, primary key |
| full_date | date | The date |
| year | int | Calendar year |
| quarter | int | 1-4 |
| month | int | 1-12 |
| year_month | string | yyyy-MM, sorts correctly as text |

## dim_grade
One row per sub-grade. 35 rows.

| Column | Type | Description |
| --- | --- | --- |
| grade_key | int | Surrogate key |
| grade | string | A (lowest risk) to G (highest risk) |
| sub_grade | string | A1 to G5 |

## dim_borrower_profile
One row per distinct combination of borrower attributes at application. 21,086 rows. Not one row per person: member_id is empty in the source, so borrowers cannot be identified.

| Column | Type | Description |
| --- | --- | --- |
| borrower_profile_key | int | Surrogate key |
| emp_length | string | < 1 year, 1 year ... 10+ years, Unknown (blank in source). Sort with a custom key, not alphabetically |
| home_ownership | string | Home ownership status at application |
| verification_status | string | Whether income was verified |
| application_type | string | Individual or joint application |
| income_band | string | Numbered bands: 1. <40k ... 6. 150k+, plus Invalid |
| fico_band | string | 2. 660-699, 3. 700-739, 4. 740-779, 5. 780+. Band 1 (below 660) never occurs: no borrower is below FICO 660 |
| dti_band | string | 1. 0-10, 2. 10-20, 3. 20-30, 4. 30-40, 5. 40+, Invalid or missing |

## dim_purpose
One row per loan purpose. 14 rows.

| Column | Type | Description |
| --- | --- | --- |
| purpose_key | int | Surrogate key |
| purpose | string | e.g. debt_consolidation, credit_card, small_business. wedding, educational and renewable_energy have too few loans to rank |

## dim_geography
One row per state + 3-digit zip prefix. 3,300 rows (725 zip3 prefixes appear under more than one state).

| Column | Type | Description |
| --- | --- | --- |
| geography_key | int | Surrogate key |
| addr_state | string | Two-letter US state code. Group by this for state-level results |
| zip3 | string | First 3 digits of the zip code |
| region | string | US Census region |

## dim_loan_status
One row per source loan status present in 2014-2018. 7 rows.

| Column | Type | Description |
| --- | --- | --- |
| loan_status_key | int | Surrogate key |
| loan_status | string | Source status, e.g. Fully Paid, Charged Off, Current, Late (31-120 days) |
| status_group | string | Paid, Defaulted, Delinquent or Current |
| is_closed | boolean | true for Paid and Defaulted |

## Fixes made when checking the AI draft
- dim_geography: draft expected about 900 rows; actual 3,300 because zip3 prefixes cross state lines.
- dim_loan_status: draft expected 9 statuses; actual 7 (the credit-policy statuses do not occur in 2014-2018).
- last_pymnt_date_key: draft did not mention NULLs; 2,194 loans have none.
