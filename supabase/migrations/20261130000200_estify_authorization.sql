-- E4.2 authorization layer. No E4.3 transaction or financial operations live here.
begin;

-- RLS helpers always derive identity from the verified Supabase JWT. They return
-- authorization predicates only; no helper accepts a caller-supplied user ID.
create function private.current_org_role(p_organization_id uuid)
returns public.organization_role
language sql stable security definer
set search_path = ''
as $function$
  select m.role
  from public.organization_memberships m
  where m.organization_id = p_organization_id
    and m.user_id = auth.uid()
    and m.status = 'active'
  limit 1
$function$;

create function private.is_org_member(p_organization_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.organization_memberships m
    where m.organization_id = p_organization_id
      and m.user_id = auth.uid()
      and m.status = 'active'
  )
$function$;

create function private.is_org_owner_or_admin(p_organization_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select private.current_org_role(p_organization_id) in ('owner', 'admin')
$function$;

create function private.has_property_profile(
  p_organization_id uuid,
  p_property_id uuid,
  p_profiles public.staff_permission_profile[]
)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1
    from public.property_staff_assignments a
    join public.staff_profiles sp
      on sp.organization_id = a.organization_id and sp.membership_id = a.membership_id
    join public.organization_memberships m
      on m.organization_id = a.organization_id and m.id = a.membership_id
    where a.organization_id = p_organization_id
      and a.property_id = p_property_id
      and a.permission_profile = any (p_profiles)
      and a.starts_at <= now()
      and (a.ends_at is null or a.ends_at > now())
      and sp.employment_status = 'active'
      and m.role = 'staff'
      and m.status = 'active'
      and m.user_id = auth.uid()
  )
$function$;

create function private.has_lease_property_profile(
  p_organization_id uuid,
  p_lease_id uuid,
  p_profiles public.staff_permission_profile[]
)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.leases l
    join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
    where l.organization_id = p_organization_id and l.id = p_lease_id
      and private.has_property_profile(l.organization_id, u.property_id, p_profiles)
  )
$function$;

create function private.has_tenant_property_profile(
  p_organization_id uuid,
  p_tenant_id uuid,
  p_profiles public.staff_permission_profile[]
)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.lease_tenants lt
    join public.leases l on l.organization_id = lt.organization_id and l.id = lt.lease_id
    join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
    where lt.organization_id = p_organization_id and lt.tenant_id = p_tenant_id
      and private.has_property_profile(l.organization_id, u.property_id, p_profiles)
  )
$function$;

create function private.has_invoice_property_profile(
  p_organization_id uuid,
  p_invoice_id uuid,
  p_profiles public.staff_permission_profile[]
)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.invoices i
    where i.organization_id = p_organization_id and i.id = p_invoice_id
      and private.has_lease_property_profile(i.organization_id, i.lease_id, p_profiles)
  )
$function$;

create function private.has_maintenance_property_profile(
  p_organization_id uuid,
  p_request_id uuid,
  p_profiles public.staff_permission_profile[]
)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.maintenance_requests r
    where r.organization_id = p_organization_id and r.id = p_request_id
      and private.has_property_profile(r.organization_id, r.property_id, p_profiles)
  )
$function$;

create function private.is_linked_tenant(p_organization_id uuid, p_tenant_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.tenants t
    where t.organization_id = p_organization_id
      and t.id = p_tenant_id
      and t.auth_user_id = auth.uid()
  )
$function$;

create function private.tenant_has_property(p_organization_id uuid, p_property_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1
    from public.leases l
    join public.lease_tenants lt
      on lt.organization_id = l.organization_id and lt.lease_id = l.id
    join public.tenants t
      on t.organization_id = lt.organization_id and t.id = lt.tenant_id
    join public.units u
      on u.organization_id = l.organization_id and u.id = l.unit_id
    where l.organization_id = p_organization_id
      and u.property_id = p_property_id
      and t.auth_user_id = auth.uid()
  )
$function$;

create function private.tenant_has_lease(p_organization_id uuid, p_lease_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.lease_tenants lt
    join public.tenants t
      on t.organization_id = lt.organization_id and t.id = lt.tenant_id
    where lt.organization_id = p_organization_id
      and lt.lease_id = p_lease_id
      and t.auth_user_id = auth.uid()
  )
$function$;

create function private.tenant_has_invoice(p_organization_id uuid, p_invoice_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.invoices i
    where i.organization_id = p_organization_id and i.id = p_invoice_id
      and private.tenant_has_lease(i.organization_id, i.lease_id)
  )
$function$;

create function private.tenant_has_maintenance_request(p_organization_id uuid, p_request_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.maintenance_requests r
    where r.organization_id = p_organization_id and r.id = p_request_id
      and (
        exists (
          select 1 from public.tenants t
          where t.organization_id = r.organization_id
            and t.id = r.created_by_tenant_id
            and t.auth_user_id = auth.uid()
        )
        or exists (
          select 1 from public.leases l
          join public.lease_tenants lt
            on lt.organization_id = l.organization_id and lt.lease_id = l.id
          join public.tenants t
            on t.organization_id = lt.organization_id and t.id = lt.tenant_id
          where l.organization_id = r.organization_id
            and l.unit_id = r.unit_id
            and l.status = 'active'
            and l.start_date <= current_date
            and (l.end_date is null or current_date < l.end_date)
            and lt.occupancy_start_date <= current_date
            and (lt.occupancy_end_date is null or current_date < lt.occupancy_end_date)
            and t.auth_user_id = auth.uid()
        )
      )
  )
$function$;

-- A shared payment is visible to a tenant only when the entire settled amount
-- is allocated to invoices for that tenant. This avoids exposing another
-- tenant's allocations or an unallocated balance through the payment row.
create function private.tenant_can_read_payment(p_organization_id uuid, p_payment_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1
    from public.payments p
    where p.organization_id = p_organization_id and p.id = p_payment_id
      and p.lifecycle_state = 'succeeded'
      and coalesce((select sum(pa.amount_minor) from public.payment_allocations pa
        where pa.organization_id = p.organization_id and pa.payment_id = p.id), 0) = p.amount_minor
      and exists (
        select 1 from public.payment_allocations pa
        join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
        join public.lease_tenants lt on lt.organization_id = i.organization_id and lt.lease_id = i.lease_id
        join public.tenants t on t.organization_id = lt.organization_id and t.id = lt.tenant_id
        where pa.organization_id = p.organization_id and pa.payment_id = p.id and t.auth_user_id = auth.uid()
      )
      and not exists (
        select 1 from public.payment_allocations pa
        join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
        where pa.organization_id = p.organization_id and pa.payment_id = p.id
          and not private.tenant_has_lease(i.organization_id, i.lease_id)
      )
  )
$function$;

create function private.finance_can_read_payment(p_organization_id uuid, p_payment_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.payments p
    where p.organization_id = p_organization_id and p.id = p_payment_id
      and coalesce((select sum(pa.amount_minor) from public.payment_allocations pa
            where pa.organization_id = p.organization_id and pa.payment_id = p.id), 0) = p.amount_minor
      and exists (
            select 1 from public.payment_allocations pa
            join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
            where pa.organization_id = p.organization_id and pa.payment_id = p.id
              and private.has_lease_property_profile(i.organization_id, i.lease_id, array['finance']::public.staff_permission_profile[])
          )
      and not exists (
            select 1 from public.payment_allocations pa
            join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
            where pa.organization_id = p.organization_id and pa.payment_id = p.id
              and not private.has_lease_property_profile(i.organization_id, i.lease_id, array['finance']::public.staff_permission_profile[])
          )
  )
$function$;

create function private.finance_can_read_allocation(p_organization_id uuid, p_allocation_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.payment_allocations pa
    join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
    where pa.organization_id = p_organization_id and pa.id = p_allocation_id
      and private.has_lease_property_profile(i.organization_id, i.lease_id, array['finance']::public.staff_permission_profile[])
  )
$function$;

create function private.tenant_can_read_refund(p_organization_id uuid, p_refund_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.payment_refunds r
    where r.organization_id = p_organization_id and r.id = p_refund_id
      and r.unallocated_amount_minor = 0
      and exists (
        select 1 from public.refund_allocations ra
        join public.payment_allocations pa on pa.organization_id = ra.organization_id and pa.id = ra.payment_allocation_id
        join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
        where ra.organization_id = r.organization_id and ra.refund_id = r.id
          and private.tenant_has_lease(i.organization_id, i.lease_id)
      )
      and not exists (
        select 1 from public.refund_allocations ra
        join public.payment_allocations pa on pa.organization_id = ra.organization_id and pa.id = ra.payment_allocation_id
        join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
        where ra.organization_id = r.organization_id and ra.refund_id = r.id
          and not private.tenant_has_lease(i.organization_id, i.lease_id)
      )
  )
$function$;

create function private.finance_can_read_refund(p_organization_id uuid, p_refund_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.payment_refunds r
    where r.organization_id = p_organization_id and r.id = p_refund_id
      and private.finance_can_read_payment(r.organization_id, r.payment_id)
  )
$function$;

create function private.finance_can_read_event(p_organization_id uuid, p_event_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.financial_events e
    where e.organization_id = p_organization_id and e.id = p_event_id
      and (
        (e.invoice_id is not null and private.has_invoice_property_profile(e.organization_id, e.invoice_id, array['finance']::public.staff_permission_profile[]))
        or (e.payment_id is not null and private.finance_can_read_payment(e.organization_id, e.payment_id))
        or (e.payment_allocation_id is not null and private.finance_can_read_allocation(e.organization_id, e.payment_allocation_id))
        or (e.refund_id is not null and private.finance_can_read_refund(e.organization_id, e.refund_id))
      )
  )
$function$;

create function private.tenant_can_read_event(p_organization_id uuid, p_event_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1 from public.financial_events e
    where e.organization_id = p_organization_id and e.id = p_event_id
      and (
        (e.invoice_id is not null and private.tenant_has_invoice(e.organization_id, e.invoice_id))
        or (e.payment_id is not null and private.tenant_can_read_payment(e.organization_id, e.payment_id))
        or (e.payment_allocation_id is not null and exists (
          select 1 from public.payment_allocations pa join public.invoices i
            on i.organization_id = pa.organization_id and i.id = pa.invoice_id
          where pa.organization_id = e.organization_id and pa.id = e.payment_allocation_id
            and private.tenant_has_lease(i.organization_id, i.lease_id)
        ))
        or (e.refund_id is not null and private.tenant_can_read_refund(e.organization_id, e.refund_id))
      )
  )
$function$;

create function private.is_conversation_participant(p_organization_id uuid, p_conversation_id uuid)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.conversation_participants cp
    where cp.organization_id = p_organization_id
      and cp.conversation_id = p_conversation_id
      and cp.left_at is null
      and (
        exists (select 1 from public.organization_memberships m
          where m.organization_id = cp.organization_id and m.id = cp.membership_id
            and m.user_id = auth.uid() and m.status = 'active')
        or exists (select 1 from public.tenants t
          where t.organization_id = cp.organization_id and t.id = cp.tenant_id
            and t.auth_user_id = auth.uid())
      )
  )
$function$;

create function private.can_send_as_participant(
  p_organization_id uuid,
  p_conversation_id uuid,
  p_participant_id uuid
)
returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select auth.uid() is not null and exists (
    select 1 from public.conversation_participants cp
    where cp.organization_id = p_organization_id
      and cp.conversation_id = p_conversation_id
      and cp.id = p_participant_id
      and cp.left_at is null
      and (
        exists (select 1 from public.organization_memberships m
          where m.organization_id = cp.organization_id and m.id = cp.membership_id
            and m.user_id = auth.uid() and m.status = 'active')
        or exists (select 1 from public.tenants t
          where t.organization_id = cp.organization_id and t.id = cp.tenant_id
            and t.auth_user_id = auth.uid())
      )
  )
$function$;

-- PostgreSQL checks EXECUTE for the querying role even when a policy invokes a
-- function. Keep predicates private by evaluating them inside this owner-rights,
-- security-barrier view. Its rows are derived from auth.uid(), it takes no
-- caller-supplied identity, and private is not an exposed PostgREST schema.
create view private.authorization_scope
with (security_barrier = true, security_invoker = false) as
with active_memberships as (
  select m.organization_id, m.id, m.role
  from public.organization_memberships m
  where m.user_id = auth.uid() and m.status = 'active'
), linked_tenants as (
  select t.organization_id, t.id
  from public.tenants t where t.auth_user_id = auth.uid()
), staff_properties as (
  select a.organization_id, a.property_id, a.permission_profile
  from public.property_staff_assignments a
  join public.staff_profiles sp
    on sp.organization_id = a.organization_id and sp.membership_id = a.membership_id
  join active_memberships m
    on m.organization_id = a.organization_id and m.id = a.membership_id and m.role = 'staff'
  where sp.employment_status = 'active'
    and a.starts_at <= now() and (a.ends_at is null or a.ends_at > now())
), tenant_leases as (
  select distinct lt.organization_id, lt.lease_id
  from public.lease_tenants lt
  join linked_tenants t on t.organization_id = lt.organization_id and t.id = lt.tenant_id
), tenant_invoices as (
  select i.organization_id, i.id
  from public.invoices i
  join tenant_leases tl on tl.organization_id = i.organization_id and tl.lease_id = i.lease_id
), tenant_maintenance as (
  select r.organization_id, r.id
  from public.maintenance_requests r
  where exists (
    select 1 from linked_tenants t
    where t.organization_id = r.organization_id and t.id = r.created_by_tenant_id
  ) or exists (
    select 1
    from public.leases l
    join public.lease_tenants lt on lt.organization_id = l.organization_id and lt.lease_id = l.id
    join linked_tenants t on t.organization_id = lt.organization_id and t.id = lt.tenant_id
    where l.organization_id = r.organization_id and l.unit_id = r.unit_id
      and l.status = 'active' and l.start_date <= current_date
      and (l.end_date is null or current_date < l.end_date)
      and lt.occupancy_start_date <= current_date
      and (lt.occupancy_end_date is null or current_date < lt.occupancy_end_date)
  )
), tenant_payments as (
  select p.organization_id, p.id
  from public.payments p
  where p.lifecycle_state = 'succeeded'
    and coalesce((select sum(pa.amount_minor) from public.payment_allocations pa
      where pa.organization_id = p.organization_id and pa.payment_id = p.id), 0) = p.amount_minor
    and exists (
      select 1 from public.payment_allocations pa
      join tenant_invoices ti on ti.organization_id = pa.organization_id and ti.id = pa.invoice_id
      where pa.organization_id = p.organization_id and pa.payment_id = p.id
    )
    and not exists (
      select 1 from public.payment_allocations pa
      where pa.organization_id = p.organization_id and pa.payment_id = p.id
        and not exists (
          select 1 from public.invoices i
          join tenant_leases tl on tl.organization_id = i.organization_id and tl.lease_id = i.lease_id
          where i.organization_id = pa.organization_id and i.id = pa.invoice_id
        )
    )
), finance_payments as (
  select p.organization_id, p.id
  from public.payments p
  where coalesce((select sum(pa.amount_minor) from public.payment_allocations pa
      where pa.organization_id = p.organization_id and pa.payment_id = p.id), 0) = p.amount_minor
    and exists (
      select 1 from public.payment_allocations pa
      join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
      join public.leases l on l.organization_id = i.organization_id and l.id = i.lease_id
      join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
      join staff_properties sp on sp.organization_id = u.organization_id and sp.property_id = u.property_id
        and sp.permission_profile = 'finance'
      where pa.organization_id = p.organization_id and pa.payment_id = p.id
    )
    and not exists (
      select 1 from public.payment_allocations pa
      where pa.organization_id = p.organization_id and pa.payment_id = p.id
        and not exists (
          select 1 from public.invoices i
          join public.leases l on l.organization_id = i.organization_id and l.id = i.lease_id
          join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
          join staff_properties sp on sp.organization_id = u.organization_id and sp.property_id = u.property_id
            and sp.permission_profile = 'finance'
          where i.organization_id = pa.organization_id and i.id = pa.invoice_id
        )
    )
), finance_allocations as (
  select pa.organization_id, pa.id
  from public.payment_allocations pa
  join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
  join public.leases l on l.organization_id = i.organization_id and l.id = i.lease_id
  join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
  join staff_properties sp on sp.organization_id = u.organization_id and sp.property_id = u.property_id
    and sp.permission_profile = 'finance'
), tenant_refunds as (
  select r.organization_id, r.id
  from public.payment_refunds r
  where r.unallocated_amount_minor = 0
    and exists (
      select 1 from public.refund_allocations ra
      join public.payment_allocations pa on pa.organization_id = ra.organization_id and pa.id = ra.payment_allocation_id
      join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
      join tenant_leases tl on tl.organization_id = i.organization_id and tl.lease_id = i.lease_id
      where ra.organization_id = r.organization_id and ra.refund_id = r.id
    )
    and not exists (
      select 1 from public.refund_allocations ra
      join public.payment_allocations pa on pa.organization_id = ra.organization_id and pa.id = ra.payment_allocation_id
      join public.invoices i on i.organization_id = pa.organization_id and i.id = pa.invoice_id
      where ra.organization_id = r.organization_id and ra.refund_id = r.id
        and not exists (select 1 from tenant_leases tl
          where tl.organization_id = i.organization_id and tl.lease_id = i.lease_id)
    )
), finance_refunds as (
  select r.organization_id, r.id
  from public.payment_refunds r
  join finance_payments fp on fp.organization_id = r.organization_id and fp.id = r.payment_id
), finance_events as (
  select e.organization_id, e.id
  from public.financial_events e
  where (e.invoice_id is not null and exists (
      select 1 from public.invoices i
      join public.leases l on l.organization_id = i.organization_id and l.id = i.lease_id
      join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
      join staff_properties sp on sp.organization_id = u.organization_id and sp.property_id = u.property_id
        and sp.permission_profile = 'finance'
      where i.organization_id = e.organization_id and i.id = e.invoice_id
    ))
    or (e.payment_id is not null and exists (select 1 from finance_payments fp
      where fp.organization_id = e.organization_id and fp.id = e.payment_id))
    or (e.payment_allocation_id is not null and exists (select 1 from finance_allocations fa
      where fa.organization_id = e.organization_id and fa.id = e.payment_allocation_id))
    or (e.refund_id is not null and exists (select 1 from finance_refunds fr
      where fr.organization_id = e.organization_id and fr.id = e.refund_id))
), tenant_events as (
  select e.organization_id, e.id
  from public.financial_events e
  where (e.invoice_id is not null and exists (select 1 from tenant_invoices ti
      where ti.organization_id = e.organization_id and ti.id = e.invoice_id))
    or (e.payment_id is not null and exists (select 1 from tenant_payments tp
      where tp.organization_id = e.organization_id and tp.id = e.payment_id))
    or (e.payment_allocation_id is not null and exists (
      select 1 from public.payment_allocations pa
      join tenant_invoices ti on ti.organization_id = pa.organization_id and ti.id = pa.invoice_id
      where pa.organization_id = e.organization_id and pa.id = e.payment_allocation_id
    ))
    or (e.refund_id is not null and exists (select 1 from tenant_refunds tr
      where tr.organization_id = e.organization_id and tr.id = e.refund_id))
), active_participants as (
  select cp.organization_id, cp.conversation_id, cp.id
  from public.conversation_participants cp
  where cp.left_at is null and (
    exists (select 1 from active_memberships m
      where m.organization_id = cp.organization_id and m.id = cp.membership_id)
    or exists (select 1 from linked_tenants t
      where t.organization_id = cp.organization_id and t.id = cp.tenant_id)
  )
)
select 'org_member'::text as scope, m.organization_id, m.organization_id as resource_id,
       null::uuid as secondary_id, null::public.staff_permission_profile as profile
from active_memberships m
union all
select 'org_admin', m.organization_id, m.organization_id, null::uuid, null::public.staff_permission_profile
from active_memberships m where m.role in ('owner','admin')
union all
select 'property_profile', sp.organization_id, sp.property_id, null::uuid, sp.permission_profile
from staff_properties sp
union all
select 'lease_profile', l.organization_id, l.id, null::uuid, sp.permission_profile
from public.leases l
join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
join staff_properties sp on sp.organization_id = u.organization_id and sp.property_id = u.property_id
union all
select 'tenant_profile', lt.organization_id, lt.tenant_id, null::uuid, sp.permission_profile
from public.lease_tenants lt
join public.leases l on l.organization_id = lt.organization_id and l.id = lt.lease_id
join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
join staff_properties sp on sp.organization_id = u.organization_id and sp.property_id = u.property_id
union all
select 'invoice_profile', i.organization_id, i.id, null::uuid, sp.permission_profile
from public.invoices i
join public.leases l on l.organization_id = i.organization_id and l.id = i.lease_id
join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
join staff_properties sp on sp.organization_id = u.organization_id and sp.property_id = u.property_id
union all
select 'maintenance_profile', r.organization_id, r.id, null::uuid, sp.permission_profile
from public.maintenance_requests r
join staff_properties sp on sp.organization_id = r.organization_id and sp.property_id = r.property_id
union all
select 'tenant_identity', t.organization_id, t.id, null::uuid, null::public.staff_permission_profile
from linked_tenants t
union all
select 'tenant_property', u.organization_id, u.property_id, null::uuid, null::public.staff_permission_profile
from tenant_leases tl
join public.leases l on l.organization_id = tl.organization_id and l.id = tl.lease_id
join public.units u on u.organization_id = l.organization_id and u.id = l.unit_id
union all
select 'tenant_lease', tl.organization_id, tl.lease_id, null::uuid, null::public.staff_permission_profile
from tenant_leases tl
union all
select 'tenant_invoice', ti.organization_id, ti.id, null::uuid, null::public.staff_permission_profile
from tenant_invoices ti
union all
select 'tenant_maintenance', tm.organization_id, tm.id, null::uuid, null::public.staff_permission_profile
from tenant_maintenance tm
union all
select 'tenant_payment', tp.organization_id, tp.id, null::uuid, null::public.staff_permission_profile
from tenant_payments tp
union all
select 'finance_payment', fp.organization_id, fp.id, null::uuid, null::public.staff_permission_profile
from finance_payments fp
union all
select 'finance_allocation', fa.organization_id, fa.id, null::uuid, null::public.staff_permission_profile
from finance_allocations fa
union all
select 'tenant_refund', tr.organization_id, tr.id, null::uuid, null::public.staff_permission_profile
from tenant_refunds tr
union all
select 'finance_refund', fr.organization_id, fr.id, null::uuid, null::public.staff_permission_profile
from finance_refunds fr
union all
select 'finance_event', fe.organization_id, fe.id, null::uuid, null::public.staff_permission_profile
from finance_events fe
union all
select 'tenant_event', te.organization_id, te.id, null::uuid, null::public.staff_permission_profile
from tenant_events te
union all
select 'conversation', ap.organization_id, ap.conversation_id, null::uuid, null::public.staff_permission_profile
from active_participants ap
union all
select 'message_sender', ap.organization_id, ap.conversation_id, ap.id, null::public.staff_permission_profile
from active_participants ap;

-- Policies query only this scoped view. No client role can execute a private
-- authorization helper as an RPC or direct SQL function call.
revoke all on all functions in schema private from public, anon, authenticated, service_role;
grant usage on schema private to authenticated;
grant select on private.authorization_scope to authenticated;

-- Only enum types actually used in authenticated-visible table columns/helper
-- signatures receive USAGE. anon and service_role remain unchanged.
grant usage on type
  public.organization_role, public.membership_status, public.staff_employment_status,
  public.staff_permission_profile, public.property_type, public.tenant_status,
  public.invitation_status, public.organization_invitation_purpose, public.lease_status,
  public.lease_tenant_role, public.invoice_schedule_status, public.invoice_lifecycle,
  public.payment_lifecycle, public.payment_method, public.refund_lifecycle,
  public.maintenance_status, public.maintenance_priority
to authenticated;

-- Client reads are granted table-by-table. Invitation digests and tenant Auth
-- linkage identifiers are deliberately omitted from column privileges.
grant select on table
  public.profiles, public.organizations, public.organization_memberships,
  public.membership_events, public.properties, public.units, public.staff_profiles,
  public.property_staff_assignments, public.lease_tenants, public.lease_events,
  public.leases, public.recurring_invoice_schedules, public.invoices,
  public.payments, public.payment_allocations, public.payment_refunds,
  public.refund_allocations, public.financial_events, public.payment_provider_events,
  public.maintenance_requests, public.maintenance_events, public.conversations,
  public.conversation_participants, public.messages, public.audit_events
to authenticated;

grant select (id, organization_id, full_name, phone, status, created_at, updated_at, archived_at, anonymized_at)
  on public.tenants to authenticated;
grant select (id, organization_id, target_email, target_role, purpose, status, expires_at, redeemed_at, created_at, updated_at)
  on public.organization_invitations to authenticated;
grant select (id, organization_id, tenant_id, property_id, target_email, status, expires_at, redeemed_at, created_at, updated_at)
  on public.tenant_invitations to authenticated;

-- Scoped non-transactional profile/property/unit/tenant edits. Identity, role,
-- membership, lease, invoice and financial ledger columns remain unwriteable.
grant update (display_name, avatar_url) on public.profiles to authenticated;
grant update (name) on public.organizations to authenticated;
grant insert (organization_id, name, address, image_url, property_type),
      update (name, address, image_url, property_type, archived_at)
  on public.properties to authenticated;
grant insert (organization_id, property_id, unit_code, description),
      update (unit_code, description, archived_at)
  on public.units to authenticated;
grant insert (organization_id, full_name, normalized_email, phone, status),
      update (full_name, phone)
  on public.tenants to authenticated;
grant insert (organization_id, conversation_id, sender_participant_id, body, idempotency_key)
  on public.messages to authenticated;

-- Organizations and organization memberships.
create policy organizations_member_select on public.organizations
  for select to authenticated using (exists (
    select 1 from private.authorization_scope s
    where s.scope = 'org_member' and s.organization_id = organizations.id
  ));
create policy organizations_admin_update on public.organizations
  for update to authenticated using (exists (
    select 1 from private.authorization_scope s
    where s.scope = 'org_admin' and s.organization_id = organizations.id
  ))
  with check (exists (
    select 1 from private.authorization_scope s
    where s.scope = 'org_admin' and s.organization_id = organizations.id
  ));

create policy profiles_self_select on public.profiles
  for select to authenticated using (id = (select auth.uid()));
create policy profiles_self_update on public.profiles
  for update to authenticated using (id = (select auth.uid()))
  with check (id = (select auth.uid()));

create policy memberships_self_or_admin_select on public.organization_memberships
  for select to authenticated using (
    user_id = (select auth.uid()) or exists (
      select 1 from private.authorization_scope s
      where s.scope = 'org_admin' and s.organization_id = organization_memberships.organization_id
    )
  );
create policy membership_events_self_or_admin_select on public.membership_events
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s
      where s.scope = 'org_admin' and s.organization_id = membership_events.organization_id)
    or exists (select 1 from public.organization_memberships m
      where m.organization_id = membership_events.organization_id
        and m.id = membership_events.membership_id and m.user_id = (select auth.uid()))
  );

-- Property and unit access is organization-wide for owners/admins and limited
-- to active assigned properties for staff profiles.
create policy properties_member_staff_select on public.properties
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = properties.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = properties.organization_id and s.resource_id = properties.id
      and s.profile in ('property_manager','maintenance','leasing','finance','read_only'))
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_property'
      and s.organization_id = properties.organization_id and s.resource_id = properties.id)
  );
create policy properties_owner_admin_insert on public.properties
  for insert to authenticated with check (exists (select 1 from private.authorization_scope s
    where s.scope = 'org_admin' and s.organization_id = properties.organization_id));
create policy properties_owner_admin_or_manager_update on public.properties
  for update to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = properties.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = properties.organization_id and s.resource_id = properties.id and s.profile = 'property_manager')
  ) with check (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = properties.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = properties.organization_id and s.resource_id = properties.id and s.profile = 'property_manager')
  );

create policy units_member_staff_select on public.units
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = units.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = units.organization_id and s.resource_id = units.property_id
      and s.profile in ('property_manager','maintenance','leasing','finance','read_only'))
    or exists (select 1 from public.leases l
      where l.organization_id = units.organization_id and l.unit_id = units.id
        and exists (select 1 from private.authorization_scope s where s.scope = 'tenant_lease'
          and s.organization_id = l.organization_id and s.resource_id = l.id))
  );
create policy units_owner_admin_or_manager_insert on public.units
  for insert to authenticated with check (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = units.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = units.organization_id and s.resource_id = units.property_id and s.profile = 'property_manager')
  );
create policy units_owner_admin_or_manager_update on public.units
  for update to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = units.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = units.organization_id and s.resource_id = units.property_id and s.profile = 'property_manager')
  ) with check (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = units.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = units.organization_id and s.resource_id = units.property_id and s.profile = 'property_manager')
  );

create policy staff_profiles_self_admin_select on public.staff_profiles
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = staff_profiles.organization_id)
    or exists (select 1 from public.organization_memberships m
      where m.organization_id = staff_profiles.organization_id
        and m.id = staff_profiles.membership_id and m.user_id = (select auth.uid()))
  );
create policy staff_assignments_self_admin_select on public.property_staff_assignments
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = property_staff_assignments.organization_id)
    or exists (select 1 from public.organization_memberships m
      where m.organization_id = property_staff_assignments.organization_id
        and m.id = property_staff_assignments.membership_id and m.user_id = (select auth.uid()))
  );

-- Tenant identity is the exact Auth-linked tenant row. A tenant does not receive
-- organization metadata access merely by having a tenant record. Tenant property
-- context follows an explicit lease/property relationship.
create policy tenants_owner_admin_staff_or_self_select on public.tenants
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = tenants.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_identity'
      and s.organization_id = tenants.organization_id and s.resource_id = tenants.id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_profile'
      and s.organization_id = tenants.organization_id and s.resource_id = tenants.id
      and s.profile in ('property_manager','leasing','finance','read_only'))
  );
create policy tenants_owner_admin_insert on public.tenants
  for insert to authenticated with check (exists (select 1 from private.authorization_scope s
    where s.scope = 'org_admin' and s.organization_id = tenants.organization_id));
create policy tenants_owner_admin_staff_or_self_update on public.tenants
  for update to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = tenants.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_identity'
      and s.organization_id = tenants.organization_id and s.resource_id = tenants.id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_profile'
      and s.organization_id = tenants.organization_id and s.resource_id = tenants.id
      and s.profile in ('property_manager','leasing'))
  ) with check (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = tenants.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_identity'
      and s.organization_id = tenants.organization_id and s.resource_id = tenants.id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_profile'
      and s.organization_id = tenants.organization_id and s.resource_id = tenants.id
      and s.profile in ('property_manager','leasing'))
  );

create policy organization_invitations_owner_admin_select on public.organization_invitations
  for select to authenticated using (exists (select 1 from private.authorization_scope s
    where s.scope = 'org_admin' and s.organization_id = organization_invitations.organization_id));
create policy tenant_invitations_owner_admin_leasing_select on public.tenant_invitations
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = tenant_invitations.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = tenant_invitations.organization_id and s.resource_id = tenant_invitations.property_id and s.profile = 'leasing')
  );

-- Lease and invoice domain rows are readable by the assigned operational or
-- finance staff profiles and by tenants joined through lease_tenants.
create policy leases_owner_admin_staff_or_tenant_select on public.leases
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = leases.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'lease_profile'
      and s.organization_id = leases.organization_id and s.resource_id = leases.id
      and s.profile in ('property_manager','leasing','finance','read_only'))
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_lease'
      and s.organization_id = leases.organization_id and s.resource_id = leases.id)
  );
create policy lease_tenants_owner_admin_staff_or_tenant_select on public.lease_tenants
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = lease_tenants.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'lease_profile'
      and s.organization_id = lease_tenants.organization_id and s.resource_id = lease_tenants.lease_id
      and s.profile in ('property_manager','leasing','finance','read_only'))
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_lease'
      and s.organization_id = lease_tenants.organization_id and s.resource_id = lease_tenants.lease_id)
  );
create policy lease_events_owner_admin_staff_or_tenant_select on public.lease_events
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = lease_events.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'lease_profile'
      and s.organization_id = lease_events.organization_id and s.resource_id = lease_events.lease_id
      and s.profile in ('property_manager','leasing'))
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_lease'
      and s.organization_id = lease_events.organization_id and s.resource_id = lease_events.lease_id)
  );
create policy schedules_owner_admin_leasing_select on public.recurring_invoice_schedules
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = recurring_invoice_schedules.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'lease_profile'
      and s.organization_id = recurring_invoice_schedules.organization_id and s.resource_id = recurring_invoice_schedules.lease_id and s.profile = 'leasing')
  );
create policy invoices_owner_admin_staff_or_tenant_select on public.invoices
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = invoices.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'lease_profile'
      and s.organization_id = invoices.organization_id and s.resource_id = invoices.lease_id
      and s.profile in ('property_manager','leasing','finance','read_only'))
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_lease'
      and s.organization_id = invoices.organization_id and s.resource_id = invoices.lease_id)
  );

-- Financial reads are row-scoped. Shared payments are withheld from a tenant
-- unless all of the payment is allocated to that tenant; write paths remain
-- closed until E4.3.
create policy payments_owner_admin_finance_or_tenant_select on public.payments
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = payments.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'finance_payment'
      and s.organization_id = payments.organization_id and s.resource_id = payments.id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_payment'
      and s.organization_id = payments.organization_id and s.resource_id = payments.id)
  );
create policy allocations_owner_admin_finance_or_tenant_select on public.payment_allocations
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = payment_allocations.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'finance_allocation'
      and s.organization_id = payment_allocations.organization_id and s.resource_id = payment_allocations.id)
    or (
      exists (select 1 from private.authorization_scope ti where ti.scope = 'tenant_invoice'
        and ti.organization_id = payment_allocations.organization_id and ti.resource_id = payment_allocations.invoice_id)
      and exists (select 1 from private.authorization_scope tp where tp.scope = 'tenant_payment'
        and tp.organization_id = payment_allocations.organization_id and tp.resource_id = payment_allocations.payment_id)
    )
  );
create policy refunds_owner_admin_finance_or_tenant_select on public.payment_refunds
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = payment_refunds.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'finance_refund'
      and s.organization_id = payment_refunds.organization_id and s.resource_id = payment_refunds.id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_refund'
      and s.organization_id = payment_refunds.organization_id and s.resource_id = payment_refunds.id)
  );
create policy refund_allocations_owner_admin_finance_or_tenant_select on public.refund_allocations
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = refund_allocations.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'finance_refund'
      and s.organization_id = refund_allocations.organization_id and s.resource_id = refund_allocations.refund_id)
    or (
      exists (select 1 from private.authorization_scope tr where tr.scope = 'tenant_refund'
        and tr.organization_id = refund_allocations.organization_id and tr.resource_id = refund_allocations.refund_id)
      and exists (
        select 1 from public.payment_allocations pa
        join private.authorization_scope ti on ti.scope = 'tenant_invoice'
          and ti.organization_id = pa.organization_id and ti.resource_id = pa.invoice_id
        where pa.organization_id = refund_allocations.organization_id
          and pa.id = refund_allocations.payment_allocation_id
      )
    )
  );
create policy financial_events_owner_admin_finance_or_tenant_select on public.financial_events
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = financial_events.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'finance_event'
      and s.organization_id = financial_events.organization_id and s.resource_id = financial_events.id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_event'
      and s.organization_id = financial_events.organization_id and s.resource_id = financial_events.id)
  );
create policy provider_events_owner_admin_finance_select on public.payment_provider_events
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = payment_provider_events.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'finance_payment'
      and s.organization_id = payment_provider_events.organization_id and s.resource_id = payment_provider_events.payment_id)
  );

-- Maintenance work is visible to owners/admins, assigned property managers and
-- maintenance staff, plus tenants linked to the request/leased unit. Read-only
-- staff use a minimized summary view rather than the full request table.
create policy maintenance_requests_owner_admin_staff_or_tenant_select on public.maintenance_requests
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = maintenance_requests.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'property_profile'
      and s.organization_id = maintenance_requests.organization_id and s.resource_id = maintenance_requests.property_id
      and s.profile in ('property_manager','maintenance'))
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_maintenance'
      and s.organization_id = maintenance_requests.organization_id and s.resource_id = maintenance_requests.id)
  );
create policy maintenance_events_owner_admin_staff_or_tenant_select on public.maintenance_events
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s where s.scope = 'org_admin' and s.organization_id = maintenance_events.organization_id)
    or exists (select 1 from private.authorization_scope s where s.scope = 'maintenance_profile'
      and s.organization_id = maintenance_events.organization_id and s.resource_id = maintenance_events.request_id
      and s.profile in ('property_manager','maintenance'))
    or exists (select 1 from private.authorization_scope s where s.scope = 'tenant_maintenance'
      and s.organization_id = maintenance_events.organization_id and s.resource_id = maintenance_events.request_id)
  );

create view public.maintenance_status_summaries with (security_barrier = true) as
select r.id, r.organization_id, r.property_id, r.unit_id, r.status, r.priority, r.created_at, r.updated_at
from public.maintenance_requests r
where exists (
  select 1 from private.authorization_scope s
  where s.scope = 'property_profile' and s.organization_id = r.organization_id
    and s.resource_id = r.property_id and s.profile = 'read_only'
);
grant select on public.maintenance_status_summaries to authenticated;

-- Maintenance staff need enough tenant contact information to coordinate an
-- assigned work order, without permission to enumerate the tenant directory.
create view public.maintenance_request_contacts with (security_barrier = true) as
select r.id as request_id, r.organization_id, r.property_id, t.full_name, t.phone
from public.maintenance_requests r
join public.tenants t
  on t.organization_id = r.organization_id and t.id = r.created_by_tenant_id
where exists (
  select 1 from private.authorization_scope s
  where s.scope = 'property_profile' and s.organization_id = r.organization_id
    and s.resource_id = r.property_id and s.profile in ('property_manager','maintenance')
);
grant select on public.maintenance_request_contacts to authenticated;

-- Conversation visibility follows an active participant row, not organization
-- membership alone. Message INSERT verifies the sender participant belongs to
-- the current Auth user and the exact conversation.
create policy conversations_participant_select on public.conversations
  for select to authenticated using (exists (select 1 from private.authorization_scope s
    where s.scope = 'conversation' and s.organization_id = conversations.organization_id and s.resource_id = conversations.id));
create policy participants_conversation_select on public.conversation_participants
  for select to authenticated using (exists (select 1 from private.authorization_scope s
    where s.scope = 'conversation' and s.organization_id = conversation_participants.organization_id and s.resource_id = conversation_participants.conversation_id));
create policy messages_participant_select on public.messages
  for select to authenticated using (exists (select 1 from private.authorization_scope s
    where s.scope = 'conversation' and s.organization_id = messages.organization_id and s.resource_id = messages.conversation_id));
create policy messages_insert_as_current_participant on public.messages
  for insert to authenticated with check (
    exists (select 1 from private.authorization_scope s where s.scope = 'message_sender'
      and s.organization_id = messages.organization_id and s.resource_id = messages.conversation_id
      and s.secondary_id = messages.sender_participant_id)
  );

create policy audit_events_owner_admin_select on public.audit_events
  for select to authenticated using (exists (select 1 from private.authorization_scope s
    where s.scope = 'org_admin' and s.organization_id = audit_events.organization_id));

commit;
