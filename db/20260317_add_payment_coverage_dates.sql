-- 1) Schema updates: nullable coverage dates on payments
alter table public.payments
  add column if not exists coverage_start_date date null,
  add column if not exists coverage_end_date date null;

-- 2) Data quality guardrails
alter table public.payments
  drop constraint if exists payments_coverage_date_order_chk;

alter table public.payments
  add constraint payments_coverage_date_order_chk
  check (
    coverage_start_date is null
    or coverage_end_date is null
    or coverage_start_date <= coverage_end_date
  );

-- 3) Backfill old rent records
-- Rule:
--   - If linked invoice exists and appears to be rent (or category is null), use invoice due month
--   - Else fallback to payment_date
update public.payments p
set
  coverage_start_date = coalesce(
    date_trunc('month', i.due_date)::date,
    p.payment_date
  ),
  coverage_end_date = coalesce(
    (date_trunc('month', i.due_date) + interval '1 month - 1 day')::date,
    p.payment_date
  )
from public.invoices i
where p.invoice_id = i.id
  and p.coverage_start_date is null
  and p.coverage_end_date is null
  and (
    i.category is null
    or lower(trim(i.category)) not in ('utilities', 'water', 'electricity')
  );

update public.payments p
set
  coverage_start_date = p.payment_date,
  coverage_end_date = p.payment_date
where p.coverage_start_date is null
  and p.coverage_end_date is null
  and p.invoice_id is null;

-- 4) Indexes for coverage-month reporting
create index if not exists idx_payments_coverage_start_date
  on public.payments using btree (coverage_start_date);

create index if not exists idx_payments_invoice_coverage_start_date
  on public.payments using btree (invoice_id, coverage_start_date);
