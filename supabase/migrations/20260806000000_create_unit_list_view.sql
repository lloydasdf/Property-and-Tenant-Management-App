create or replace view public.unit_list
with (security_invoker = true)
as
select
  u.id,
  u.building,
  u.unit_number,
  u.current_rent_amount,
  active_lease.tenant_id,
  t.name as tenant_name,
  active_lease.rent_amount as lease_rent_amount
from public.units as u
left join lateral (
  select l.tenant_id, l.rent_amount
  from public.leases as l
  where l.unit_id = u.id
    and l.status = 'Active'
  order by l.start_date desc, l.created_at desc, l.id desc
  limit 1
) as active_lease on true
left join public.tenants as t on t.id = active_lease.tenant_id
where u.is_demolished is not true;

grant select on public.unit_list to anon, authenticated, service_role;
