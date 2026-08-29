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

create or replace view public.tenant_details
with (security_invoker = true)
as
select
  t.id,
  t.name,
  t.phone,
  t.email,
  t.contact_person,
  t.emergency_contact_name,
  t.emergency_contact_number,
  t.emergency_contact_relationship,
  coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', u.id,
          'building', u.building,
          'unit_number', u.unit_number,
          'rent_amount', u.lease_rent_amount
        )
        order by u.building, u.unit_number
      )
      from public.unit_list as u
      where u.tenant_id = t.id
    ),
    '[]'::jsonb
  ) as units,
  coalesce(
    (
      select jsonb_agg(
        jsonb_build_object(
          'id', c.id,
          'tenant_id', c.tenant_id,
          'lease_id', c.lease_id,
          'name', c.name,
          'position', c."position",
          'email', c.email,
          'phone_number', c.phone_number,
          'notes', c.notes,
          'is_primary', c.is_primary,
          'created_at', c.created_at
        )
        order by c.is_primary desc, c.name
      )
      from public.contact_persons as c
      where c.tenant_id = t.id
    ),
    '[]'::jsonb
  ) as contact_persons,
  t.active
from public.tenants as t;
