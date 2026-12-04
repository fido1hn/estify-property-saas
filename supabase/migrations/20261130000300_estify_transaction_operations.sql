-- E4.3.1 transactional organization, invitation, membership, and lease operations.
-- All client mutations for these workflow records go through these narrow RPCs.
begin;

-- These tables remain readable under E4.2 RLS, but cannot be mutated directly.
revoke insert, update, delete, truncate, references, trigger on table
  public.organization_memberships,
  public.membership_events,
  public.organization_invitations,
  public.tenant_invitations,
  public.leases,
  public.lease_tenants,
  public.lease_events
from anon, authenticated, service_role;

-- Replace E4.1's staff-role discriminator with a same-organization reference.
-- Historical profiles/assignments remain attached after promotion; triggers
-- below permit only active profiles/assignments for current active staff.
alter table public.staff_profiles
  drop constraint staff_profiles_staff_membership_fkey,
  drop constraint staff_profiles_membership_role_check,
  drop column membership_role;
alter table public.staff_profiles
  add constraint staff_profiles_membership_fkey
  foreign key (organization_id, membership_id)
  references public.organization_memberships(organization_id, id) on delete restrict;
comment on table public.staff_profiles is
  'Historical staff profile per organization membership. Active profiles require an active staff membership; inactive history may remain after role changes.';

-- A nullable end time represents both open-ended and future scheduled access,
-- so it cannot represent cancellation. Keep that history and mark cancellation
-- explicitly; cancelled assignments are terminal and never regain access.
alter table public.property_staff_assignments
  add column cancelled_at timestamptz,
  add constraint property_staff_assignments_cancelled_at_ck
    check (cancelled_at is null or cancelled_at >= created_at);
drop index public.property_staff_assignments_active_profile_uq;
create unique index property_staff_assignments_active_profile_uq
  on public.property_staff_assignments (organization_id, property_id, membership_id)
  where (ends_at is null and cancelled_at is null);

-- A guarantor may be linked to a lease but is never an occupying primary.
alter table public.lease_tenants
  add constraint lease_tenants_guarantor_not_primary_ck
  check (tenant_role <> 'guarantor' or not is_primary);

-- E4.2 helper redefinition is forward-only: cancelled grants are denied by
-- direct property-profile policy predicates as well as by authorization_scope.
create or replace function private.has_property_profile(
  p_organization_id uuid,
  p_property_id uuid,
  p_profiles public.staff_permission_profile[]
)
returns boolean
language sql
stable
security definer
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
      and a.cancelled_at is null
      and a.starts_at <= now()
      and (a.ends_at is null or a.ends_at > now())
      and sp.employment_status = 'active'
      and m.role = 'staff'
      and m.status = 'active'
      and m.user_id = auth.uid()
  )
$function$;

-- Staff can invite only tenants with a trusted lease-to-property association.
-- The helper takes the persisted membership ID rather than auth.uid(), because
-- redemption runs as the invited tenant while validating the original creator.
create function private.staff_can_manage_tenant_invitation(
  p_organization_id uuid,
  p_membership_id uuid,
  p_tenant_id uuid,
  p_property_id uuid
)
returns boolean
language sql
stable
security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.organization_memberships m
    join public.staff_profiles sp
      on sp.organization_id = m.organization_id and sp.membership_id = m.id
    join public.property_staff_assignments a
      on a.organization_id = m.organization_id and a.membership_id = m.id
    join public.properties p
      on p.organization_id = a.organization_id and p.id = a.property_id
    join public.tenants t
      on t.organization_id = p_organization_id and t.id = p_tenant_id
    where m.organization_id = p_organization_id and m.id = p_membership_id
      and m.role = 'staff' and m.status = 'active'
      and sp.employment_status = 'active'
      and a.property_id = p_property_id and a.permission_profile = 'leasing'
      and a.cancelled_at is null
      and a.starts_at <= now() and (a.ends_at is null or a.ends_at > now())
      and p.archived_at is null
      and t.archived_at is null and t.status in ('prospect', 'active')
      and exists (
        select 1
        from public.lease_tenants lt
        join public.leases l
          on l.organization_id = lt.organization_id and l.id = lt.lease_id
        join public.units u
          on u.organization_id = l.organization_id and u.id = l.unit_id
        where lt.organization_id = p_organization_id and lt.tenant_id = p_tenant_id
          and u.property_id = p_property_id and l.status <> 'void'
      )
  )
$function$;

create or replace view private.authorization_scope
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
    and a.cancelled_at is null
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

-- E4.2 allowed admins to read every organization invitation. Admin-target
-- invitations are owner-only, including their target email and status.
drop policy organization_invitations_owner_admin_select on public.organization_invitations;
create policy organization_invitations_owner_admin_select on public.organization_invitations
  for select to authenticated using (
    exists (select 1 from private.authorization_scope s
      where s.scope = 'org_admin' and s.organization_id = organization_invitations.organization_id)
    and (organization_invitations.target_role = 'staff' or exists (
      select 1 from public.organization_memberships m
      where m.organization_id = organization_invitations.organization_id
        and m.user_id = (select auth.uid()) and m.status = 'active' and m.role = 'owner'
    ))
  );


create function private.guard_staff_profile()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_role public.organization_role;
  v_status public.membership_status;
begin
  select m.role, m.status into v_role, v_status
  from public.organization_memberships m
  where m.organization_id = new.organization_id and m.id = new.membership_id
  for update;
  if not found then
    raise exception using errcode = '23503', message = 'staff profile membership is unavailable';
  end if;
  if new.employment_status = 'active' and (v_role <> 'staff' or v_status <> 'active') then
    raise exception using errcode = '23514', message = 'active staff profile requires an active staff membership';
  end if;
  return new;
end
$function$;

create trigger staff_profiles_guard
before insert or update of organization_id, membership_id, employment_status
on public.staff_profiles
for each row execute function private.guard_staff_profile();

create function private.guard_membership_staff_transition()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
begin
  if (new.role <> 'staff' or new.status <> 'active') and exists (
    select 1 from public.staff_profiles sp
    where sp.organization_id = old.organization_id and sp.membership_id = old.id
      and sp.employment_status = 'active'
  ) then
    raise exception using errcode = '23514',
      message = 'deactivate the staff profile before changing staff role or status';
  end if;
  return new;
end
$function$;

create trigger organization_memberships_staff_transition_guard
before update of role, status on public.organization_memberships
for each row execute function private.guard_membership_staff_transition();

create function private.guard_staff_assignment()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_role public.organization_role;
  v_status public.membership_status;
  v_employment public.staff_employment_status;
  v_now timestamptz := clock_timestamp();
begin
  if tg_op = 'UPDATE' and old.cancelled_at is not null then
    if new is distinct from old then
      raise exception using errcode = '55000',
        message = 'cancelled staff assignments are immutable; create a new assignment';
    end if;
    return new;
  end if;
  if new.cancelled_at is not null or (new.ends_at is not null and new.ends_at <= v_now) then
    return new;
  end if;
  -- Every assignment that can grant access now or in the future must have an
  -- eligible staff identity, including bounded assignments and unchanged-row
  -- updates. Only cancelled or already-ended historical rows skip this check.
  select m.role, m.status, sp.employment_status
    into v_role, v_status, v_employment
  from public.organization_memberships m
  join public.staff_profiles sp
    on sp.organization_id = m.organization_id and sp.membership_id = m.id
  where m.organization_id = new.organization_id and m.id = new.membership_id
  for update of m, sp;
  if not found or v_role <> 'staff' or v_status <> 'active' or v_employment <> 'active' then
    raise exception using errcode = '23514', message = 'active property assignment requires an active staff membership and profile';
  end if;
  return new;
end
$function$;

create trigger property_staff_assignments_guard
before insert or update of organization_id, property_id, membership_id, permission_profile, starts_at, ends_at, cancelled_at
on public.property_staff_assignments
for each row execute function private.guard_staff_assignment();

-- Membership operations call this only after holding the organization row
-- lock. It retains closed assignments and refuses to abandon open work.
create function private.close_staff_lifecycle(
  p_organization_id uuid,
  p_membership_id uuid,
  p_actor_user_id uuid,
  p_reason text
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_at timestamptz := clock_timestamp();
  v_cancelled_count integer := 0;
  v_profile_count integer := 0;
begin
  if exists (
    select 1 from public.maintenance_requests r
    join public.property_staff_assignments a
      on a.organization_id = r.organization_id
     and a.property_id = r.property_id
     and a.id = r.assigned_assignment_id
    where a.organization_id = p_organization_id
      and a.membership_id = p_membership_id
      and r.status in ('open', 'in_progress')
  ) then
    raise exception using errcode = '55000',
      message = 'unresolved maintenance requests must be reassigned before this staff transition';
  end if;
  -- End the grant immediately while retaining the original scheduled window.
  -- This closes effective assignments, cancels future assignments, and leaves
  -- naturally ended or already-cancelled assignment history untouched.
  update public.property_staff_assignments
  set cancelled_at = v_at, updated_at = v_at
  where organization_id = p_organization_id and membership_id = p_membership_id
    and cancelled_at is null
    and (ends_at is null or ends_at > v_at);
  get diagnostics v_cancelled_count = row_count;
  update public.staff_profiles
  set employment_status = 'inactive', updated_at = v_at
  where organization_id = p_organization_id and membership_id = p_membership_id
    and employment_status = 'active';
  get diagnostics v_profile_count = row_count;
  if v_cancelled_count > 0 or v_profile_count > 0 then
    insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
    values (p_organization_id, p_actor_user_id, 'staff.profile_deactivated', 'organization_membership',
      p_membership_id, jsonb_build_object('reason', p_reason, 'assignments_cancelled_at', v_at,
        'assignments_cancelled', v_cancelled_count, 'profiles_deactivated', v_profile_count));
  end if;
end
$function$;

create function private.authenticated_user_email()
returns text
language sql
stable
security definer
set search_path = ''
as $function$
  select lower(btrim(u.email))
  from auth.users u
  where u.id = auth.uid()
    and u.email_confirmed_at is not null
    and nullif(btrim(u.email), '') is not null
$function$;

-- The only staff capability that can create or transition leases in E3 is
-- leasing, and only while the assignment is active for the unit's property.
create function private.lease_actor_membership_id(
  p_organization_id uuid,
  p_unit_id uuid
)
returns uuid
language sql
stable
security definer
set search_path = ''
as $function$
  select m.id
  from public.organization_memberships m
  join public.units u
    on u.organization_id = m.organization_id
   and u.id = p_unit_id
  join public.properties p
    on p.organization_id = u.organization_id
   and p.id = u.property_id
  where m.organization_id = p_organization_id
    and m.user_id = auth.uid()
    and m.status = 'active'
    and (
      m.role in ('owner', 'admin')
      or (
        m.role = 'staff'
        and exists (
          select 1
          from public.staff_profiles sp
          join public.property_staff_assignments a
            on a.organization_id = sp.organization_id
           and a.membership_id = sp.membership_id
          where sp.organization_id = m.organization_id
            and sp.membership_id = m.id
            and sp.employment_status = 'active'
            and a.property_id = p.id
            and a.permission_profile = 'leasing'
            and a.cancelled_at is null
            and a.starts_at <= now()
            and (a.ends_at is null or a.ends_at > now())
        )
      )
    )
  order by case when m.role in ('owner', 'admin') then 0 else 1 end
  limit 1
$function$;

-- All lease RPCs lock organization, then property, then unit, then lease.
-- Closing historical obligations may lock archived locations, while creating,
-- scheduling, activating, or changing occupants requires an available location.
create function private.lock_lease_location(
  p_organization_id uuid,
  p_unit_id uuid,
  p_require_available boolean
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_property_id uuid;
begin
  if p_organization_id is null or p_unit_id is null or p_require_available is null then
    raise exception using errcode = '22023', message = 'lease location is unavailable';
  end if;
  select u.property_id into v_property_id
  from public.units u
  where u.organization_id = p_organization_id and u.id = p_unit_id;
  if not found then
    raise exception using errcode = '22023', message = 'unit is unavailable';
  end if;
  perform 1 from public.properties p
  where p.organization_id = p_organization_id and p.id = v_property_id
    and (not p_require_available or p.archived_at is null)
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'property is unavailable';
  end if;
  perform 1 from public.units u
  where u.organization_id = p_organization_id and u.id = p_unit_id
    and u.property_id = v_property_id
    and (not p_require_available or u.archived_at is null)
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'unit is unavailable';
  end if;
  return v_property_id;
end
$function$;

create function public.bootstrap_organization(
  p_name text,
  p_display_name text default null
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_email text;
  v_profile_name text;
  v_org_id uuid;
  v_membership_id uuid;
  v_invitation_id uuid;
  v_token text;
begin
  if v_user_id is null then
    raise exception using errcode = '42501', message = 'authentication required';
  end if;
  v_email := private.authenticated_user_email();
  if v_email is null then
    raise exception using errcode = '42501', message = 'confirmed email required';
  end if;
  if p_name is null or length(btrim(p_name)) = 0 or length(btrim(p_name)) > 160 then
    raise exception using errcode = '22023', message = 'organization name is invalid';
  end if;

  select coalesce(nullif(btrim(p_display_name), ''), nullif(btrim(u.raw_user_meta_data ->> 'full_name'), ''))
    into v_profile_name
  from auth.users u where u.id = v_user_id;
  insert into public.profiles (id, display_name)
  values (v_user_id, v_profile_name)
  on conflict (id) do nothing;

  insert into public.organizations (name, created_by)
  values (btrim(p_name), v_user_id)
  returning id into v_org_id;

  -- A one-use bootstrap invitation is created and consumed inside this same
  -- transaction. Its random token is never returned or persisted in plaintext.
  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  insert into public.organization_invitations (
    organization_id, target_email, target_role, purpose, token_digest,
    status, expires_at, bootstrap_user_id, redeemed_by, redeemed_at
  ) values (
    v_org_id, v_email, 'owner', 'bootstrap_owner',
    encode(extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'), 'hex'),
    'redeemed', clock_timestamp() + interval '5 minutes', v_user_id,
    v_user_id, clock_timestamp()
  ) returning id into v_invitation_id;

  insert into public.organization_memberships (organization_id, user_id, role, status)
  values (v_org_id, v_user_id, 'owner', 'active')
  returning id into v_membership_id;

  insert into public.membership_events (
    organization_id, membership_id, actor_membership_id, event_type,
    new_role, new_status, reason
  ) values (
    v_org_id, v_membership_id, v_membership_id, 'created', 'owner', 'active', 'organization bootstrap'
  );
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (v_org_id, v_user_id, 'organization.bootstrapped', 'organization', v_org_id,
    jsonb_build_object('invitation_id', v_invitation_id, 'membership_id', v_membership_id));
  return v_org_id;
end
$function$;

create function public.create_organization_invitation(
  p_organization_id uuid,
  p_target_email text,
  p_target_role public.organization_role
)
returns table (invitation_id uuid, redemption_token text, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_id uuid := auth.uid();
  v_actor_membership_id uuid;
  v_actor_role public.organization_role;
  v_email text;
  v_token text;
  v_invitation_id uuid;
  v_expired_invitation_id uuid;
  v_expires_at timestamptz;
  v_expiration_cutoff timestamptz;
begin
  if v_actor_id is null then
    raise exception using errcode = '42501', message = 'authentication required';
  end if;
  if p_target_email is null or length(btrim(p_target_email)) = 0 or length(btrim(p_target_email)) > 320 then
    raise exception using errcode = '22023', message = 'target email is invalid';
  end if;
  v_email := lower(btrim(p_target_email));
  if p_target_role is null or p_target_role not in ('admin', 'staff') then
    raise exception using errcode = '42501', message = 'only admin or staff membership invitations are allowed';
  end if;

  perform 1 from public.organizations o
  where o.id = p_organization_id and o.archived_at is null
  for update;
  if not found then
    raise exception using errcode = '22023', message = 'organization is unavailable';
  end if;
  select m.id, m.role into v_actor_membership_id, v_actor_role
  from public.organization_memberships m
  where m.organization_id = p_organization_id and m.user_id = v_actor_id and m.status = 'active'
  for update;
  if v_actor_membership_id is null or v_actor_role not in ('owner', 'admin') then
    raise exception using errcode = '42501', message = 'owner or admin authorization required';
  end if;
  if v_actor_role = 'admin' and p_target_role <> 'staff' then
    raise exception using errcode = '42501', message = 'admins may invite staff only';
  end if;
  if v_email = private.authenticated_user_email() then
    raise exception using errcode = '22023', message = 'self-invitation is not allowed';
  end if;
  -- Do not let an administrator expire or replace an owner-only admin invite,
  -- and avoid disclosing whether such a protected invite exists.
  if v_actor_role = 'admin' and exists (
    select 1 from public.organization_invitations i
    where i.organization_id = p_organization_id and i.target_email = v_email
      and i.target_role = 'admin' and i.status = 'pending'
  ) then
    raise exception using errcode = '42501', message = 'invitation operation is unavailable';
  end if;
  v_expiration_cutoff := clock_timestamp();
  -- The organization row lock serializes expiration/replacement with other
  -- invitation creation, redemption, and revocation operations in this org.
  for v_expired_invitation_id in
    update public.organization_invitations i
    set status = 'expired', updated_at = clock_timestamp()
    where i.organization_id = p_organization_id and i.target_email = v_email
      and i.status = 'pending' and i.expires_at <= v_expiration_cutoff
    returning i.id
  loop
    insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
    values (p_organization_id, v_actor_id, 'organization.invitation_expired',
      'organization_invitation', v_expired_invitation_id, jsonb_build_object('reason', 'expired before replacement'));
  end loop;
  if exists (select 1 from public.organization_invitations i
    where i.organization_id = p_organization_id and i.target_email = v_email
      and i.status = 'pending' and i.expires_at > v_expiration_cutoff) then
    raise exception using errcode = '23505', message = 'an unexpired organization invitation already exists';
  end if;
  if exists (
    select 1 from auth.users u
    join public.organization_memberships m on m.user_id = u.id
    where m.organization_id = p_organization_id
      and lower(btrim(u.email)) = v_email
      and m.status in ('active', 'suspended')
  ) then
    raise exception using errcode = '23505', message = 'target already has an active or suspended membership';
  end if;

  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  v_expires_at := clock_timestamp() + interval '7 days';
  insert into public.organization_invitations (
    organization_id, target_email, target_role, purpose, token_digest,
    status, expires_at, created_by_membership_id
  ) values (
    p_organization_id, v_email, p_target_role, 'member',
    encode(extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'), 'hex'),
    'pending', v_expires_at, v_actor_membership_id
  ) returning id into v_invitation_id;
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, v_actor_id, 'organization.invitation_created', 'organization_invitation',
    v_invitation_id, jsonb_build_object('target_email', v_email, 'target_role', p_target_role));
  return query select v_invitation_id, v_token, v_expires_at;
end
$function$;

create function public.revoke_organization_invitation(
  p_organization_id uuid,
  p_invitation_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_actor_id uuid;
  v_role public.organization_role;
  v_invitation public.organization_invitations%rowtype;
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select id, role into v_actor_id, v_role from public.organization_memberships
  where organization_id = p_organization_id and user_id = v_user_id and status = 'active' for update;
  if v_actor_id is null or v_role not in ('owner', 'admin') then
    raise exception using errcode = '42501', message = 'owner or admin authorization required';
  end if;
  select * into v_invitation from public.organization_invitations
  where organization_id = p_organization_id and id = p_invitation_id for update;
  if not found then raise exception using errcode = '22023', message = 'invitation is unavailable'; end if;
  if v_role = 'admin' and v_invitation.target_role = 'admin' then
    raise exception using errcode = '42501', message = 'administrators cannot manage administrator invitations';
  end if;
  if v_invitation.status = 'pending' and v_invitation.expires_at <= clock_timestamp() then
    update public.organization_invitations set status = 'expired', updated_at = clock_timestamp()
    where organization_id = p_organization_id and id = p_invitation_id;
    insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
    values (p_organization_id, v_user_id, 'organization.invitation_expired',
      'organization_invitation', p_invitation_id, jsonb_build_object('reason', 'expired during revocation request'));
    return;
  end if;
  if v_invitation.status <> 'pending' then raise exception using errcode = '55000', message = 'invitation is not pending'; end if;
  update public.organization_invitations
  set status = 'revoked', updated_at = clock_timestamp()
  where organization_id = p_organization_id and id = p_invitation_id;
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id)
  values (p_organization_id, v_user_id, 'organization.invitation_revoked', 'organization_invitation', p_invitation_id);
end
$function$;

create function public.redeem_organization_invitation(p_redemption_token text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_email text;
  v_digest text;
  v_organization_id uuid;
  v_invitation public.organization_invitations%rowtype;
  v_membership public.organization_memberships%rowtype;
  v_membership_id uuid;
  v_event_type text;
  v_creator_role public.organization_role;
  v_creator_status public.membership_status;
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  v_email := private.authenticated_user_email();
  if v_email is null then raise exception using errcode = '42501', message = 'confirmed email required'; end if;
  if p_redemption_token is null or length(p_redemption_token) < 32 or length(p_redemption_token) > 256 then
    raise exception using errcode = '22023', message = 'invitation token is invalid';
  end if;
  v_digest := encode(extensions.digest(convert_to(p_redemption_token, 'UTF8'), 'sha256'), 'hex');
  select i.organization_id into v_organization_id
  from public.organization_invitations i where i.token_digest = v_digest;
  if v_organization_id is null then raise exception using errcode = '22023', message = 'invitation is invalid'; end if;
  perform 1 from public.organizations where id = v_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'invitation is invalid'; end if;
  select * into v_invitation from public.organization_invitations
  where organization_id = v_organization_id and token_digest = v_digest for update;
  if not found then raise exception using errcode = '22023', message = 'invitation is invalid'; end if;
  if v_invitation.status <> 'pending' or v_invitation.purpose <> 'member'
     or v_invitation.expires_at <= clock_timestamp() then
    raise exception using errcode = '22023', message = 'invitation is expired or unavailable';
  end if;
  if v_invitation.target_email <> v_email then
    raise exception using errcode = '42501', message = 'invitation email does not match authenticated identity';
  end if;
  if v_invitation.target_role not in ('admin', 'staff') then
    raise exception using errcode = '42501', message = 'invalid invitation role';
  end if;

  -- Invitation authority is checked for both new and removed memberships. A
  -- later suspension/removal/demotion invalidates the inviter's authority.
  select m.role, m.status into v_creator_role, v_creator_status
  from public.organization_memberships m
  where m.organization_id = v_organization_id and m.id = v_invitation.created_by_membership_id
  for update;
  if not found or v_creator_status <> 'active'
     or (v_invitation.target_role = 'admin' and v_creator_role <> 'owner')
     or (v_invitation.target_role = 'staff' and v_creator_role not in ('owner', 'admin')) then
    raise exception using errcode = '42501', message = 'invitation creator is no longer authorized for this role';
  end if;

  select * into v_membership from public.organization_memberships
  where organization_id = v_organization_id and user_id = v_user_id for update;
  if found then
    if v_membership.status in ('active', 'suspended') then
      raise exception using errcode = '23505', message = 'membership already exists';
    end if;
    if v_membership.status <> 'removed' then
      raise exception using errcode = '55000', message = 'membership cannot be reactivated by invitation in its current state';
    end if;
    if v_invitation.target_role = 'owner' then
      raise exception using errcode = '42501', message = 'owner role cannot be assigned by a member invitation';
    end if;
    if v_membership.role = 'staff' and v_invitation.target_role <> 'staff' then
      perform private.close_staff_lifecycle(v_organization_id, v_membership.id, v_user_id, 'removed membership reinvited');
    end if;
    update public.organization_memberships
    set role = v_invitation.target_role, status = 'active', joined_at = clock_timestamp(), updated_at = clock_timestamp()
    where id = v_membership.id returning id into v_membership_id;
    v_event_type := 'reactivated';
  else
    insert into public.organization_memberships (organization_id, user_id, role, status)
    values (v_organization_id, v_user_id, v_invitation.target_role, 'active')
    returning id into v_membership_id;
    v_membership.role := null;
    v_membership.status := null;
    v_event_type := 'created';
  end if;
  if v_invitation.target_role = 'staff' then
    insert into public.staff_profiles (organization_id, membership_id, employment_status)
    values (v_organization_id, v_membership_id, 'active')
    on conflict (organization_id, membership_id) do update
      set employment_status = 'active', updated_at = clock_timestamp();
  end if;
  update public.organization_invitations
  set status = 'redeemed', redeemed_by = v_user_id, redeemed_at = clock_timestamp(), updated_at = clock_timestamp()
  where id = v_invitation.id;
  insert into public.membership_events (
    organization_id, membership_id, actor_membership_id, event_type,
    previous_role, new_role, previous_status, new_status, reason
  ) values (
    v_organization_id, v_membership_id, v_membership_id, v_event_type,
    v_membership.role, v_invitation.target_role, v_membership.status, 'active', 'invitation redeemed'
  );
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (v_organization_id, v_user_id, 'organization.invitation_redeemed', 'organization_invitation',
    v_invitation.id, jsonb_build_object('membership_id', v_membership_id));
  return v_membership_id;
end
$function$;

create function public.set_organization_membership_status(
  p_organization_id uuid,
  p_membership_id uuid,
  p_new_status public.membership_status,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_actor_id uuid;
  v_actor_role public.organization_role;
  v_target public.organization_memberships%rowtype;
  v_other_active_owner_count integer;
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_new_status is null or p_new_status not in ('active', 'suspended', 'removed') then
    raise exception using errcode = '22023', message = 'membership status is invalid';
  end if;
  if p_reason is not null and length(p_reason) > 500 then
    raise exception using errcode = '22023', message = 'reason is too long';
  end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select id, role into v_actor_id, v_actor_role from public.organization_memberships
  where organization_id = p_organization_id and user_id = v_user_id and status = 'active' for update;
  if v_actor_id is null or v_actor_role not in ('owner', 'admin') then
    raise exception using errcode = '42501', message = 'owner or admin authorization required';
  end if;
  if p_membership_id = v_actor_id then
    raise exception using errcode = '42501', message = 'self membership lifecycle changes are not allowed';
  end if;
  select * into v_target from public.organization_memberships
  where organization_id = p_organization_id and id = p_membership_id for update;
  if not found then raise exception using errcode = '22023', message = 'membership is unavailable'; end if;
  if v_actor_role = 'admin' and v_target.role <> 'staff' then
    raise exception using errcode = '42501', message = 'admins may manage staff memberships only';
  end if;
  if v_target.status = 'removed' then
    raise exception using errcode = '55000', message = 'removed memberships require a fresh invitation';
  end if;
  if v_target.status = p_new_status then return; end if;
  if p_new_status = 'removed' and v_actor_role = 'admin' and v_target.role <> 'staff' then
    raise exception using errcode = '42501', message = 'admins may remove staff memberships only';
  end if;
  -- Require an active owner other than the target after suspension/removal.
  -- This permits removing an already-suspended owner while preserving the
  -- last-active-owner invariant.
  if v_target.role = 'owner' and p_new_status in ('suspended', 'removed') then
    select count(*)::integer into v_other_active_owner_count
    from public.organization_memberships
    where organization_id = p_organization_id and id <> v_target.id
      and role = 'owner' and status = 'active';
    if v_other_active_owner_count = 0 then
      raise exception using errcode = '23514', message = 'organization must retain an active owner';
    end if;
  end if;
  if p_new_status in ('suspended', 'removed') then
    perform private.close_staff_lifecycle(p_organization_id, p_membership_id, v_user_id, p_new_status::text);
  end if;
  update public.organization_memberships
  set status = p_new_status, updated_at = clock_timestamp()
  where id = p_membership_id;
  if p_new_status = 'active' and v_target.role = 'staff' then
    insert into public.staff_profiles (organization_id, membership_id, employment_status)
    values (p_organization_id, p_membership_id, 'active')
    on conflict (organization_id, membership_id) do update
      set employment_status = 'active', updated_at = clock_timestamp();
  end if;
  insert into public.membership_events (
    organization_id, membership_id, actor_membership_id, event_type,
    previous_role, new_role, previous_status, new_status, reason
  ) values (
    p_organization_id, p_membership_id, v_actor_id,
    case when p_new_status = 'suspended' then 'suspended'
      when p_new_status = 'removed' then 'removed' else 'reactivated' end,
    v_target.role, v_target.role, v_target.status, p_new_status, nullif(btrim(p_reason), '')
  );
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, v_user_id, 'membership.' || p_new_status::text, 'organization_membership',
    p_membership_id, jsonb_build_object('role', v_target.role, 'previous_status', v_target.status, 'reason', p_reason));
end
$function$;

create function public.change_organization_membership_role(
  p_organization_id uuid,
  p_membership_id uuid,
  p_new_role public.organization_role,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_actor_id uuid;
  v_actor_role public.organization_role;
  v_target public.organization_memberships%rowtype;
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_new_role is null then raise exception using errcode = '22023', message = 'membership role is invalid'; end if;
  if p_reason is not null and length(p_reason) > 500 then raise exception using errcode = '22023', message = 'reason is too long'; end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select id, role into v_actor_id, v_actor_role from public.organization_memberships
  where organization_id = p_organization_id and user_id = v_user_id and status = 'active' for update;
  if v_actor_id is null or v_actor_role <> 'owner' then
    raise exception using errcode = '42501', message = 'owner authorization required';
  end if;
  if p_membership_id = v_actor_id then raise exception using errcode = '42501', message = 'use ownership transfer to change your own role'; end if;
  select * into v_target from public.organization_memberships
  where organization_id = p_organization_id and id = p_membership_id for update;
  if not found or v_target.status <> 'active' then raise exception using errcode = '22023', message = 'active membership is unavailable'; end if;
  if v_target.role = p_new_role then return; end if;
  if v_target.role = 'owner' and p_new_role <> 'owner' and (
    select count(*) from public.organization_memberships
    where organization_id = p_organization_id and role = 'owner' and status = 'active'
  ) <= 1 then
    raise exception using errcode = '23514', message = 'organization must retain an active owner';
  end if;
  if v_target.role = 'staff' and p_new_role <> 'staff' then
    perform private.close_staff_lifecycle(p_organization_id, p_membership_id, v_user_id, 'membership role changed');
  end if;
  update public.organization_memberships
  set role = p_new_role, updated_at = clock_timestamp()
  where id = p_membership_id;
  if p_new_role = 'staff' then
    insert into public.staff_profiles (organization_id, membership_id, employment_status)
    values (p_organization_id, p_membership_id, 'active')
    on conflict (organization_id, membership_id) do update
      set employment_status = 'active', updated_at = clock_timestamp();
  end if;
  insert into public.membership_events (
    organization_id, membership_id, actor_membership_id, event_type,
    previous_role, new_role, previous_status, new_status, reason
  ) values (
    p_organization_id, p_membership_id, v_actor_id, 'role_changed',
    v_target.role, p_new_role, v_target.status, v_target.status, nullif(btrim(p_reason), '')
  );
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, v_user_id, 'membership.role_changed', 'organization_membership', p_membership_id,
    jsonb_build_object('previous_role', v_target.role, 'new_role', p_new_role, 'reason', p_reason));
end
$function$;

create function public.transfer_organization_ownership(
  p_organization_id uuid,
  p_target_membership_id uuid,
  p_actor_new_role public.organization_role default 'admin'
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_actor_id uuid;
  v_actor public.organization_memberships%rowtype;
  v_target public.organization_memberships%rowtype;
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_actor_new_role is null or p_actor_new_role not in ('admin', 'staff') then raise exception using errcode = '22023', message = 'transferring owner role must become admin or staff'; end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select id into v_actor_id from public.organization_memberships
  where organization_id = p_organization_id and user_id = v_user_id and status = 'active' for update;
  if v_actor_id is null then raise exception using errcode = '42501', message = 'active owner authorization required'; end if;
  -- Lock both membership rows in stable UUID order before checking and changing roles.
  perform 1 from public.organization_memberships
  where organization_id = p_organization_id and id in (v_actor_id, p_target_membership_id)
  order by id for update;
  select * into v_actor from public.organization_memberships where id = v_actor_id;
  select * into v_target from public.organization_memberships
  where organization_id = p_organization_id and id = p_target_membership_id;
  if v_actor.role <> 'owner' then raise exception using errcode = '42501', message = 'owner authorization required'; end if;
  if v_target.id is null or v_target.id = v_actor_id or v_target.status <> 'active'
     or v_target.role not in ('admin', 'staff') then
    raise exception using errcode = '22023', message = 'active admin or staff target is required';
  end if;
  if v_target.role = 'staff' then
    perform private.close_staff_lifecycle(p_organization_id, v_target.id, v_user_id, 'ownership transferred');
  end if;

  update public.organization_memberships set role = 'owner', updated_at = clock_timestamp() where id = v_target.id;
  insert into public.membership_events (organization_id, membership_id, actor_membership_id, event_type,
    previous_role, new_role, previous_status, new_status, reason)
  values (p_organization_id, v_target.id, v_actor_id, 'role_changed', v_target.role, 'owner', 'active', 'active', 'ownership transferred');
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, v_user_id, 'membership.owner_promoted', 'organization_membership', v_target.id,
    jsonb_build_object('previous_role', v_target.role));

  update public.organization_memberships set role = p_actor_new_role, updated_at = clock_timestamp() where id = v_actor_id;
  if p_actor_new_role = 'staff' then
    insert into public.staff_profiles (organization_id, membership_id, employment_status)
    values (p_organization_id, v_actor_id, 'active')
    on conflict (organization_id, membership_id) do update
      set employment_status = 'active', updated_at = clock_timestamp();
  end if;
  insert into public.membership_events (organization_id, membership_id, actor_membership_id, event_type,
    previous_role, new_role, previous_status, new_status, reason)
  values (p_organization_id, v_actor_id, v_actor_id, 'role_changed', 'owner', p_actor_new_role, 'active', 'active', 'ownership transferred');
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, v_user_id, 'membership.owner_transferred', 'organization_membership', v_actor_id,
    jsonb_build_object('new_owner_membership_id', v_target.id, 'new_role', p_actor_new_role));
  if not exists (select 1 from public.organization_memberships
    where organization_id = p_organization_id and role = 'owner' and status = 'active') then
    raise exception using errcode = '23514', message = 'organization must retain an active owner';
  end if;
end
$function$;

create function public.create_tenant_invitation(
  p_organization_id uuid,
  p_tenant_id uuid,
  p_property_id uuid,
  p_target_email text
)
returns table (invitation_id uuid, redemption_token text, expires_at timestamptz)
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_actor_id uuid;
  v_actor_role public.organization_role;
  v_tenant public.tenants%rowtype;
  v_property_archived_at timestamptz;
  v_email text;
  v_token text;
  v_invitation_id uuid;
  v_expires_at timestamptz;
  v_old_invitation_id uuid;
  v_old_invitation record;
  v_expiration_cutoff timestamptz;
  v_authorized_expired_invitation_ids uuid[] := array[]::uuid[];
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_target_email is null or length(btrim(p_target_email)) = 0 or length(btrim(p_target_email)) > 320 then
    raise exception using errcode = '22023', message = 'target email is invalid';
  end if;
  v_email := lower(btrim(p_target_email));

  perform 1 from public.organizations o
  where o.id = p_organization_id and o.archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select m.id, m.role into v_actor_id, v_actor_role
  from public.organization_memberships m
  where m.organization_id = p_organization_id and m.user_id = v_user_id and m.status = 'active'
  for update;
  if v_actor_id is null then raise exception using errcode = '42501', message = 'active organization authorization required'; end if;

  select * into v_tenant from public.tenants t
  where t.organization_id = p_organization_id and t.id = p_tenant_id for update;
  if not found or v_tenant.archived_at is not null or v_tenant.status not in ('prospect', 'active') then
    raise exception using errcode = '22023', message = 'tenant identity is unavailable';
  end if;
  if v_tenant.auth_user_id is not null then
    raise exception using errcode = '23505', message = 'tenant identity is already linked';
  end if;
  if v_tenant.normalized_email is not null and v_tenant.normalized_email <> v_email then
    raise exception using errcode = '42501', message = 'invitation email does not match tenant identity';
  end if;
  select p.archived_at into v_property_archived_at from public.properties p
  where p.organization_id = p_organization_id and p.id = p_property_id for update;
  if not found or v_property_archived_at is not null then
    raise exception using errcode = '22023', message = 'property is unavailable';
  end if;
  if v_actor_role = 'staff' then
    if not private.staff_can_manage_tenant_invitation(
      p_organization_id, v_actor_id, p_tenant_id, p_property_id
    ) then
      raise exception using errcode = '42501', message = 'leasing tenant and property authorization required';
    end if;
  elsif v_actor_role not in ('owner', 'admin') then
    raise exception using errcode = '42501', message = 'owner, admin, or assigned leasing authorization required';
  end if;
  v_expiration_cutoff := clock_timestamp();

  -- Check every stale invitation the replacement would expire. Owners/admins
  -- manage these organization-wide; leasing staff must still have authority
  -- over each invitation's persisted tenant/property scope.
  for v_old_invitation in
    select i.id, i.tenant_id, i.property_id
    from public.tenant_invitations i
    where i.organization_id = p_organization_id
      and (i.tenant_id = p_tenant_id or i.target_email = v_email)
      and i.status = 'pending' and i.expires_at <= v_expiration_cutoff
    order by i.id
    for update
  loop
    if v_actor_role = 'staff'
       and not private.staff_can_manage_tenant_invitation(
         p_organization_id, v_actor_id, v_old_invitation.tenant_id, v_old_invitation.property_id
       ) then
      raise exception using errcode = '42501', message = 'tenant invitation replacement unavailable';
    end if;
    v_authorized_expired_invitation_ids := array_append(
      v_authorized_expired_invitation_ids, v_old_invitation.id
    );
  end loop;

  -- Expire authorized stale invitations before checking pending-identity and
  -- unique-email replacement rules. Organization locking serializes callers.
  for v_old_invitation_id in
    update public.tenant_invitations i
    set status = 'expired', updated_at = clock_timestamp()
    where i.id = any (v_authorized_expired_invitation_ids)
    returning i.id
  loop
    insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
    values (p_organization_id, v_user_id, 'tenant.invitation_expired', 'tenant_invitation',
      v_old_invitation_id, jsonb_build_object('reason', 'expired before replacement'));
  end loop;
  if exists (select 1 from public.tenant_invitations i
    where i.organization_id = p_organization_id and i.status = 'pending'
      and i.expires_at > v_expiration_cutoff
      and (i.tenant_id = p_tenant_id or i.target_email = v_email)) then
    raise exception using errcode = '23505', message = 'an unexpired tenant invitation already exists';
  end if;

  v_token := encode(extensions.gen_random_bytes(32), 'hex');
  v_expires_at := clock_timestamp() + interval '7 days';
  insert into public.tenant_invitations (
    organization_id, tenant_id, property_id, target_email, token_digest,
    status, expires_at, created_by_membership_id
  ) values (
    p_organization_id, p_tenant_id, p_property_id, v_email,
    encode(extensions.digest(convert_to(v_token, 'UTF8'), 'sha256'), 'hex'),
    'pending', v_expires_at, v_actor_id
  ) returning id into v_invitation_id;
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, v_user_id, 'tenant.invitation_created', 'tenant_invitation', v_invitation_id,
    jsonb_build_object('tenant_id', p_tenant_id, 'property_id', p_property_id));
  return query select v_invitation_id, v_token, v_expires_at;
end
$function$;

create function public.revoke_tenant_invitation(
  p_organization_id uuid,
  p_invitation_id uuid
)
returns public.invitation_status
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_actor_id uuid;
  v_actor_role public.organization_role;
  v_invitation public.tenant_invitations%rowtype;
  v_new_status public.invitation_status;
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  perform 1 from public.organizations o
  where o.id = p_organization_id and o.archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select m.id, m.role into v_actor_id, v_actor_role
  from public.organization_memberships m
  where m.organization_id = p_organization_id and m.user_id = v_user_id and m.status = 'active'
  for update;
  if v_actor_id is null then raise exception using errcode = '42501', message = 'active organization authorization required'; end if;
  select * into v_invitation from public.tenant_invitations i
  where i.organization_id = p_organization_id and i.id = p_invitation_id for update;
  if not found then raise exception using errcode = '22023', message = 'invitation is unavailable'; end if;
  if v_actor_role not in ('owner', 'admin') and (v_actor_role <> 'staff'
     or not private.staff_can_manage_tenant_invitation(
       p_organization_id, v_actor_id, v_invitation.tenant_id, v_invitation.property_id
     )) then
    raise exception using errcode = '42501', message = 'tenant invitation authorization required';
  end if;
  if v_invitation.status <> 'pending' then
    raise exception using errcode = '55000', message = 'invitation is not pending';
  end if;
  if v_invitation.expires_at <= clock_timestamp() then
    v_new_status := 'expired';
  else
    v_new_status := 'revoked';
  end if;
  update public.tenant_invitations set status = v_new_status, updated_at = clock_timestamp()
  where organization_id = p_organization_id and id = p_invitation_id;
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, v_user_id,
    case when v_new_status = 'expired' then 'tenant.invitation_expired' else 'tenant.invitation_revoked' end,
    'tenant_invitation', p_invitation_id, jsonb_build_object('status', v_new_status));
  return v_new_status;
end
$function$;

create function public.redeem_tenant_invitation(p_redemption_token text)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_user_id uuid := auth.uid();
  v_email text;
  v_digest text;
  v_org_id uuid;
  v_invitation public.tenant_invitations%rowtype;
  v_tenant public.tenants%rowtype;
  v_creator_role public.organization_role;
  v_creator_status public.membership_status;
  v_old_invitation_id uuid;
begin
  if v_user_id is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  v_email := private.authenticated_user_email();
  if v_email is null then raise exception using errcode = '42501', message = 'confirmed email required'; end if;
  if p_redemption_token is null or length(p_redemption_token) < 32 or length(p_redemption_token) > 256 then
    raise exception using errcode = '22023', message = 'invitation token is invalid';
  end if;
  v_digest := encode(extensions.digest(convert_to(p_redemption_token, 'UTF8'), 'sha256'), 'hex');
  select i.organization_id into v_org_id from public.tenant_invitations i where i.token_digest = v_digest;
  if v_org_id is null then raise exception using errcode = '22023', message = 'invitation is invalid'; end if;
  perform 1 from public.organizations where id = v_org_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'invitation is invalid'; end if;
  select * into v_invitation from public.tenant_invitations
  where organization_id = v_org_id and token_digest = v_digest for update;
  if not found then raise exception using errcode = '22023', message = 'invitation is invalid'; end if;
  if v_invitation.status <> 'pending' or v_invitation.expires_at <= clock_timestamp() then
    raise exception using errcode = '22023', message = 'invitation is expired or unavailable';
  end if;
  if v_invitation.target_email <> v_email then
    raise exception using errcode = '42501', message = 'invitation email does not match authenticated identity';
  end if;
  select * into v_tenant from public.tenants
  where organization_id = v_org_id and id = v_invitation.tenant_id for update;
  if not found or v_tenant.archived_at is not null then raise exception using errcode = '22023', message = 'tenant identity is unavailable'; end if;
  if v_tenant.status not in ('prospect', 'active') then
    raise exception using errcode = '22023', message = 'tenant identity is unavailable';
  end if;
  if v_tenant.normalized_email is not null and v_tenant.normalized_email <> v_email then
    raise exception using errcode = '42501', message = 'tenant email does not match authenticated identity';
  end if;
  -- A concurrent property archive waits for this share lock; if archiving won
  -- the race first, redemption sees the archived state and makes no link.
  perform 1 from public.properties p
  where p.organization_id = v_org_id and p.id = v_invitation.property_id
    and p.archived_at is null
  for share;
  if not found then
    raise exception using errcode = '22023', message = 'tenant invitation property is unavailable';
  end if;
  if v_tenant.auth_user_id is not null then
    raise exception using errcode = '23505', message = 'tenant identity is already linked';
  end if;
  if exists (select 1 from public.tenants t where t.organization_id = v_org_id
    and t.auth_user_id = v_user_id and t.id <> v_tenant.id) then
    raise exception using errcode = '23505', message = 'user already has a tenant identity in this organization';
  end if;
  select m.role, m.status into v_creator_role, v_creator_status
  from public.organization_memberships m
  where m.organization_id = v_org_id and m.id = v_invitation.created_by_membership_id
  for update;
  if not found or v_creator_status <> 'active' then
    raise exception using errcode = '42501', message = 'tenant invitation creator is no longer active';
  end if;
  if v_creator_role = 'staff' then
    if not private.staff_can_manage_tenant_invitation(
      v_org_id, v_invitation.created_by_membership_id, v_invitation.tenant_id, v_invitation.property_id
    ) then
      raise exception using errcode = '42501', message = 'tenant invitation creator is no longer authorized';
    end if;
  elsif v_creator_role not in ('owner', 'admin') then
    raise exception using errcode = '42501', message = 'tenant invitation creator is no longer authorized';
  end if;
  update public.tenants set auth_user_id = v_user_id, updated_at = clock_timestamp()
  where organization_id = v_org_id and id = v_tenant.id;
  update public.tenant_invitations set status = 'redeemed', redeemed_by = v_user_id,
    redeemed_at = clock_timestamp(), updated_at = clock_timestamp()
  where id = v_invitation.id;
  for v_old_invitation_id in
    update public.tenant_invitations i set status = 'expired', updated_at = clock_timestamp()
    where i.organization_id = v_org_id and i.tenant_id = v_tenant.id
      and i.id <> v_invitation.id and i.status = 'pending'
    returning i.id
  loop
    insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
    values (v_org_id, v_user_id, 'tenant.invitation_expired', 'tenant_invitation', v_old_invitation_id,
      jsonb_build_object('reason', 'tenant identity already linked'));
  end loop;
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (v_org_id, v_user_id, 'tenant.invitation_redeemed', 'tenant', v_tenant.id,
    jsonb_build_object('invitation_id', v_invitation.id));
  return v_tenant.id;
end
$function$;

create function public.create_lease(
  p_organization_id uuid,
  p_unit_id uuid,
  p_start_date date,
  p_end_date date,
  p_rent_minor bigint
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor_id uuid;
  v_lease_id uuid;
begin
  if auth.uid() is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_organization_id is null or p_unit_id is null or p_start_date is null
     or p_rent_minor is null or p_rent_minor <= 0
     or (p_end_date is not null and p_end_date <= p_start_date) then
    raise exception using errcode = '22023', message = 'lease terms are invalid';
  end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  perform private.lock_lease_location(p_organization_id, p_unit_id, true);
  v_actor_id := private.lease_actor_membership_id(p_organization_id, p_unit_id);
  if v_actor_id is null then raise exception using errcode = '42501', message = 'lease permission for this property is required'; end if;
  insert into public.leases (organization_id, unit_id, start_date, end_date, status, rent_minor, currency)
  values (p_organization_id, p_unit_id, p_start_date, p_end_date, 'draft', p_rent_minor, 'NGN')
  returning id into v_lease_id;
  insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
    terms_snapshot, actor_membership_id)
  values (p_organization_id, v_lease_id, 'created', null, 'draft',
    jsonb_build_object('unit_id', p_unit_id, 'start_date', p_start_date, 'end_date', p_end_date,
      'rent_minor', p_rent_minor, 'currency', 'NGN'), v_actor_id);
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id)
  values (p_organization_id, auth.uid(), 'lease.created', 'lease', v_lease_id);
  return v_lease_id;
end
$function$;

create function public.add_lease_tenant(
  p_organization_id uuid,
  p_lease_id uuid,
  p_tenant_id uuid,
  p_tenant_role public.lease_tenant_role,
  p_is_primary boolean,
  p_occupancy_start_date date,
  p_occupancy_end_date date default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_unit_id uuid;
  v_actor_id uuid;
  v_lease public.leases%rowtype;
  v_effective_end date;
  v_occupancy_end date;
begin
  if auth.uid() is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_organization_id is null or p_lease_id is null or p_tenant_id is null
     or p_tenant_role is null or p_is_primary is null or p_occupancy_start_date is null then
    raise exception using errcode = '22023', message = 'lease tenant arguments are required';
  end if;
  if p_tenant_role = 'guarantor' and p_is_primary then
    raise exception using errcode = '23514', message = 'a guarantor cannot be the primary tenant';
  end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select unit_id into v_unit_id from public.leases where organization_id = p_organization_id and id = p_lease_id;
  if v_unit_id is null then raise exception using errcode = '22023', message = 'lease is unavailable'; end if;
  perform private.lock_lease_location(p_organization_id, v_unit_id, true);
  select * into v_lease from public.leases where organization_id = p_organization_id and id = p_lease_id for update;
  if v_lease.status not in ('draft', 'scheduled', 'active') then raise exception using errcode = '55000', message = 'lease does not accept tenant changes'; end if;
  v_actor_id := private.lease_actor_membership_id(p_organization_id, v_unit_id);
  if v_actor_id is null then raise exception using errcode = '42501', message = 'lease permission for this property is required'; end if;
  if not exists (select 1 from public.tenants t where t.organization_id = p_organization_id
    and t.id = p_tenant_id and t.archived_at is null) then
    raise exception using errcode = '22023', message = 'tenant is unavailable in this organization';
  end if;
  v_effective_end := v_lease.end_date;
  v_occupancy_end := coalesce(p_occupancy_end_date, v_effective_end);
  if p_occupancy_start_date is null or p_occupancy_start_date < v_lease.start_date
     or (v_effective_end is not null and p_occupancy_start_date >= v_effective_end)
     or (v_occupancy_end is not null and (v_occupancy_end <= p_occupancy_start_date
       or (v_effective_end is not null and v_occupancy_end > v_effective_end))) then
    raise exception using errcode = '22023', message = 'tenant occupancy period must be within the lease range';
  end if;
  insert into public.lease_tenants (organization_id, lease_id, tenant_id, tenant_role, is_primary,
    occupancy_start_date, occupancy_end_date)
  values (p_organization_id, p_lease_id, p_tenant_id, p_tenant_role, p_is_primary,
    p_occupancy_start_date, v_occupancy_end);
  insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
    terms_snapshot, actor_membership_id)
  values (p_organization_id, p_lease_id, 'tenant_changed', v_lease.status, v_lease.status,
    jsonb_build_object('change', 'tenant_added', 'tenant_id', p_tenant_id, 'tenant_role', p_tenant_role,
      'is_primary', p_is_primary, 'occupancy_start_date', p_occupancy_start_date,
      'occupancy_end_date', v_occupancy_end), v_actor_id);
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, auth.uid(), 'lease.tenant_added', 'lease', p_lease_id,
    jsonb_build_object('tenant_id', p_tenant_id, 'is_primary', p_is_primary));
end
$function$;

create function public.schedule_lease(p_organization_id uuid, p_lease_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_unit_id uuid;
  v_actor_id uuid;
  v_lease public.leases%rowtype;
begin
  if auth.uid() is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_organization_id is null or p_lease_id is null then
    raise exception using errcode = '22023', message = 'lease identifiers are required';
  end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select unit_id into v_unit_id from public.leases where organization_id = p_organization_id and id = p_lease_id;
  if v_unit_id is null then raise exception using errcode = '22023', message = 'lease is unavailable'; end if;
  perform private.lock_lease_location(p_organization_id, v_unit_id, true);
  select * into v_lease from public.leases where organization_id = p_organization_id and id = p_lease_id for update;
  v_actor_id := private.lease_actor_membership_id(p_organization_id, v_unit_id);
  if v_actor_id is null then raise exception using errcode = '42501', message = 'lease permission for this property is required'; end if;
  if v_lease.status <> 'draft' then raise exception using errcode = '55000', message = 'only draft leases can be scheduled'; end if;
  if v_lease.end_date is not null and v_lease.end_date <= current_date then
    raise exception using errcode = '23514', message = 'an elapsed lease range cannot be scheduled';
  end if;
  update public.leases set status = 'scheduled', updated_at = clock_timestamp() where id = p_lease_id;
  insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
    terms_snapshot, actor_membership_id)
  values (p_organization_id, p_lease_id, 'scheduled', 'draft', 'scheduled', '{}'::jsonb, v_actor_id);
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id)
  values (p_organization_id, auth.uid(), 'lease.scheduled', 'lease', p_lease_id);
end
$function$;

create function public.activate_lease(p_organization_id uuid, p_lease_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_unit_id uuid;
  v_actor_id uuid;
  v_lease public.leases%rowtype;
  v_primary_count integer;
begin
  if auth.uid() is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_organization_id is null or p_lease_id is null then
    raise exception using errcode = '22023', message = 'lease identifiers are required';
  end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select unit_id into v_unit_id from public.leases where organization_id = p_organization_id and id = p_lease_id;
  if v_unit_id is null then raise exception using errcode = '22023', message = 'lease is unavailable'; end if;
  perform private.lock_lease_location(p_organization_id, v_unit_id, true);
  select * into v_lease from public.leases where organization_id = p_organization_id and id = p_lease_id for update;
  v_actor_id := private.lease_actor_membership_id(p_organization_id, v_unit_id);
  if v_actor_id is null then raise exception using errcode = '42501', message = 'lease permission for this property is required'; end if;
  if v_lease.status not in ('draft', 'scheduled') then
    raise exception using errcode = '55000', message = 'only draft or scheduled leases can be activated';
  end if;
  -- Draft-to-active is the two approved transitions in one atomic operation.
  -- This supports same-day move-ins while the exclusion constraint arbitrates
  -- conflicting concurrent activations before either transaction commits.
  if v_lease.status = 'draft' then
    update public.leases set status = 'scheduled', updated_at = clock_timestamp() where id = p_lease_id;
    insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
      terms_snapshot, actor_membership_id)
    values (p_organization_id, p_lease_id, 'scheduled', 'draft', 'scheduled', '{}'::jsonb, v_actor_id);
  end if;
  if v_lease.start_date > current_date or (v_lease.end_date is not null and current_date >= v_lease.end_date) then
    raise exception using errcode = '23514', message = 'lease is outside its active date range';
  end if;
  select count(*)::integer into v_primary_count
  from public.lease_tenants lt
  join public.tenants t on t.organization_id = lt.organization_id and t.id = lt.tenant_id
  where lt.organization_id = p_organization_id and lt.lease_id = p_lease_id
    and lt.is_primary and lt.tenant_role <> 'guarantor'
    and t.archived_at is null and t.status in ('prospect', 'active')
    and lt.occupancy_start_date <= current_date
    and (lt.occupancy_end_date is null or lt.occupancy_end_date > current_date);
  if v_primary_count <> 1 then
    raise exception using errcode = '23514', message = 'exactly one primary tenant must occupy the lease on activation';
  end if;
  update public.leases set status = 'active', updated_at = clock_timestamp() where id = p_lease_id;
  insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
    terms_snapshot, actor_membership_id)
  values (p_organization_id, p_lease_id, 'activated', 'scheduled', 'active', '{}'::jsonb, v_actor_id);
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id)
  values (p_organization_id, auth.uid(), 'lease.activated', 'lease', p_lease_id);
end
$function$;

create function public.void_lease(p_organization_id uuid, p_lease_id uuid, p_reason text default null)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_unit_id uuid;
  v_actor_id uuid;
  v_lease public.leases%rowtype;
begin
  if auth.uid() is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_organization_id is null or p_lease_id is null then
    raise exception using errcode = '22023', message = 'lease identifiers are required';
  end if;
  if p_reason is not null and length(p_reason) > 500 then raise exception using errcode = '22023', message = 'reason is too long'; end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select unit_id into v_unit_id from public.leases where organization_id = p_organization_id and id = p_lease_id;
  if v_unit_id is null then raise exception using errcode = '22023', message = 'lease is unavailable'; end if;
  perform private.lock_lease_location(p_organization_id, v_unit_id, false);
  select * into v_lease from public.leases where organization_id = p_organization_id and id = p_lease_id for update;
  v_actor_id := private.lease_actor_membership_id(p_organization_id, v_unit_id);
  if v_actor_id is null then raise exception using errcode = '42501', message = 'lease permission for this property is required'; end if;
  if v_lease.status not in ('draft', 'scheduled') then raise exception using errcode = '55000', message = 'only draft or scheduled leases can be voided'; end if;
  if v_lease.status = 'scheduled' and v_lease.start_date <= current_date
     and (v_lease.end_date is null or current_date < v_lease.end_date) then
    raise exception using errcode = '23514', message = 'effective scheduled leases must be terminated through the scheduled termination operation';
  end if;
  -- When the full range has elapsed while the lease remained scheduled, it
  -- was never activated; voiding retains the schedule/event history without
  -- leaving a terminally stuck scheduled row that reserves the unit forever.
  update public.leases set status = 'void', updated_at = clock_timestamp() where id = p_lease_id;
  insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
    terms_snapshot, actor_membership_id, reason)
  values (p_organization_id, p_lease_id, 'voided', v_lease.status, 'void', '{}'::jsonb, v_actor_id, nullif(btrim(p_reason), ''));
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, auth.uid(), 'lease.voided', 'lease', p_lease_id, jsonb_build_object('reason', p_reason));
end
$function$;

create function private.close_lease_occupancy(
  p_organization_id uuid,
  p_lease_id uuid,
  p_boundary date,
  p_actor_membership_id uuid
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_tenant record;
begin
  if p_organization_id is null or p_lease_id is null or p_boundary is null or p_actor_membership_id is null then
    raise exception using errcode = '22023', message = 'lease occupancy closure arguments are required';
  end if;
  for v_tenant in
    select lt.tenant_id, lt.tenant_role, lt.is_primary, lt.occupancy_start_date, lt.occupancy_end_date
    from public.lease_tenants lt
    where lt.organization_id = p_organization_id and lt.lease_id = p_lease_id
      and (lt.occupancy_start_date >= p_boundary or lt.occupancy_end_date is null or lt.occupancy_end_date > p_boundary)
    order by lt.tenant_id
    for update
  loop
    if v_tenant.occupancy_start_date >= p_boundary then
      -- Future occupancy is cancelled, not historical occupancy; the immutable
      -- lease event retains the cancelled term before the row is removed.
      delete from public.lease_tenants where organization_id = p_organization_id
        and lease_id = p_lease_id and tenant_id = v_tenant.tenant_id;
      insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
        terms_snapshot, actor_membership_id)
      values (p_organization_id, p_lease_id, 'tenant_changed', null, null,
        jsonb_build_object('change', 'future_tenant_cancelled', 'tenant_id', v_tenant.tenant_id,
          'tenant_role', v_tenant.tenant_role, 'is_primary', v_tenant.is_primary,
          'occupancy_start_date', v_tenant.occupancy_start_date, 'occupancy_end_date', v_tenant.occupancy_end_date,
          'boundary', p_boundary), p_actor_membership_id);
    else
      update public.lease_tenants set occupancy_end_date = p_boundary
      where organization_id = p_organization_id and lease_id = p_lease_id and tenant_id = v_tenant.tenant_id;
      insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
        terms_snapshot, actor_membership_id)
      values (p_organization_id, p_lease_id, 'tenant_changed', null, null,
        jsonb_build_object('change', 'occupancy_closed', 'tenant_id', v_tenant.tenant_id,
          'tenant_role', v_tenant.tenant_role, 'is_primary', v_tenant.is_primary,
          'occupancy_start_date', v_tenant.occupancy_start_date,
          'previous_occupancy_end_date', v_tenant.occupancy_end_date, 'occupancy_end_date', p_boundary),
        p_actor_membership_id);
    end if;
  end loop;
end
$function$;

create function public.terminate_lease(
  p_organization_id uuid,
  p_lease_id uuid,
  p_terminated_on date,
  p_reason text default null
)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_unit_id uuid;
  v_actor_id uuid;
  v_lease public.leases%rowtype;
begin
  if auth.uid() is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_organization_id is null or p_lease_id is null then
    raise exception using errcode = '22023', message = 'lease identifiers are required';
  end if;
  if p_reason is not null and length(p_reason) > 500 then raise exception using errcode = '22023', message = 'reason is too long'; end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select unit_id into v_unit_id from public.leases where organization_id = p_organization_id and id = p_lease_id;
  if v_unit_id is null then raise exception using errcode = '22023', message = 'lease is unavailable'; end if;
  perform private.lock_lease_location(p_organization_id, v_unit_id, false);
  select * into v_lease from public.leases where organization_id = p_organization_id and id = p_lease_id for update;
  v_actor_id := private.lease_actor_membership_id(p_organization_id, v_unit_id);
  if v_actor_id is null then raise exception using errcode = '42501', message = 'lease permission for this property is required'; end if;
  if v_lease.status not in ('active', 'scheduled') then
    raise exception using errcode = '55000', message = 'only active or effective scheduled leases can be terminated';
  end if;
  if p_terminated_on is null then
    raise exception using errcode = '23514', message = 'termination date is outside the valid half-open lease range';
  end if;
  if v_lease.status = 'scheduled' then
    if p_terminated_on <> current_date or v_lease.start_date > current_date
       or (v_lease.end_date is not null and current_date >= v_lease.end_date) then
      raise exception using errcode = '23514', message = 'scheduled lease is not effective for same-day termination';
    end if;
    if (select count(*) from public.lease_tenants lt
        join public.tenants t on t.organization_id = lt.organization_id and t.id = lt.tenant_id
        where lt.organization_id = p_organization_id and lt.lease_id = p_lease_id
          and lt.is_primary and lt.tenant_role <> 'guarantor'
          and t.archived_at is null and t.status in ('prospect', 'active')
          and lt.occupancy_start_date <= current_date
          and (lt.occupancy_end_date is null or lt.occupancy_end_date > current_date)) <> 1 then
      raise exception using errcode = '23514', message = 'exactly one primary tenant must occupy the lease on activation';
    end if;
    -- E3's effective scheduled cancellation is one transaction: record the
    -- activation, close occupancy at today's exclusive boundary, then terminate.
    update public.leases set status = 'active', updated_at = clock_timestamp() where id = p_lease_id;
    insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
      terms_snapshot, actor_membership_id)
    values (p_organization_id, p_lease_id, 'activated', 'scheduled', 'active', '{}'::jsonb, v_actor_id);
    insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
    values (p_organization_id, auth.uid(), 'lease.activated', 'lease', p_lease_id,
      jsonb_build_object('activation_reason', 'same-day scheduled termination'));
  end if;
  if p_terminated_on > current_date or p_terminated_on <= v_lease.start_date
     or (v_lease.end_date is not null and p_terminated_on >= v_lease.end_date) then
    raise exception using errcode = '23514', message = 'termination date is outside the valid half-open lease range';
  end if;
  perform private.close_lease_occupancy(p_organization_id, p_lease_id, p_terminated_on, v_actor_id);
  update public.leases set status = 'terminated', terminated_on = p_terminated_on, updated_at = clock_timestamp()
  where id = p_lease_id;
  insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
    terms_snapshot, actor_membership_id, reason)
  values (p_organization_id, p_lease_id, 'terminated', 'active', 'terminated',
    jsonb_build_object('terminated_on', p_terminated_on), v_actor_id, nullif(btrim(p_reason), ''));
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id, data)
  values (p_organization_id, auth.uid(), 'lease.terminated', 'lease', p_lease_id,
    jsonb_build_object('terminated_on', p_terminated_on, 'reason', p_reason));
end
$function$;

create function public.end_lease(p_organization_id uuid, p_lease_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_unit_id uuid;
  v_actor_id uuid;
  v_lease public.leases%rowtype;
begin
  if auth.uid() is null then raise exception using errcode = '42501', message = 'authentication required'; end if;
  if p_organization_id is null or p_lease_id is null then
    raise exception using errcode = '22023', message = 'lease identifiers are required';
  end if;
  perform 1 from public.organizations where id = p_organization_id and archived_at is null for update;
  if not found then raise exception using errcode = '22023', message = 'organization is unavailable'; end if;
  select unit_id into v_unit_id from public.leases where organization_id = p_organization_id and id = p_lease_id;
  if v_unit_id is null then raise exception using errcode = '22023', message = 'lease is unavailable'; end if;
  perform private.lock_lease_location(p_organization_id, v_unit_id, false);
  select * into v_lease from public.leases where organization_id = p_organization_id and id = p_lease_id for update;
  v_actor_id := private.lease_actor_membership_id(p_organization_id, v_unit_id);
  if v_actor_id is null then raise exception using errcode = '42501', message = 'lease permission for this property is required'; end if;
  if v_lease.status <> 'active' or v_lease.end_date is null or v_lease.end_date > current_date then
    raise exception using errcode = '23514', message = 'lease has not reached its exclusive end date';
  end if;
  perform private.close_lease_occupancy(p_organization_id, p_lease_id, v_lease.end_date, v_actor_id);
  update public.leases set status = 'ended', updated_at = clock_timestamp() where id = p_lease_id;
  insert into public.lease_events (organization_id, lease_id, event_type, previous_status, new_status,
    terms_snapshot, actor_membership_id)
  values (p_organization_id, p_lease_id, 'ended', 'active', 'ended',
    jsonb_build_object('end_date', v_lease.end_date), v_actor_id);
  insert into public.audit_events (organization_id, actor_user_id, action, entity_kind, entity_id)
  values (p_organization_id, auth.uid(), 'lease.ended', 'lease', p_lease_id);
end
$function$;

-- Internal helpers have no client EXECUTE. Public RPCs are explicitly granted
-- only to authenticated users; no service_role table privileges are added.
revoke all on function private.authenticated_user_email() from public, anon, authenticated, service_role;
revoke all on function private.staff_can_manage_tenant_invitation(uuid, uuid, uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.lease_actor_membership_id(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function private.lock_lease_location(uuid, uuid, boolean) from public, anon, authenticated, service_role;
revoke all on function private.close_lease_occupancy(uuid, uuid, date, uuid) from public, anon, authenticated, service_role;
revoke all on function private.guard_staff_profile() from public, anon, authenticated, service_role;
revoke all on function private.guard_membership_staff_transition() from public, anon, authenticated, service_role;
revoke all on function private.guard_staff_assignment() from public, anon, authenticated, service_role;
revoke all on function private.close_staff_lifecycle(uuid, uuid, uuid, text) from public, anon, authenticated, service_role;

revoke all on function public.bootstrap_organization(text, text) from public, anon, authenticated, service_role;
revoke all on function public.create_organization_invitation(uuid, text, public.organization_role) from public, anon, authenticated, service_role;
revoke all on function public.revoke_organization_invitation(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.redeem_organization_invitation(text) from public, anon, authenticated, service_role;
revoke all on function public.set_organization_membership_status(uuid, uuid, public.membership_status, text) from public, anon, authenticated, service_role;
revoke all on function public.change_organization_membership_role(uuid, uuid, public.organization_role, text) from public, anon, authenticated, service_role;
revoke all on function public.transfer_organization_ownership(uuid, uuid, public.organization_role) from public, anon, authenticated, service_role;
revoke all on function public.create_tenant_invitation(uuid, uuid, uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.revoke_tenant_invitation(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.redeem_tenant_invitation(text) from public, anon, authenticated, service_role;
revoke all on function public.create_lease(uuid, uuid, date, date, bigint) from public, anon, authenticated, service_role;
revoke all on function public.add_lease_tenant(uuid, uuid, uuid, public.lease_tenant_role, boolean, date, date) from public, anon, authenticated, service_role;
revoke all on function public.schedule_lease(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.activate_lease(uuid, uuid) from public, anon, authenticated, service_role;
revoke all on function public.void_lease(uuid, uuid, text) from public, anon, authenticated, service_role;
revoke all on function public.terminate_lease(uuid, uuid, date, text) from public, anon, authenticated, service_role;
revoke all on function public.end_lease(uuid, uuid) from public, anon, authenticated, service_role;

grant execute on function public.bootstrap_organization(text, text) to authenticated;
grant execute on function public.create_organization_invitation(uuid, text, public.organization_role) to authenticated;
grant execute on function public.revoke_organization_invitation(uuid, uuid) to authenticated;
grant execute on function public.redeem_organization_invitation(text) to authenticated;
grant execute on function public.set_organization_membership_status(uuid, uuid, public.membership_status, text) to authenticated;
grant execute on function public.change_organization_membership_role(uuid, uuid, public.organization_role, text) to authenticated;
grant execute on function public.transfer_organization_ownership(uuid, uuid, public.organization_role) to authenticated;
grant execute on function public.create_tenant_invitation(uuid, uuid, uuid, text) to authenticated;
grant execute on function public.revoke_tenant_invitation(uuid, uuid) to authenticated;
grant execute on function public.redeem_tenant_invitation(text) to authenticated;
grant execute on function public.create_lease(uuid, uuid, date, date, bigint) to authenticated;
grant execute on function public.add_lease_tenant(uuid, uuid, uuid, public.lease_tenant_role, boolean, date, date) to authenticated;
grant execute on function public.schedule_lease(uuid, uuid) to authenticated;
grant execute on function public.activate_lease(uuid, uuid) to authenticated;
grant execute on function public.void_lease(uuid, uuid, text) to authenticated;
grant execute on function public.terminate_lease(uuid, uuid, date, text) to authenticated;
grant execute on function public.end_lease(uuid, uuid) to authenticated;

commit;
