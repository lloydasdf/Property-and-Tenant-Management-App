# Monthly Rent Monitoring by Coverage Month

## Problem
Current monthly revenue views group records by `payments.payment_date`, which reflects cash movement date, not the rent period being paid.

## Recommended approach (simple + scalable)

### 1) Add a coverage period to each payment
Instead of a free-text `Coverage` column, store normalized dates:

- `coverage_start_date` (`date`, nullable initially)
- `coverage_end_date` (`date`, nullable initially)

Why this is better than a string column:
- Queryable and index-friendly for month/year reports.
- Supports partial coverage and multi-month payments.
- Avoids parsing/format inconsistencies.

For strict monthly rent only, you can also expose a computed month key in the app (`YYYY-MM`) from `coverage_start_date`.

### 2) Keep `payment_date` for cash accounting
Use two report modes/pages:
- **Cash View**: grouped by `payment_date` (current monthly revenue behavior)
- **Coverage View**: grouped by `coverage_start_date` month (new monthly rent monitoring)

This keeps both accounting perspectives without overloading one field.

### 3) Handle mixed-purpose payments safely
If one payment can include rent + utility + penalties in one row, coverage logic becomes messy.

Best long-term model:
- Keep payment as header (`payments`)
- Add `payment_allocations` rows per invoice/charge with:
  - `amount`
  - `category`
  - `coverage_start_date`
  - `coverage_end_date`

If you want minimal change now, add coverage fields directly to `payments` first, then split later only if needed.

### 4) Query strategy for the new page
For "Rent Coverage Monthly" page:
- Filter category = rent
- Filter `coverage_start_date` within selected month
- Sum `amount_paid` (or allocated amount)

Use month boundaries (`>= first_day`, `< next_month_first_day`) as done in current page logic.

### 5) Migration path
1. Add nullable coverage date columns.
2. Update payment create/edit UI to require coverage dates for rent payments.
3. Backfill old rent records:
   - If invoice has due month, use that.
   - Else default `coverage_start_date = payment_date` and mark low confidence.
4. Add DB index:
   - `(coverage_start_date)`
   - optional composite `(invoice_id, coverage_start_date)`
5. Build the new page by reusing the current monthly revenue layout and swapping date basis/filter text.

## Validation rules
- `coverage_start_date <= coverage_end_date`
- For rent category, coverage fields required.
- For utilities/one-time fees, coverage fields optional.

## What to avoid
- Avoid a single text `Coverage` field (e.g., "Jan 2026") as source of truth.
- Avoid replacing `payment_date`; you need both dimensions (cash date vs covered month).

## Suggested first iteration (fast)
- Add two date columns on `payments`.
- Create a duplicate of monthly revenue page for coverage-mode rent view.
- Add a toggle later to combine both views in one page.
