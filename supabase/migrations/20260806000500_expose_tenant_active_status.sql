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
