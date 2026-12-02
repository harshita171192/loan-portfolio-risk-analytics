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
| Table | One row per | Approx. rows |
| --- | --- | --- |
| fact_loan | Loan issued 2014-2018, as at the end-2018 snapshot | ~2.03 million |
| dim_date | Calendar day (2014-2019, so last payment dates also fit) | 2,191 |
| dim_grade | Sub-grade (A1 to G5) | 35 |
| dim_borrower_profile | Distinct combination of borrower attributes at application | thousands |
| dim_purpose | Loan purpose | ~14 |
| dim_geography | 3-digit zip prefix within a state | ~900 |
| dim_loan_status | Source loan status value | ~9 |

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

Rule used: flag, don't delete. Every loan stays in portfolio totals; invalid values are left out only of the analysis that uses them.

## Key findings
To fill in week 4.

## Recommendations
To fill in week 4.
