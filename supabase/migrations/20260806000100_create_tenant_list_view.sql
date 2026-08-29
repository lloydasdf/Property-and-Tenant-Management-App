create or replace view public.tenant_list
with (security_invoker = true)
as
select
  t.id,
  t.name,
  t.phone,
  t.email,
  t.active,
  coalesce(
    jsonb_agg(
      jsonb_build_object(
        'id', u.id,
        'building', u.building,
        'unit_number', u.unit_number,
        'rent_amount', u.lease_rent_amount
      )
      order by u.building, u.unit_number
    ) filter (where u.id is not null),
    '[]'::jsonb
  ) as units
from public.tenants as t
left join public.unit_list as u on u.tenant_id = t.id
group by t.id, t.name, t.phone, t.email, t.active;

grant select on public.tenant_list to anon, authenticated, service_role;
