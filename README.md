# Loan Portfolio Risk Analytics

Personal project on public Lending Club loan data (loans issued 2014-2018), built in Databricks SQL, Python and Power BI.

## Business question
How healthy is the loan portfolio, which segments drive defaults, and what should the lender change?

## Folder layout
| Folder | What goes here |
| --- | --- |
| sql/ | Table builds (raw, staging, dims, fact), 15 business queries, 5 data-quality checks |
| notebooks/ | Python: EDA, hypothesis tests, regression, default-risk model, forecast |
| powerbi/ | Power BI file and dashboard screenshots |
| excel/ | Reconciliation file |
| ai/ | AI log, job-title classification, executive summary, AI risks note |
| data/ | Data notes only (the raw files are too large for GitHub) |

## Data
- Source: [Lending Club loan data on Kaggle](https://www.kaggle.com/datasets/wordsforthewise/lending-club), file `accepted_2007_to_2018Q4.csv.gz`
- Raw load: 2,260,701 rows, 151 columns, loaded as text into `raw_loans` (Databricks, Delta table)
- In scope: loans issued 2014-2018 = 2,029,952 loans (89.8% of all rows)

## Data model
Star schema: one fact table and six dimensions.

```mermaid
erDiagram
    fact_loan }o--|| dim_date : "issue_date_key"
    fact_loan }o--|| dim_grade : "grade_key"
    fact_loan }o--|| dim_borrower_profile : "borrower_profile_key"
    fact_loan }o--|| dim_purpose : "purpose_key"
    fact_loan }o--|| dim_geography : "geography_key"
    fact_loan }o--|| dim_loan_status : "loan_status_key"

    fact_loan {
        string loan_id "degenerate dimension"
        int issue_date_key FK
        int grade_key FK
        int borrower_profile_key FK
        int purpose_key FK
        int geography_key FK
        int loan_status_key FK
        int term_months
        double loan_amnt "additive"
        double funded_amnt "additive"
        double installment "additive"
        double total_pymnt "additive"
        double total_rec_prncp "additive"
        double recoveries "additive"
        double int_rate "non-additive"
        double annual_inc "non-additive"
        double dti "non-additive"
        int fico_score "non-additive, midpoint of range"
        int is_default "1, 0 or NULL if still open"
        boolean income_valid
        boolean dti_valid
    }
    dim_date {
        int date_key PK "yyyymmdd"
        date full_date
        int year
        int quarter
        int month
        string year_month
    }
    dim_grade {
        int grade_key PK
        string grade
        string sub_grade
    }
    dim_borrower_profile {
        int borrower_profile_key PK
        string emp_length
        string home_ownership
        string verification_status
        string application_type
        string income_band
        string fico_band
        string dti_band
    }
    dim_purpose {
        int purpose_key PK
        string purpose
    }
    dim_geography {
        int geography_key PK
        string addr_state
        string zip3
        string region
    }
    dim_loan_status {
        int loan_status_key PK
        string loan_status
        string status_group
        boolean is_closed
    }
```

### Grain of each table
| Table | One row per | Rows (built) |
| --- | --- | --- |
| fact_loan | Loan issued 2014-2018, as at the end-2018 snapshot | 2,029,952 (built on Day 5) |
| dim_date | Calendar day (2014-2019, so last payment dates also fit) | 2,191 |
| dim_grade | Sub-grade (A1 to G5) | 35 |
| dim_borrower_profile | Distinct combination of borrower attributes at application | 21,086 |
| dim_purpose | Loan purpose | 14 |
| dim_geography | 3-digit zip prefix within a state | 3,300 |
| dim_loan_status | Source loan status value (2014-2018) | 7 |

### Design decisions
- **Borrower profile, not borrower.** `member_id` is empty in the source, so a person cannot be identified. A borrower with two loans appears as two profiles, so unique customers cannot be counted. The dimension describes the borrower at application.
- **Non-additive measures.** Interest rate, income, DTI and FICO are never summed. Portfolio interest rate is a weighted average: SUM(int_rate x loan_amnt) / SUM(loan_amnt).
- **loan_id** stays on the fact table as a degenerate dimension.
- **Snapshot data.** The source is a single snapshot, so slowly changing dimensions (Type 2) are not possible. In a live system, loan status history would be tracked as Type 2.
- **Role-playing date.** `last_pymnt_d` can join to the same `dim_date` as a second date key if needed.
- **Planned (week 4):** `dim_industry`, built by classifying free-text `emp_title` with an LLM.

## Default definition
| Status group | Source statuses | Outcome known? |
| --- | --- | --- |
| Paid | Fully Paid, Does not meet the credit policy. Status:Fully Paid | Yes |
| Defaulted | Charged Off, Default, Does not meet the credit policy. Status:Charged Off | Yes |
| Delinquent | Late (31-120 days), Late (16-30 days), In Grace Period | No, still open |
| Current | Current | No, still open |

- **Default rate** = Defaulted / (Paid + Defaulted), on closed loans only. Open loans are excluded so recent, still-running loans do not make the portfolio look safer (maturity bias).
- **Limitation:** closed-only rates are biased upwards for young loans, because loans that close early are mostly defaults or prepayments while on-time payers stay open. Comparisons across terms or years therefore use same-age vintage measures (defaults within N months / all loans issued), as in Q8 and the Day 11 term test.
- **Delinquency rate** = Delinquent / (Delinquent + Current), tracked separately as an early-warning metric.

## Data-quality findings (raw data, all years)
| Finding | Rows | Treatment |
| --- | --- | --- |
| Footer rows in source file ("Total amount funded in policy code ...") | 33 | Removed in staging; 2,260,668 valid loans remain |
| Duplicate loan IDs | 0 | None needed |
| dti missing | 0.08% | Kept; excluded from DTI analysis |
| emp_title missing | 7.39% | Kept; labelled "Unknown" |
| emp_length missing | 6.50% | Kept; labelled "Unknown" |
| annual_inc = 0 | 1,667 | Kept; flagged income_valid = false |
| annual_inc > $1,000,000 | 583 | Kept; flagged income_valid = false |
| dti < 0 | 2 | Kept; flagged dti_valid = false |
| dti > 100 (includes 135 rows at 999) | 2,561 | Kept; flagged dti_valid = false. To check: share that are joint applications |
| 3-digit zip prefixes recorded under more than one state (2014-2018) | 725 prefixes | Geography reported by state, not by zip |

Rule used: flag, don't delete. Every loan stays in portfolio totals; invalid values are left out only of the analysis that uses them.

## Staging check (Day 4)
- `stg_loans` = 2,029,952 rows, matching the 2014-2018 count in raw data. Every status mapped to a group; 0 failed type conversions.
- 2014-2018 status split: Paid 884,132, Current 878,311, Defaulted 233,261, Delinquent 34,248. 45% of loans are still open.
- Default rate on closed loans: 20.9%. Counting open loans as non-defaulted would show about 11.5%, almost half, which is why open loans are excluded.
- The two "Does not meet the credit policy" statuses do not occur in 2014-2018 loans.

## Key findings
1. **Grade predicts default steeply** (closed loans, 2014-2018): A 6.1% · B 13.9% · C 23.3% · D 32.0% · E 40.4% · F 48.1% · G 52.5%. More than half of closed grade G loans defaulted, roughly 9x grade A. B and C together hold 58% of all loans.
2. **The portfolio grew fast and loans got bigger.** Loans issued rose from 235,629 in 2014 to 495,242 in 2018 (+79% in 2015 alone). The average loan stayed near $15K until 2018, when it rose to $16,025. Most 2018 loans are still open, so their risk is not yet known.
3. **60-month loans default more, but less than closed-loan figures suggest.** On closed loans the rates are 33.9% vs 16.7% (2x), but closed-only rates are biased upwards for young loans (on-time payers are still open). Measured fairly - 2014-2015 loans, defaults within the first 36 months, divided by all loans issued - 60-month loans default at 22.5% vs 14.4%: 1.56x, Cramer's V 0.10. Their remaining 24 months of exposure is not yet observable in this data.

4. **Purpose: the riskiest segment is not the costliest.** Small business has the highest default rate (31.3%) but is only 1% of loans. Debt consolidation (22.1%) is 56.5% of loans and causes 62% of all defaults. Car loans are the safest sizeable purpose (15.9%). Purposes with fewer than 1,000 closed loans (renewable energy, wedding, educational) are not ranked.
5. **Geography adds only a few points.** Southern states lead (Mississippi 26.1%, Arkansas 25.6%, Alabama 24.8%), about 5 points above average. New York (23.3%, 8.2% of loans) has 20,913 defaults, close to the other nine top-10 states combined (24,878). State rates span ~4 points vs ~46 points across grades.
6. **The lender repriced risk from 2014 to 2018.** Grade A rates fell slightly (7.48% to 7.04%) while A volume nearly quadrupled; grades E-G rose about 5 points (G 25.87% to 30.81%) while F and G volume halved or more.
7. **Simple averages understate yield.** The loan-weighted interest rate was 0.29-0.42 points above the simple average in 2014-2017, because larger loans carried higher rates. The gap nearly vanished in 2018 (0.01).
8. **Default rate falls steadily with income**: 24.9% under $40K to 15.5% above $150K. Income matters more than state but far less than grade.

9. **Credit quality worsened from the 2014 to the 2016 vintage, then improved.** Comparing cohorts at the same age, the 12-month cumulative default rate rose from 5.3% (2014) to 6.9% (2016), then fell to 6.3% (2017), after the repricing in finding 6. Most defaults come early: the 2014 cohort had reached 12.0% by 24 months of a final ~17.5%. A plain by-year rate made 2018 look ten times safer (1.8%) only because 89% of its loans are still open. Default timing is approximated by the last payment date.
10. **Within each grade, small business stays the riskiest purpose** (rank 1 in grades A-D; 11.6% in grade A vs 6.1% for the grade). Credit card loans look safe overall (17.7%) but are above average inside grades C-E: they are concentrated in good grades (Simpson's paradox). In grades E-G, purpose barely matters.
11. **Exposure follows population.** The top 10 states hold 58.4% of all money lent; California alone 13.9%. New York combines high exposure (8.1%) with an above-average default rate.
12. **Monthly growth is noisy because of a quarterly pattern.** In 2014-2015 volume spiked in every quarter-start month (October 2014 +259% month on month), which points to how loans were recorded rather than demand. Annual growth is the reliable trend: 2018 vs 2017 +20.5%. 2018 grew year on year in every month.
13. **Recovery after default is about 10% for every grade, so loss is decided at approval.** Net loss as a share of closed funded amount runs from 3.3% (grade A) to 40.8% (grade G). Total net loss is about $2.38B; grade C is the largest in dollars ($710M).
14. **Stretched borrowers (DTI above 35) default at 30.9% vs 20.6%**, about 1.5x, but are only 4% of loans.
15. **Employment length barely matters (19.4%-21.7%), but a missing value does.** Borrowers who left it blank default at 27.8%, so blanks were kept as "Unknown" rather than dropped.
16. **First-payment defaults:** 2,092 defaulted borrowers never made a single payment, a segment worth a fraud or underwriting review.
17. **No borrower is below a FICO of about 660** (lowest midpoint 662), so even grade G borrowers are not deep subprime by score; their risk shows in DTI, income and missing details.

## Data-quality checks (fact_loan, Day 6)
| Check | Result |
| --- | --- |
| DQ1 Nulls in key fields | 0 in every core field. `is_default` NULL for 912,559 open loans (by design); 2,194 loans have no payment date (2,092 first-payment defaults, 102 open) |
| DQ2 Duplicate loan IDs | 0 (2,029,952 rows = 2,029,952 distinct IDs) |
| DQ3 Reconcile to raw | raw_loans 2014-2018 = fact_loan: 2,029,952 loans and $30,843,238,275, difference 0 |
| DQ4 Valid ranges | Rate 5.31%-30.99%, amount $1,000-$40,000, FICO 662-847; 0 out-of-range values. Flagged, not deleted: 4,274 DTI, 2,218 income |
| DQ5 Orphan keys | 0 for every dimension |

SQL files: `sql/day05_business_queries.sql` (Q1-Q7), `sql/day06_advanced_queries.sql` (Q8-Q15), `sql/day06_data_quality_checks.sql` (DQ1-DQ5).

18. **Hypothesis tests (Day 11):** with 1.1M closed loans every test is significant (p < 0.001), so effect sizes decide. Term: Cramer's V 0.18 on closed loans, 0.10 at equal age. Income: defaulters' median $60K vs $66K, rank-biserial r = -0.10 (a random defaulter earns less than a random non-defaulter about 55% of the time). Purpose: V = 0.06 across 11 purposes. These are unadjusted associations, not causes.

19. **Interest rate is priced almost entirely through grade.** A regression on borrower facts alone (term, income, DTI, FICO) explains 34% of rate variation, with FICO the strongest driver (+100 points = 5.75 points lower). Adding grade lifts R-squared to 0.92 and shrinks the other drivers towards zero. The remaining 8% (residual std 1.4 points) comes from sub-grade steps and the price grid changing by year. 2,024,538 loans; invalid income/DTI and the 582 special-rate loans excluded.

More findings to add as the analysis continues.

## Recommendations
To fill in week 4.
