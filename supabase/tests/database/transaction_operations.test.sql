begin;
select no_plan();

insert into auth.users (id, email, email_confirmed_at) values
  ('92000000-0000-4000-8000-000000000001', 'founder@example.test', now()),
  ('92000000-0000-4000-8000-000000000002', 'admin@example.test', now()),
  ('92000000-0000-4000-8000-000000000003', 'leasing@example.test', now()),
  ('92000000-0000-4000-8000-000000000004', 'invitee@example.test', now()),
  ('92000000-0000-4000-8000-000000000005', 'tenant-a@example.test', now()),
  ('92000000-0000-4000-8000-000000000006', 'tenant-b@example.test', now()),
  ('92000000-0000-4000-8000-000000000007', 'tenant-link@example.test', now()),
  ('92000000-0000-4000-8000-000000000008', 'second-admin@example.test', now()),
  ('92000000-0000-4000-8000-000000000009', 'org-b-owner@example.test', now()),
  ('92000000-0000-4000-8000-000000000010', 'expired-invitee@example.test', now()),
  ('92000000-0000-4000-8000-000000000011', 'second-owner@example.test', now()),
  ('92000000-0000-4000-8000-000000000012', 'removed-staff@example.test', now()),
  ('92000000-0000-4000-8000-000000000013', 'new-staff@example.test', now()),
  ('92000000-0000-4000-8000-000000000014', 'suspended-creator@example.test', now()),
  ('92000000-0000-4000-8000-000000000015', 'former-owner-target@example.test', now()),
  ('92000000-0000-4000-8000-000000000016', 'tenant-replacement@example.test', now()),
  ('92000000-0000-4000-8000-000000000017', 'unconfirmed@example.test', null),
  ('92000000-0000-4000-8000-000000000018', 'archived@example.test', now()),
  ('92000000-0000-4000-8000-000000000019', 'archived-organization@example.test', now()),
  ('92000000-0000-4000-8000-000000000020', 'staff-redeemer@example.test', now()),
  ('92000000-0000-4000-8000-000000000021', 'leasing-creator@example.test', now()),
  ('92000000-0000-4000-8000-000000000022', 'suspended-redeemer@example.test', now()),
  ('92000000-0000-4000-8000-000000000023', 'cancelled-redeemer@example.test', now()),
  ('92000000-0000-4000-8000-000000000024', 'removed-redeemer@example.test', now());
insert into auth.users (id, email, email_confirmed_at) values
  ('92000000-0000-4000-8000-000000000025', 'r22b-scope@example.test', now()),
  ('92000000-0000-4000-8000-000000000026', 'cancelled-lease-staff@example.test', now()),
  ('92000000-0000-4000-8000-000000000027', 'expired-lease-staff@example.test', now());

create temporary table e43_org_result (organization_id uuid);
create temporary table e43_invites (kind text primary key, invitation_id uuid, token text, expires_at timestamptz);
create temporary table e43_lease_result (kind text primary key, lease_id uuid);
create temporary table e43_membership_result (kind text primary key, membership_id uuid);
create temporary table e43_staff_lease (lease_id uuid);
create temporary table e43_tenant_invites (kind text primary key, invitation_id uuid, token text, expires_at timestamptz);
grant select, insert on e43_org_result, e43_invites, e43_lease_result, e43_membership_result to authenticated;
grant select, insert on e43_staff_lease to authenticated;
grant select, insert on e43_tenant_invites to authenticated;

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_org_result select public.bootstrap_organization('Estify Test Org', 'Founder');
reset role;

select is((select count(*)::integer from e43_org_result), 1, 'authenticated user can bootstrap one organization');
select ok((select created_by = '92000000-0000-4000-8000-000000000001' from public.organizations where id = (select organization_id from e43_org_result)),
  'bootstrap records the authenticated creator');
select ok((select display_name = 'Founder' from public.profiles where id = '92000000-0000-4000-8000-000000000001'),
  'bootstrap ensures the caller profile exists');
select ok(exists (select 1 from public.organization_memberships m
  where m.organization_id = (select organization_id from e43_org_result)
    and m.user_id = '92000000-0000-4000-8000-000000000001' and m.role = 'owner' and m.status = 'active'),
  'bootstrap atomically creates the authenticated caller as active owner');
select ok(exists (select 1 from public.organization_invitations i
  where i.organization_id = (select organization_id from e43_org_result)
    and i.purpose = 'bootstrap_owner' and i.status = 'redeemed'
    and i.redeemed_by = '92000000-0000-4000-8000-000000000001'),
  'bootstrap invitation is consumed inside the bootstrap transaction');
select is((select count(*)::integer from public.membership_events me
  where me.organization_id = (select organization_id from e43_org_result) and me.event_type = 'created'),
  1, 'bootstrap writes immutable membership history');
select is((select count(*)::integer from public.audit_events ae
  where ae.organization_id = (select organization_id from e43_org_result) and ae.action = 'organization.bootstrapped'),
  1, 'bootstrap writes an audit event');
set local role anon;
select throws_ok($$select public.bootstrap_organization('Anonymous organization')$$,
  '42501', null, 'anonymous callers cannot execute organization bootstrap');
reset role;

insert into public.organizations (id, name, created_by) values
  ('93000000-0000-4000-8000-000000000001', 'E43 Org B', '92000000-0000-4000-8000-000000000009');
insert into public.organization_memberships (id, organization_id, user_id, role, status) values
  ('94000000-0000-4000-8000-000000000001', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000002', 'admin', 'active'),
  ('94000000-0000-4000-8000-000000000002', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000003', 'staff', 'active'),
  ('94000000-0000-4000-8000-000000000003', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000008', 'admin', 'active'),
  ('94000000-0000-4000-8000-000000000004', '93000000-0000-4000-8000-000000000001', '92000000-0000-4000-8000-000000000009', 'owner', 'active'),
  ('94000000-0000-4000-8000-000000000005', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000011', 'owner', 'active'),
  ('94000000-0000-4000-8000-000000000006', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000012', 'staff', 'active'),
  ('94000000-0000-4000-8000-000000000007', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000021', 'staff', 'active'),
  ('94000000-0000-4000-8000-000000000008', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000026', 'staff', 'active'),
  ('94000000-0000-4000-8000-000000000009', (select organization_id from e43_org_result), '92000000-0000-4000-8000-000000000027', 'staff', 'active');
insert into public.staff_profiles (organization_id, membership_id, job_title) values
  ((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'Leasing specialist'),
  ((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000007', 'Leasing specialist'),
  ((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000008', 'Leasing specialist'),
  ((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000009', 'Leasing specialist');
insert into public.properties (id, organization_id, name, address, property_type) values
  ('95000000-0000-4000-8000-000000000001', (select organization_id from e43_org_result), 'Assigned property', '1 Test Way', 'residential'),
  ('95000000-0000-4000-8000-000000000002', (select organization_id from e43_org_result), 'Unassigned property', '2 Test Way', 'residential'),
  ('95000000-0000-4000-8000-000000000003', '93000000-0000-4000-8000-000000000001', 'Org B property', '3 Test Way', 'residential');
insert into public.units (id, organization_id, property_id, unit_code) values
  ('96000000-0000-4000-8000-000000000001', (select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', 'A-1'),
  ('96000000-0000-4000-8000-000000000002', (select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002', 'A-2'),
  ('96000000-0000-4000-8000-000000000003', '93000000-0000-4000-8000-000000000001', '95000000-0000-4000-8000-000000000003', 'B-1'),
  ('96000000-0000-4000-8000-000000000004', (select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002', 'A-3'),
  ('96000000-0000-4000-8000-000000000005', (select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002', 'A-4');
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001',
  '94000000-0000-4000-8000-000000000002', 'leasing');
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001',
  '94000000-0000-4000-8000-000000000007', 'leasing');
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001',
  '94000000-0000-4000-8000-000000000008', 'leasing', clock_timestamp() - interval '1 day');
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at, ends_at)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001',
  '94000000-0000-4000-8000-000000000009', 'leasing', clock_timestamp() - interval '3 days', clock_timestamp() - interval '1 day');
insert into public.staff_profiles (organization_id, membership_id, job_title) values
  ((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'Facilities staff');
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002',
  '94000000-0000-4000-8000-000000000006', 'maintenance');
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at, ends_at)
values
  ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000006', 'finance', clock_timestamp() - interval '1 day', clock_timestamp() + interval '1 day'),
  ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000006', 'leasing', clock_timestamp() + interval '2 days', clock_timestamp() + interval '3 days'),
  ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000006', 'read_only', clock_timestamp() - interval '3 days', clock_timestamp() - interval '2 days');

-- Profile lifecycle changes are not directly writable even by an owner.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select is((select count(*)::integer from private.authorization_scope where scope = 'property_profile'
  and organization_id = (select organization_id from e43_org_result)), 1,
  'active staff member starts with one authorized property scope');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$update public.staff_profiles set employment_status = 'inactive'
  where membership_id = '94000000-0000-4000-8000-000000000002'$$,
  '42501', 'permission denied for table staff_profiles', 'owner cannot directly deactivate a staff profile');
select throws_ok($$update public.staff_profiles set employment_status = 'active'
  where membership_id = '94000000-0000-4000-8000-000000000002'$$,
  '42501', 'permission denied for table staff_profiles', 'owner cannot directly reactivate a staff profile');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select is((select count(*)::integer from private.authorization_scope where scope = 'property_profile'
  and organization_id = (select organization_id from e43_org_result)), 1,
  'denied direct profile edits leave the original property authorization unchanged');
reset role;

insert into public.tenants (id, organization_id, full_name, normalized_email, status, archived_at, auth_user_id) values
  ('97000000-0000-4000-8000-000000000001', (select organization_id from e43_org_result), 'Tenant A', 'tenant-a@example.test', 'active', null, null),
  ('97000000-0000-4000-8000-000000000002', (select organization_id from e43_org_result), 'Tenant B', 'tenant-b@example.test', 'active', null, null),
  ('97000000-0000-4000-8000-000000000003', (select organization_id from e43_org_result), 'Linked Tenant', 'tenant-link@example.test', 'prospect', null, null),
  ('97000000-0000-4000-8000-000000000004', '93000000-0000-4000-8000-000000000001', 'Org B tenant', 'org-b-tenant@example.test', 'active', null, null),
  ('97000000-0000-4000-8000-000000000005', (select organization_id from e43_org_result), 'Replacement Tenant', 'tenant-replacement@example.test', 'prospect', null, null),
  ('97000000-0000-4000-8000-000000000006', (select organization_id from e43_org_result), 'Archived Tenant', 'archived@example.test', 'archived', now(), null),
  ('97000000-0000-4000-8000-000000000007', (select organization_id from e43_org_result), 'Already Linked Tenant', 'tenant-b@example.test', 'active', null, '92000000-0000-4000-8000-000000000006'),
  ('97000000-0000-4000-8000-000000000008', (select organization_id from e43_org_result), 'Unconfirmed Tenant', 'unconfirmed@example.test', 'prospect', null, null),
  ('97000000-0000-4000-8000-000000000009', (select organization_id from e43_org_result), 'Staff Linked Tenant', 'staff-redeemer@example.test', 'prospect', null, null),
  ('97000000-0000-4000-8000-000000000010', (select organization_id from e43_org_result), 'Suspended Creator Tenant', 'suspended-redeemer@example.test', 'prospect', null, null),
  ('97000000-0000-4000-8000-000000000011', (select organization_id from e43_org_result), 'Cancelled Creator Tenant', 'cancelled-redeemer@example.test', 'prospect', null, null),
  ('97000000-0000-4000-8000-000000000012', (select organization_id from e43_org_result), 'Removed Creator Tenant', 'removed-redeemer@example.test', 'prospect', null, null),
  ('97000000-0000-4000-8000-000000000013', (select organization_id from e43_org_result), 'Invitation Scope Tenant', 'r22b-scope@example.test', 'prospect', null, null);

-- These draft lease associations are trusted property relationships created by
-- the controlled lease layer; they do not grant tenants active lease access.
insert into public.leases (id, organization_id, unit_id, start_date, end_date, status, rent_minor) values
  ('98000000-0000-4000-8000-000000000001', (select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000001', current_date - 10, current_date + 30, 'draft', 100000),
  ('98000000-0000-4000-8000-000000000002', (select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000002', current_date - 10, current_date + 30, 'draft', 100000);
insert into public.lease_tenants (organization_id, lease_id, tenant_id, is_primary, occupancy_start_date, occupancy_end_date) values
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000001', '97000000-0000-4000-8000-000000000005', true, current_date - 10, current_date + 30),
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000001', '97000000-0000-4000-8000-000000000009', false, current_date - 10, current_date + 30),
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000001', '97000000-0000-4000-8000-000000000010', false, current_date - 10, current_date + 30),
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000001', '97000000-0000-4000-8000-000000000011', false, current_date - 10, current_date + 30),
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000001', '97000000-0000-4000-8000-000000000012', false, current_date - 10, current_date + 30),
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000002', '97000000-0000-4000-8000-000000000002', true, current_date - 10, current_date + 30),
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000001', '97000000-0000-4000-8000-000000000013', false, current_date - 10, current_date + 30),
  -- This tenant has legitimate lease history at both properties, while the
  -- leasing staff member remains assigned only to Property A.
  ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000002', '97000000-0000-4000-8000-000000000013', false, current_date - 10, current_date + 30);

-- Owner/admin invitation creation, role limits, digest-only storage, and redemption.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_invites select 'member', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), ' Invitee@Example.Test ', 'admin');
insert into e43_invites select 'admin_only', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'owner-only-admin@example.test', 'admin');
insert into e43_invites select 'unconfirmed_email', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'unconfirmed@example.test', 'staff');
select throws_ok(
  $$select * from public.create_organization_invitation('93000000-0000-4000-8000-000000000001', 'x@example.test', 'staff')$$,
  '42501', 'owner or admin authorization required', 'caller cannot create an invitation in another organization'
);
select lives_ok(
  $$select * from public.create_organization_invitation((select organization_id from e43_org_result), 'staff-invite@example.test', 'staff')$$,
  'owner may invite staff'
);
insert into e43_invites select 'normal_staff', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'new-staff@example.test', 'staff');
select throws_ok(
  $$select * from public.create_organization_invitation((select organization_id from e43_org_result), 'bad-role@example.test', 'owner')$$,
  '42501', 'only admin or staff membership invitations are allowed', 'owner role cannot be issued through ordinary invitations'
);
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000013', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000013","role":"authenticated"}', true);
insert into e43_membership_result select 'normal_staff', public.redeem_organization_invitation(token)
from e43_invites where kind = 'normal_staff';
reset role;
select ok(exists (select 1 from public.staff_profiles where organization_id = (select organization_id from e43_org_result)
  and membership_id = (select membership_id from e43_membership_result where kind = 'normal_staff') and employment_status = 'active'),
  'normal staff invitation redemption creates an active staff profile');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000013', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000013","role":"authenticated"}', true);
select throws_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'removed', 'unauthorized')$$,
  '42501', 'owner or admin authorization required', 'staff cannot remove another membership');
reset role;
select ok(not exists (select 1 from public.organization_invitations i join e43_invites e on e.invitation_id = i.id
  where i.token_digest = e.token), 'only a digest, never the redemption token, is stored');

update public.organization_invitations set expires_at = clock_timestamp() - interval '1 minute'
where id = (select invitation_id from e43_invites where kind = 'admin_only');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
insert into e43_invites select 'admin_staff', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'another-staff@example.test', 'staff');
insert into e43_invites select 'admin_creator_staff', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'suspended-creator@example.test', 'staff');
select throws_ok($$select public.revoke_organization_invitation((select organization_id from e43_org_result),
  (select invitation_id from e43_invites where kind = 'admin_only'))$$,
  '42501', 'administrators cannot manage administrator invitations',
  'administrator cannot revoke an owner-only administrator invitation');
select is((select count(*)::integer from public.organization_invitations where target_role = 'admin'
  and organization_id = (select organization_id from e43_org_result)), 0,
  'administrator cannot read owner-only administrator invitations');
select throws_ok(
  $$select * from public.create_organization_invitation((select organization_id from e43_org_result), 'another-admin@example.test', 'admin')$$,
  '42501', 'admins may invite staff only', 'admin cannot invite an administrator'
);
select throws_ok($$select * from public.create_organization_invitation((select organization_id from e43_org_result),
  'owner-only-admin@example.test', 'staff')$$,
  '42501', 'invitation operation is unavailable', 'admin cannot expire or replace an owner-only administrator invitation');
reset role;
select is((select status::text from public.organization_invitations where id =
  (select invitation_id from e43_invites where kind = 'admin_only')), 'pending',
  'unauthorized replacement leaves protected expired invitation history unchanged');
select is((select count(*)::integer from public.audit_events where action = 'organization.invitation_expired'
  and entity_id = (select invitation_id from e43_invites where kind = 'admin_only')), 0,
  'unauthorized administrator replacement writes no expiration audit event');

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000001', 'suspended', 'creator authorization test');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000014', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000014","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'admin_creator_staff'))$$,
  '42501', 'invitation creator is no longer authorized for this role', 'suspended admin cannot authorize a new staff member');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000001', 'active', 'restore creator');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000010', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000010","role":"authenticated"}', true);
select throws_ok(
  $$select public.redeem_organization_invitation((select token from e43_invites where kind = 'member'))$$,
  '42501', 'invitation email does not match authenticated identity', 'invitation redemption is bound to the confirmed Auth email'
);
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000004', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000004","role":"authenticated"}', true);
insert into e43_membership_result select 'invitee', public.redeem_organization_invitation(token)
from e43_invites where kind = 'member';
select is((select role::text from public.organization_memberships where id = (select membership_id from e43_membership_result where kind = 'invitee')),
  'admin', 'matching confirmed identity redeems invitation into its target role');
select throws_ok(
  $$select public.redeem_organization_invitation((select token from e43_invites where kind = 'member'))$$,
  '22023', 'invitation is expired or unavailable', 'redeemed invitation cannot create a duplicate membership'
);
reset role;
select is((select count(*)::integer from public.membership_events where membership_id =
  (select membership_id from e43_membership_result where kind = 'invitee') and event_type = 'created'),
  1, 'invitation redemption records membership history');
select is((select status::text from public.organization_invitations where id =
  (select invitation_id from e43_invites where kind = 'member')), 'redeemed', 'invitation redemption consumes invitation atomically');

-- Revoked and expired invitations cannot be redeemed.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_invites select 'revoked', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'tenant-link@example.test', 'staff');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
select public.revoke_organization_invitation((select organization_id from e43_org_result),
  (select invitation_id from e43_invites where kind = 'revoked'));
reset role;
select is((select status::text from public.organization_invitations where id =
  (select invitation_id from e43_invites where kind = 'revoked')), 'revoked', 'administrator can revoke a staff invitation');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000007', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000007","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'revoked'))$$,
  '22023', 'invitation is expired or unavailable', 'revoked organization invitation cannot be redeemed');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_invites select 'revoked_replacement', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'tenant-link@example.test', 'staff');
select is((select count(*)::integer from public.organization_invitations
  where organization_id = (select organization_id from e43_org_result)
    and target_email = 'tenant-link@example.test' and status = 'pending'), 1,
  'revoked organization invitation history permits a new pending invitation');
reset role;

with expired as (
  insert into public.organization_invitations (organization_id, target_email, target_role, purpose, token_digest,
    status, expires_at, created_by_membership_id)
  values ((select organization_id from e43_org_result), 'expired-invitee@example.test', 'staff', 'member',
    encode(extensions.digest(convert_to('expired-test-token-value-0123456789', 'UTF8'), 'sha256'), 'hex'),
    'pending', clock_timestamp() - interval '1 minute', '94000000-0000-4000-8000-000000000001')
  returning id
)
insert into e43_invites(kind, invitation_id, token, expires_at)
select 'old_expired', id, 'expired-test-token-value-0123456789', clock_timestamp() - interval '1 minute' from expired;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000010', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000010","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation('expired-test-token-value-0123456789')$$,
  '22023', 'invitation is expired or unavailable', 'expired organization invitation cannot be redeemed');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_invites select 'expired_replacement', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), ' EXPIRED-INVITEE@example.test ', 'staff');
select is((select status::text from public.organization_invitations
  where id = (select invitation_id from e43_invites where kind = 'old_expired')),
  'expired', 'replacement transitions stale pending organization invitation to expired');
select throws_ok($$select * from public.create_organization_invitation((select organization_id from e43_org_result), 'expired-invitee@example.test', 'staff')$$,
  '23505', 'an unexpired organization invitation already exists', 'duplicate unexpired organization invitation is rejected');
select is((select target_email from public.organization_invitations where id =
  (select invitation_id from e43_invites where kind = 'expired_replacement')),
  'expired-invitee@example.test', 'replacement email is normalized before persistence');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000010', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000010","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation('expired-test-token-value-0123456789')$$,
  '22023', 'invitation is expired or unavailable', 'old token cannot redeem the replacement invitation');
reset role;
select is((select count(*)::integer from public.audit_events where action = 'organization.invitation_expired'
  and entity_id = (select invitation_id from e43_invites where kind = 'old_expired')), 1,
  'organization invitation expiration is audited atomically with replacement');
select ok((select old_invite.token <> replacement.token from e43_invites old_invite, e43_invites replacement
  where old_invite.kind = 'old_expired' and replacement.kind = 'expired_replacement'),
  'replacement never reuses the previous redemption token');

-- A creator who loses sufficient authority cannot redeem an already-issued invite.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000011', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000011","role":"authenticated"}', true);
insert into e43_invites select 'former_owner_creator', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'former-owner-target@example.test', 'admin');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000005', 'admin', 'creator demotion test');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000015', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000015","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'former_owner_creator'))$$,
  '42501', 'invitation creator is no longer authorized for this role', 'demoted owner cannot authorize an admin invitation');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000005', 'owner', 'restore owner');
reset role;

-- Archived organizations cannot be joined with an otherwise valid invitation.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000009', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000009","role":"authenticated"}', true);
insert into e43_invites select 'archived_org', invitation_id, redemption_token, expires_at
from public.create_organization_invitation('93000000-0000-4000-8000-000000000001', 'archived-organization@example.test', 'staff');
reset role;
update public.organizations set archived_at = clock_timestamp() where id = '93000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000019', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000019","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'archived_org'))$$,
  '22023', 'invitation is invalid', 'archived organization invitation cannot be redeemed');
reset role;
update public.organizations set archived_at = null where id = '93000000-0000-4000-8000-000000000001';

-- Removing an already-suspended owner must remain possible while another
-- active owner exists; the last-owner invariant concerns the active set.
insert into public.organization_memberships (id, organization_id, user_id, role, status)
values ('94000000-0000-4000-8000-000000000010', '93000000-0000-4000-8000-000000000001',
  '92000000-0000-4000-8000-000000000018', 'owner', 'active');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000009', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000009","role":"authenticated"}', true);
select lives_ok($$select public.set_organization_membership_status('93000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000010', 'suspended', 'suspend secondary owner')$$,
  'owner can suspend another owner while the first owner remains active');
select lives_ok($$select public.set_organization_membership_status('93000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000010', 'removed', 'remove suspended owner')$$,
  'owner can remove an already-suspended owner while another active owner remains');
select is((select count(*)::integer from public.organization_memberships where organization_id = '93000000-0000-4000-8000-000000000001' and role = 'owner' and status = 'active'),
  1, 'removing a suspended owner preserves the remaining active owner');
select is((select status::text from public.organization_memberships where id = '94000000-0000-4000-8000-000000000010'),
  'removed', 'suspended owner removal is persisted as historical membership state');
reset role;

-- Membership suspension/reactivation, role authorization, and staff history transitions.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'suspended', 'leave')$$,
  'owner can suspend staff');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select is((select count(*)::integer from private.authorization_scope where scope = 'property_profile' and organization_id = (select organization_id from e43_org_result)),
  0, 'suspended staff membership has no property authorization scope');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'active', 'returned')$$,
  'owner can reactivate suspended staff');
select throws_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result),
  (select id from public.organization_memberships where user_id = auth.uid()), 'suspended', 'self')$$,
  '42501', 'self membership lifecycle changes are not allowed', 'sole owner cannot suspend its own membership');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
select lives_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'suspended', 'admin action')$$,
  'admin may suspend staff');
select lives_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'active', 'admin action')$$,
  'admin may reactivate staff');
reset role;
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001',
  '94000000-0000-4000-8000-000000000002', 'leasing');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
select throws_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000003', 'suspended', 'role boundary')$$,
  '42501', 'admins may manage staff memberships only', 'admin cannot suspend another admin');
select throws_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000005', 'removed', 'role boundary')$$,
  '42501', 'admins may manage staff memberships only', 'admin cannot remove an owner');
select throws_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000003', 'removed', 'role boundary')$$,
  '42501', 'admins may manage staff memberships only', 'admin cannot remove another administrator');
reset role;

-- Staff suspension/removal closes assignment access but preserves history.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'admin', 'promotion')$$,
  'owner can promote a staff member with historical assignments');
reset role;
select is((select role::text from public.organization_memberships where id = '94000000-0000-4000-8000-000000000006'),
  'admin', 'staff promotion changes organization role');
select is((select employment_status::text from public.staff_profiles where organization_id = (select organization_id from e43_org_result) and membership_id = '94000000-0000-4000-8000-000000000006'),
  'inactive', 'promotion retains but deactivates the staff profile');
select is((select count(*)::integer from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000006' and property_id = '95000000-0000-4000-8000-000000000002' and ends_at is null),
  1, 'promotion retains the original open-ended assignment interval and records cancellation separately');
select is((select count(*)::integer from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000006' and cancelled_at is not null),
  3, 'promotion cancels open-ended, currently effective, and future assignments');
select is((select count(*)::integer from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000006' and ends_at < clock_timestamp() and cancelled_at is null),
  1, 'promotion preserves naturally ended assignment history');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000012', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000012","role":"authenticated"}', true);
select is((select count(*)::integer from private.authorization_scope where scope = 'property_profile' and organization_id = (select organization_id from e43_org_result)),
  0, 'historical profile and closed assignment do not grant promoted admin staff scope');
reset role;
select throws_ok($$insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
  values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000006', 'maintenance')$$,
  '23514', 'active property assignment requires an active staff membership and profile',
  'promoted administrator cannot receive an active staff assignment');
select throws_ok($$insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at, ends_at)
  values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000006', 'maintenance', clock_timestamp() - interval '1 hour', clock_timestamp() + interval '1 hour')$$,
  '23514', 'active property assignment requires an active staff membership and profile',
  'ineligible admin cannot receive a currently effective bounded assignment');
select throws_ok($$insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at, ends_at)
  values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000006', 'maintenance', clock_timestamp() + interval '1 day', clock_timestamp() + interval '2 days')$$,
  '23514', 'active property assignment requires an active staff membership and profile',
  'ineligible admin cannot receive a future bounded assignment');
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at, ends_at)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000006', 'maintenance', clock_timestamp() - interval '3 days', clock_timestamp() - interval '2 days');
select throws_ok($$update public.property_staff_assignments set ends_at = clock_timestamp() + interval '1 day'
  where membership_id = '94000000-0000-4000-8000-000000000006' and permission_profile = 'maintenance' and cancelled_at is null and ends_at < clock_timestamp()$$,
  '23514', 'active property assignment requires an active staff membership and profile',
  'updating a historical bounded assignment into the future rechecks eligibility');
select throws_ok($$update public.property_staff_assignments set permission_profile = 'leasing'
  where membership_id = '94000000-0000-4000-8000-000000000006' and cancelled_at is not null$$,
  '55000', 'cancelled staff assignments are immutable; create a new assignment',
  'cancelled assignment cannot be edited to restore obsolete permissions');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$update public.property_staff_assignments set cancelled_at = null
  where membership_id = '94000000-0000-4000-8000-000000000006' and cancelled_at is not null$$,
  '42501', 'permission denied for table property_staff_assignments', 'client cannot clear a cancellation timestamp');
select throws_ok($$update public.property_staff_assignments set permission_profile = 'leasing'
  where membership_id = '94000000-0000-4000-8000-000000000006' and cancelled_at is not null$$,
  '42501', 'permission denied for table property_staff_assignments', 'client cannot edit cancelled assignment fields');
select throws_ok($$delete from public.property_staff_assignments
  where membership_id = '94000000-0000-4000-8000-000000000006' and cancelled_at is not null$$,
  '42501', 'permission denied for table property_staff_assignments', 'client cannot delete cancelled assignment history');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'staff', 'returned to staff')$$,
  'owner can return an administrator to staff');
reset role;
select is((select employment_status::text from public.staff_profiles where organization_id = (select organization_id from e43_org_result) and membership_id = '94000000-0000-4000-8000-000000000006'),
  'active', 'returning to staff reactivates the existing profile');
select is((select count(*)::integer from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000006' and cancelled_at is null and (ends_at is null or ends_at > clock_timestamp())),
  0, 'returning to staff does not restore closed property assignments');
select is((select count(*)::integer from private.authorization_scope where scope = 'property_profile' and organization_id = (select organization_id from e43_org_result)),
  0, 'reactivated staff profile does not restore cancelled or historical assignments');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'owner', 'staff promotion')$$,
  'owner can promote an existing staff membership to owner');
select lives_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'staff', 'owner returns to staff')$$,
  'owner can demote another owner to staff while a different active owner remains');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.transfer_organization_ownership((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'admin')$$,
  'ownership transfer may promote an eligible staff member');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000012', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000012","role":"authenticated"}', true);
select lives_ok($$select public.transfer_organization_ownership((select organization_id from e43_org_result), (select id from public.organization_memberships where user_id = '92000000-0000-4000-8000-000000000001'), 'admin')$$,
  'new staff-origin owner can transfer ownership back to an active administrator');
reset role;
select is((select role::text from public.organization_memberships where id = '94000000-0000-4000-8000-000000000006'),
  'admin', 'staff-origin owner is demoted atomically after transfer');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'staff', 'restore staff role')$$,
  'owner can return a former staff member to staff after ownership transfer');
reset role;
select is((select count(*)::integer from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000006' and cancelled_at is null and (ends_at is null or ends_at > clock_timestamp())),
  0, 'ownership transfer and return do not reopen historical assignments');
select throws_ok($$insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
  values ('93000000-0000-4000-8000-000000000001', '95000000-0000-4000-8000-000000000003', '94000000-0000-4000-8000-000000000006', 'maintenance')$$,
  '23514', 'active property assignment requires an active staff membership and profile',
  'staff assignment with an invalid cross-organization membership is rejected');

-- Removed memberships cannot be restored through the ordinary status RPC;
-- a fresh, owner-issued invitation may reactivate them under a permitted role.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'removed', 'departure')$$,
  'owner can remove a staff membership');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000012', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000012","role":"authenticated"}', true);
select is((select count(*)::integer from private.authorization_scope where organization_id = (select organization_id from e43_org_result)
  and scope in ('org_admin', 'property_profile')), 0, 'removed membership loses organization and staff authorization scopes');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000006', 'active', 'direct return')$$,
  '55000', 'removed memberships require a fresh invitation', 'removed membership cannot be directly reactivated');
select throws_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result),
  (select id from public.organization_memberships where organization_id = (select organization_id from e43_org_result) and user_id = '92000000-0000-4000-8000-000000000001'), 'removed', 'self remove')$$,
  '42501', 'self membership lifecycle changes are not allowed', 'owner cannot remove its own membership');
insert into e43_invites select 'removed_reinvite', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'removed-staff@example.test', 'admin');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000012', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000012","role":"authenticated"}', true);
select lives_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'removed_reinvite'))$$,
  'removed staff membership can redeem a fresh owner-issued invitation under a different permitted role');
reset role;
select is((select role::text from public.organization_memberships where id = '94000000-0000-4000-8000-000000000006'),
  'admin', 'fresh invitation changes removed staff membership to admin');
select ok((select employment_status::text = 'inactive' from public.staff_profiles where membership_id = '94000000-0000-4000-8000-000000000006'),
  'removed staff profile history remains inactive after reinvitation as admin');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000012', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000012","role":"authenticated"}', true);
select is((select count(*)::integer from private.authorization_scope where scope = 'property_profile' and organization_id = (select organization_id from e43_org_result)),
  0, 'removed and reinvited membership does not inherit old staff property access');
reset role;

-- An unresolved maintenance assignment blocks transition without partial writes.
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at, ends_at)
values
  ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002', '94000000-0000-4000-8000-000000000002', 'maintenance', clock_timestamp() - interval '1 day', clock_timestamp() + interval '1 day'),
  ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002', '94000000-0000-4000-8000-000000000002', 'maintenance', clock_timestamp() - interval '3 days', clock_timestamp() - interval '2 days');
insert into public.maintenance_requests (organization_id, property_id, created_by_membership_id,
  assigned_assignment_id, title, description)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002',
  '94000000-0000-4000-8000-000000000001',
  (select id from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000002' and property_id = '95000000-0000-4000-8000-000000000002' and ends_at > clock_timestamp()),
  'Bounded task', 'Must be reassigned first'),
  ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000002',
  '94000000-0000-4000-8000-000000000001',
  (select id from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000002' and property_id = '95000000-0000-4000-8000-000000000002' and ends_at < clock_timestamp()),
  'Historical task', 'Must be reconciled even though its assignment ended');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'admin', 'blocked')$$,
  '55000', 'unresolved maintenance requests must be reassigned before this staff transition',
  'unresolved maintenance assignment prevents promotion');
reset role;
select is((select role::text from public.organization_memberships where id = '94000000-0000-4000-8000-000000000002'),
  'staff', 'blocked promotion rolls back membership role');
select is((select employment_status::text from public.staff_profiles where membership_id = '94000000-0000-4000-8000-000000000002'),
  'active', 'blocked promotion rolls back profile mutation');
select ok(exists (select 1 from public.property_staff_assignments where membership_id = '94000000-0000-4000-8000-000000000002'
  and cancelled_at is null and (ends_at is null or ends_at > clock_timestamp())),
  'blocked promotion rolls back assignment cancellation');

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000001', 'owner', 'promoted')$$,
  'owner can promote an active admin to owner');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select throws_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000002', 'owner', null)$$,
  '42501', 'owner authorization required', 'staff cannot escalate itself or another member');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select public.transfer_organization_ownership((select organization_id from e43_org_result),
  '94000000-0000-4000-8000-000000000003', 'admin');
reset role;
select ok(exists (select 1 from public.organization_memberships where id = '94000000-0000-4000-8000-000000000003' and role = 'owner' and status = 'active'),
  'ownership transfer promotes target');
select ok(exists (select 1 from public.organization_memberships where user_id = '92000000-0000-4000-8000-000000000001' and role = 'admin' and status = 'active'),
  'ownership transfer demotes the initiating owner atomically');
select is((select count(*)::integer from public.membership_events where event_type = 'role_changed'
  and membership_id in ('94000000-0000-4000-8000-000000000001', '94000000-0000-4000-8000-000000000003',
    (select id from public.organization_memberships where user_id = '92000000-0000-4000-8000-000000000001'))),
  5, 'promotion and transfer append membership role events');

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select throws_ok($$select public.change_organization_membership_role((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000001', null, 'null role')$$,
  '22023', 'membership role is invalid', 'null membership role is rejected explicitly');
select throws_ok($$select public.transfer_organization_ownership((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000001', null)$$,
  '22023', 'transferring owner role must become admin or staff', 'null post-transfer role is rejected explicitly');
reset role;

-- E3 permits a removed former owner to accept a fresh invitation as a member.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select lives_ok($$select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000005', 'removed', 'former owner departure')$$,
  'owner can remove another owner while an active owner remains');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
insert into e43_invites select 'former_owner', invitation_id, redemption_token, expires_at
from public.create_organization_invitation((select organization_id from e43_org_result), 'second-owner@example.test', 'staff');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000001', 'suspended', 'creator validation for removed member');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000011', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000011","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'former_owner'))$$,
  '42501', 'invitation creator is no longer authorized for this role', 'removed former owner cannot redeem when the staff-invitation creator is suspended');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select public.set_organization_membership_status((select organization_id from e43_org_result), '94000000-0000-4000-8000-000000000001', 'active', 'restore invitation creator');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000011', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000011","role":"authenticated"}', true);
select lives_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'former_owner'))$$,
  'removed former owner can redeem a fresh staff invitation after creator authorization is restored');
reset role;
select ok(exists (select 1 from public.organization_memberships where id = '94000000-0000-4000-8000-000000000005' and role = 'staff' and status = 'active'),
  'former owner reactivation applies the fresh invitation role');

-- Tenant invitation creation is scoped to owners/admins and assigned leasing staff.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000002', '95000000-0000-4000-8000-000000000001', 'tenant-b@example.test')$$,
  '42501', 'leasing tenant and property authorization required', 'leasing staff cannot pair a property A assignment with a tenant associated to property B');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000008', '95000000-0000-4000-8000-000000000001', 'unconfirmed@example.test')$$,
  '42501', 'leasing tenant and property authorization required', 'leasing staff cannot invite an unassociated prospective tenant');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000002', '95000000-0000-4000-8000-000000000003', 'tenant-b@example.test')$$,
  '22023', 'property is unavailable', 'cross-organization property reference is rejected');
reset role;
select is((select count(*)::integer from public.tenant_invitations where tenant_id in
  ('97000000-0000-4000-8000-000000000002', '97000000-0000-4000-8000-000000000008')), 0,
  'denied staff invitation attempts create no invitation rows');
select is((select count(*)::integer from public.audit_events where action = 'tenant.invitation_created'
  and (data->>'tenant_id') in ('97000000-0000-4000-8000-000000000002', '97000000-0000-4000-8000-000000000008')), 0,
  'denied staff invitation attempts create no audit events');

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_tenant_invites select 'linked_tenant', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000003', '95000000-0000-4000-8000-000000000001', ' TENANT-LINK@example.test ');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000003', '95000000-0000-4000-8000-000000000001', 'tenant-link@example.test')$$,
  '23505', 'an unexpired tenant invitation already exists', 'duplicate unexpired tenant invitation is rejected');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000007', '95000000-0000-4000-8000-000000000001', 'already-linked@example.test')$$,
  '23505', 'tenant identity is already linked', 'already-linked tenant cannot receive an invitation');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000004', '95000000-0000-4000-8000-000000000001', 'org-b-tenant@example.test')$$,
  '22023', 'tenant identity is unavailable', 'cross-organization tenant cannot be invited');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000006', '95000000-0000-4000-8000-000000000001', 'archived@example.test')$$,
  '22023', 'tenant identity is unavailable', 'archived tenant cannot be invited');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005', '95000000-0000-4000-8000-000000000001', 'wrong@example.test')$$,
  '42501', 'invitation email does not match tenant identity', 'tenant target email must match the normalized tenant identity');
select throws_ok($$insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
  values ((select organization_id from e43_org_result),'97000000-0000-4000-8000-000000000005','95000000-0000-4000-8000-000000000001','tenant-replacement@example.test','digest','pending',now()+interval '1 day','94000000-0000-4000-8000-000000000001')$$,
  '42501', 'permission denied for table tenant_invitations', 'direct tenant invitation insert is denied');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
insert into e43_tenant_invites select 'admin_created', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005', '95000000-0000-4000-8000-000000000001', 'tenant-replacement@example.test');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select is(public.revoke_tenant_invitation((select organization_id from e43_org_result),
  (select invitation_id from e43_tenant_invites where kind = 'admin_created'))::text, 'revoked',
  'administrator may create tenant invitations and owner may revoke them');
select throws_ok($$select public.revoke_tenant_invitation('93000000-0000-4000-8000-000000000001',
  (select invitation_id from e43_tenant_invites where kind = 'admin_created'))$$,
  '42501', 'active organization authorization required', 'cross-organization tenant invitation revocation is denied');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
insert into e43_tenant_invites select 'leasing_created', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005', '95000000-0000-4000-8000-000000000001', 'tenant-replacement@example.test');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000021', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000021","role":"authenticated"}', true);
insert into e43_tenant_invites select 'staff_valid', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000009', '95000000-0000-4000-8000-000000000001', 'staff-redeemer@example.test');
insert into e43_tenant_invites select 'suspended_creator', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000010', '95000000-0000-4000-8000-000000000001', 'suspended-redeemer@example.test');
insert into e43_tenant_invites select 'cancelled_creator', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000011', '95000000-0000-4000-8000-000000000001', 'cancelled-redeemer@example.test');
insert into e43_tenant_invites select 'removed_creator', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000012', '95000000-0000-4000-8000-000000000001', 'removed-redeemer@example.test');
reset role;

-- Owner/admin invitation remains redeemable before a lease exists, but the
-- property recorded on every invitation must still be eligible at redemption.
update public.properties set archived_at = clock_timestamp() where id = '95000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000020', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000020","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'staff_valid'))$$,
  '22023', 'tenant invitation property is unavailable', 'archived property prevents tenant invitation redemption');
reset role;
update public.properties set archived_at = null where id = '95000000-0000-4000-8000-000000000001';
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000020', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000020","role":"authenticated"}', true);
select is(public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'staff_valid')),
  '97000000-0000-4000-8000-000000000009'::uuid,
  'tenant without organization membership can redeem a valid staff-created invitation');
select is((select count(*)::integer from public.organization_memberships where user_id = auth.uid()), 0,
  'staff-created tenant redemption creates no organization membership');
reset role;

-- Creator authorization uses the invitation's persisted membership, not the
-- redeeming tenant's identity or permissions.
update public.property_staff_assignments set cancelled_at = clock_timestamp()
where organization_id = (select organization_id from e43_org_result)
  and membership_id = '94000000-0000-4000-8000-000000000007';
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000023', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000023","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'cancelled_creator'))$$,
  '42501', 'tenant invitation creator is no longer authorized', 'cancelled creator assignment cannot authorize redemption');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select public.set_organization_membership_status((select organization_id from e43_org_result),
  '94000000-0000-4000-8000-000000000007', 'suspended', 'creator permission revalidation');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000022', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000022","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'suspended_creator'))$$,
  '42501', 'tenant invitation creator is no longer active', 'suspended staff creator cannot authorize redemption');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select public.set_organization_membership_status((select organization_id from e43_org_result),
  '94000000-0000-4000-8000-000000000007', 'active', 'creator permission revalidation');
reset role;
insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile, starts_at)
values ((select organization_id from e43_org_result), '95000000-0000-4000-8000-000000000001',
  '94000000-0000-4000-8000-000000000007', 'leasing', clock_timestamp() + interval '1 day');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000022', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000022","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'suspended_creator'))$$,
  '42501', 'tenant invitation creator is no longer authorized', 'future leasing assignment cannot authorize redemption');
reset role;
update public.property_staff_assignments set starts_at = clock_timestamp() - interval '2 days',
  ends_at = clock_timestamp() - interval '1 day'
where organization_id = (select organization_id from e43_org_result)
  and membership_id = '94000000-0000-4000-8000-000000000007' and cancelled_at is null;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000022', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000022","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'suspended_creator'))$$,
  '42501', 'tenant invitation creator is no longer authorized', 'expired leasing assignment cannot authorize redemption');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select public.change_organization_membership_role((select organization_id from e43_org_result),
  '94000000-0000-4000-8000-000000000007', 'admin', 'tenant invitation creator promotion');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000022', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000022","role":"authenticated"}', true);
select is(public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'suspended_creator')),
  '97000000-0000-4000-8000-000000000010'::uuid,
  'promoted active admin creator retains organization-wide tenant invitation authority');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select public.change_organization_membership_role((select organization_id from e43_org_result),
  '94000000-0000-4000-8000-000000000007', 'staff', 'tenant invitation creator demotion');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000024', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000024","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'removed_creator'))$$,
  '42501', 'tenant invitation creator is no longer authorized', 'demoted staff without current leasing assignment cannot authorize redemption');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select public.set_organization_membership_status((select organization_id from e43_org_result),
  '94000000-0000-4000-8000-000000000007', 'removed', 'tenant invitation creator removal');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000024', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000024","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'removed_creator'))$$,
  '42501', 'tenant invitation creator is no longer active', 'removed staff creator cannot authorize redemption');
reset role;
select is((select status::text from public.tenant_invitations where id =
  (select invitation_id from e43_tenant_invites where kind = 'removed_creator')), 'pending',
  'failed tenant redemption leaves invitation pending');
select ok(not exists (select 1 from public.tenants where id = '97000000-0000-4000-8000-000000000012' and auth_user_id is not null),
  'failed creator authorization does not link tenant identity');

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000017', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000017","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation((select token from e43_invites where kind = 'unconfirmed_email'))$$,
  '42501', 'confirmed email required', 'organization redemption requires a confirmed authenticated email');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000010', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000010","role":"authenticated"}', true);
select throws_ok($$select public.redeem_organization_invitation('nonexistent-organization-token-value-0123456789')$$,
  '22023', 'invitation is invalid', 'unknown organization invitation token is rejected');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000013', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000013","role":"authenticated"}', true);
select throws_ok($$select public.revoke_tenant_invitation((select organization_id from e43_org_result),
  (select invitation_id from e43_tenant_invites where kind = 'leasing_created'))$$,
  '42501', 'tenant invitation authorization required', 'unassigned staff cannot revoke tenant invitation');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select is(public.revoke_tenant_invitation((select organization_id from e43_org_result),
  (select invitation_id from e43_tenant_invites where kind = 'leasing_created'))::text, 'revoked',
  'assigned leasing staff may revoke its property tenant invitation');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_tenant_invites select 'leasing_revoked', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005', '95000000-0000-4000-8000-000000000001', 'tenant-replacement@example.test');
select is(public.revoke_tenant_invitation((select organization_id from e43_org_result),
  (select invitation_id from e43_tenant_invites where kind = 'leasing_revoked'))::text, 'revoked',
  'owner can revoke a pending tenant invitation created by staff');
insert into e43_tenant_invites select 'revoked_replacement', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005', '95000000-0000-4000-8000-000000000001', 'tenant-replacement@example.test');
reset role;
update public.tenant_invitations set expires_at = clock_timestamp() - interval '1 minute'
where id = (select invitation_id from e43_tenant_invites where kind = 'revoked_replacement');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_tenant_invites select 'expired_replacement', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005', '95000000-0000-4000-8000-000000000001', ' TENANT-REPLACEMENT@example.test ');
select is((select status::text from public.tenant_invitations where id =
  (select invitation_id from e43_tenant_invites where kind = 'revoked_replacement')), 'expired',
  'expired tenant invitation status is persisted before replacement');
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005','95000000-0000-4000-8000-000000000001','tenant-replacement@example.test')$$,
  '23505', 'an unexpired tenant invitation already exists', 'second live tenant invite is rejected');
select is((select count(*)::integer from public.tenant_invitations where tenant_id = '97000000-0000-4000-8000-000000000005' and status = 'pending'), 1,
  'tenant replacement preserves historical rows and one pending invitation');
reset role;
select ok(not exists (select 1 from public.tenant_invitations i join e43_tenant_invites e on e.invitation_id = i.id
  where i.token_digest = e.token), 'tenant invitation stores only token digests');
select is((select count(*)::integer from public.audit_events where action = 'tenant.invitation_expired'
  and entity_id = (select invitation_id from e43_tenant_invites where kind = 'revoked_replacement')), 1,
  'tenant invitation expiration is audited atomically with replacement');

-- Leasing staff may only expire/replacement-mutate invitations within the
-- persisted tenant/property scope of every stale invitation affected.
with created as (
  insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
  values ((select organization_id from e43_org_result),'97000000-0000-4000-8000-000000000002','95000000-0000-4000-8000-000000000002',
    'r22b-scope@example.test',encode(extensions.digest(convert_to('r22b-email-scope-stale-token','UTF8'),'sha256'),'hex'),
    'pending',clock_timestamp()-interval '1 minute','94000000-0000-4000-8000-000000000001') returning id, expires_at
)
insert into e43_tenant_invites select 'email_scope_stale', id, null, expires_at from created;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000013','95000000-0000-4000-8000-000000000001','r22b-scope@example.test')$$,
  '42501', 'tenant invitation replacement unavailable', 'leasing staff cannot expire an unauthorized invitation through a matching target email');
reset role;
select is((select status::text from public.tenant_invitations where id =
  (select invitation_id from e43_tenant_invites where kind = 'email_scope_stale')), 'pending',
  'matching-email denial preserves the unrelated pending invitation');
select is((select count(*)::integer from public.audit_events where action = 'tenant.invitation_expired'
  and entity_id = (select invitation_id from e43_tenant_invites where kind = 'email_scope_stale')), 0,
  'matching-email denial writes no expiration audit event');

update public.tenant_invitations set status = 'revoked', updated_at = clock_timestamp()
where id = (select invitation_id from e43_tenant_invites where kind = 'email_scope_stale');
with created as (
  insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
  values ((select organization_id from e43_org_result),'97000000-0000-4000-8000-000000000013','95000000-0000-4000-8000-000000000002',
    'r22b-scope@example.test',encode(extensions.digest(convert_to('r22b-tenant-property-stale-token','UTF8'),'sha256'),'hex'),
    'pending',clock_timestamp()-interval '1 minute','94000000-0000-4000-8000-000000000001') returning id, expires_at
)
insert into e43_tenant_invites select 'tenant_other_property_stale', id, null, expires_at from created;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000013','95000000-0000-4000-8000-000000000001','r22b-scope@example.test')$$,
  '42501', 'tenant invitation replacement unavailable', 'leasing staff cannot expire the same tenant invitation scoped to another property');
reset role;
select is((select status::text from public.tenant_invitations where id =
  (select invitation_id from e43_tenant_invites where kind = 'tenant_other_property_stale')), 'pending',
  'same-tenant other-property denial preserves the pending invitation');
select is((select count(*)::integer from public.audit_events where action = 'tenant.invitation_expired'
  and entity_id = (select invitation_id from e43_tenant_invites where kind = 'tenant_other_property_stale')), 0,
  'same-tenant other-property denial writes no expiration audit event');

update public.tenant_invitations set status = 'revoked', updated_at = clock_timestamp()
where id = (select invitation_id from e43_tenant_invites where kind = 'tenant_other_property_stale');
with created as (
  insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
  values ((select organization_id from e43_org_result),'97000000-0000-4000-8000-000000000013','95000000-0000-4000-8000-000000000001',
    'r22b-scope@example.test',encode(extensions.digest(convert_to('r22b-authorized-stale-token','UTF8'),'sha256'),'hex'),
    'pending',clock_timestamp()-interval '1 minute','94000000-0000-4000-8000-000000000001') returning id, expires_at
)
insert into e43_tenant_invites select 'staff_authorized_stale', id, null, expires_at from created;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
insert into e43_tenant_invites select 'staff_authorized_replacement', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000013','95000000-0000-4000-8000-000000000001','r22b-scope@example.test');
reset role;
select is((select status::text from public.tenant_invitations where id =
  (select invitation_id from e43_tenant_invites where kind = 'staff_authorized_stale')), 'expired',
  'leasing staff can replace a stale invitation within its authorized property scope');
select is((select count(*)::integer from public.audit_events where action = 'tenant.invitation_expired'
  and entity_id = (select invitation_id from e43_tenant_invites where kind = 'staff_authorized_stale')), 1,
  'authorized staff replacement records the expiration audit event');

update public.tenant_invitations set status = 'revoked', updated_at = clock_timestamp()
where id = (select invitation_id from e43_tenant_invites where kind = 'staff_authorized_replacement');
with created as (
  insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
  values ((select organization_id from e43_org_result),'97000000-0000-4000-8000-000000000002','95000000-0000-4000-8000-000000000002',
    'tenant-b@example.test',encode(extensions.digest(convert_to('r22b-admin-stale-token','UTF8'),'sha256'),'hex'),
    'pending',clock_timestamp()-interval '1 minute','94000000-0000-4000-8000-000000000001') returning id, expires_at
)
insert into e43_tenant_invites select 'admin_authorized_stale', id, null, expires_at from created;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
insert into e43_tenant_invites select 'admin_authorized_replacement', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000002','95000000-0000-4000-8000-000000000002','tenant-b@example.test');
reset role;
select is((select status::text from public.tenant_invitations where id =
  (select invitation_id from e43_tenant_invites where kind = 'admin_authorized_stale')), 'expired',
  'administrator can replace a stale tenant invitation organization-wide');
select is((select count(*)::integer from public.audit_events where action = 'tenant.invitation_expired'
  and entity_id = (select invitation_id from e43_tenant_invites where kind = 'admin_authorized_stale')), 1,
  'administrator replacement preserves the expiration audit event');
update public.tenant_invitations set status = 'revoked', updated_at = clock_timestamp()
where id = (select invitation_id from e43_tenant_invites where kind = 'admin_authorized_replacement');

insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
values ((select organization_id from e43_org_result),'97000000-0000-4000-8000-000000000006','95000000-0000-4000-8000-000000000001',
  'archived@example.test',encode(extensions.digest(convert_to('archived-tenant-token-value-0123456789','UTF8'),'sha256'),'hex'),
  'pending',clock_timestamp()+interval '1 day','94000000-0000-4000-8000-000000000001'),
 ((select organization_id from e43_org_result),'97000000-0000-4000-8000-000000000007','95000000-0000-4000-8000-000000000001',
  'tenant-b@example.test',encode(extensions.digest(convert_to('linked-tenant-token-value-0123456789','UTF8'),'sha256'),'hex'),
  'pending',clock_timestamp()+interval '1 day','94000000-0000-4000-8000-000000000001');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000018', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000018","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation('archived-tenant-token-value-0123456789')$$,
  '22023', 'tenant identity is unavailable', 'archived tenant invitation cannot be redeemed');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000006', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000006","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation('linked-tenant-token-value-0123456789')$$,
  '23505', 'tenant identity is already linked', 'already-linked tenant identity cannot be redeemed again');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
insert into e43_tenant_invites select 'unconfirmed_tenant', invitation_id, redemption_token, expires_at
from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000008', '95000000-0000-4000-8000-000000000001', 'unconfirmed@example.test');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000005', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000005","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'linked_tenant'))$$,
  '42501', 'invitation email does not match authenticated identity', 'tenant redemption requires the matching confirmed Auth email');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000017', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000017","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'unconfirmed_tenant'))$$,
  '42501', 'confirmed email required', 'tenant redemption requires a confirmed Auth email');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000005', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000005","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation('nonexistent-tenant-token-value-0123456789')$$,
  '22023', 'invitation is invalid', 'unknown tenant invitation token is rejected');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000016', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000016","role":"authenticated"}', true);
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'revoked_replacement'))$$,
  '22023', 'invitation is expired or unavailable', 'previous tenant token cannot redeem its replacement');
reset role;

-- Tenant redemption links only the invited identity and never creates membership.
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000007', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000007","role":"authenticated"}', true);
select is(public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'linked_tenant')), '97000000-0000-4000-8000-000000000003'::uuid,
  'tenant invitation redemption links the existing tenant identity');
select is((select count(*)::integer from public.organization_memberships where user_id = auth.uid()), 0,
  'tenant invitation does not create organization membership');
select is((select count(*)::integer from public.lease_tenants where tenant_id = '97000000-0000-4000-8000-000000000003'), 0,
  'owner/admin-invited tenant receives no lease access before a lease association exists');
select throws_ok($$select public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'linked_tenant'))$$,
  '22023', 'invitation is expired or unavailable', 'tenant invitation redemption is one-time');
reset role;
select is((select count(*)::integer from public.audit_events where action = 'tenant.invitation_redeemed'
  and entity_id = '97000000-0000-4000-8000-000000000003'), 1, 'tenant redemption writes an audit event');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000016', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000016","role":"authenticated"}', true);
select is(public.redeem_tenant_invitation((select token from e43_tenant_invites where kind = 'expired_replacement')),
  '97000000-0000-4000-8000-000000000005'::uuid, 'fresh tenant invitation can be redeemed without an existing lease');
select is((select count(*)::integer from public.organization_memberships where user_id = auth.uid()), 0,
  'tenant invitation redemption does not create an organization membership');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select * from public.create_tenant_invitation((select organization_id from e43_org_result),
  '97000000-0000-4000-8000-000000000005','95000000-0000-4000-8000-000000000001','tenant-replacement@example.test')$$,
  '23505', 'tenant identity is already linked', 'linked tenant identity cannot be reinvited');
reset role;

-- Lease authorization, same-organization checks, joint tenants, lifecycle and overlap guard.
create temporary table e43_new_lease (lease_id uuid);
create temporary table e43_guarantor_lease (lease_id uuid);
grant select, insert on e43_new_lease to authenticated;
grant select, insert on e43_guarantor_lease to authenticated;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.create_lease(null, '96000000-0000-4000-8000-000000000001', current_date, current_date + 5, 1000)$$,
  '22023', 'lease terms are invalid', 'lease creation rejects a null organization argument');
insert into e43_new_lease select public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000001', current_date - 10, current_date + 30, 12500000);
insert into e43_lease_result values ('primary', (select lease_id from e43_new_lease));
select throws_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_new_lease), '97000000-0000-4000-8000-000000000001', 'tenant', null, current_date, null)$$,
  '22023', 'lease tenant arguments are required', 'lease tenant insertion rejects a null primary flag');
select throws_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_new_lease), '97000000-0000-4000-8000-000000000001', 'guarantor', true, current_date, null)$$,
  '23514', 'a guarantor cannot be the primary tenant', 'a guarantor cannot be marked as primary through the RPC');
select lives_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_new_lease), '97000000-0000-4000-8000-000000000001', 'tenant', true, current_date - 10, null)$$,
  'lease can add a primary tenant and clamp open occupancy to the lease end');
select lives_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_new_lease), '97000000-0000-4000-8000-000000000002', 'co_tenant', false, current_date - 5, current_date + 10)$$,
  'lease supports an additional joint tenant');
select throws_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_new_lease), '97000000-0000-4000-8000-000000000004', 'tenant', false, current_date, null)$$,
  '22023', 'tenant is unavailable in this organization', 'lease cannot attach a tenant from another organization');
insert into e43_guarantor_lease select public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000002', current_date - 5, current_date + 15, 500000);
select lives_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease), '97000000-0000-4000-8000-000000000003', 'guarantor', false, current_date - 5, null)$$,
  'guarantor may be linked as a non-primary lease party');
select throws_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease), '97000000-0000-4000-8000-000000000002', 'guarantor', true, current_date - 5, null)$$,
  '23514', 'a guarantor cannot be the primary tenant', 'guarantor cannot be made primary by lease tenant RPC');
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease))$$,
  '23514', 'exactly one primary tenant must occupy the lease on activation', 'guarantor alone cannot satisfy activation primary-occupancy requirements');
select is((select status::text from public.leases where id = (select lease_id from e43_guarantor_lease)), 'draft',
  'failed guarantor-only activation rolls the lease state back');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_guarantor_lease) and event_type = 'scheduled'), 0,
  'failed guarantor-only activation writes no partial schedule event');
reset role;
select throws_ok($$insert into public.lease_tenants (organization_id,lease_id,tenant_id,tenant_role,is_primary,occupancy_start_date)
  values ((select organization_id from e43_org_result),(select lease_id from e43_guarantor_lease),'97000000-0000-4000-8000-000000000002','guarantor',true,current_date)$$,
  '23514', 'new row for relation "lease_tenants" violates check constraint "lease_tenants_guarantor_not_primary_ck"',
  'database constraint also rejects direct guarantor-primary rows');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease))$$,
  'E3 permits scheduling before a primary tenant is required for activation');
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease))$$,
  '23514', 'exactly one primary tenant must occupy the lease on activation', 'scheduled guarantor-only lease still cannot activate');
select lives_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease), '97000000-0000-4000-8000-000000000001', 'tenant', true, current_date - 5, null)$$,
  'scheduled lease can receive its primary tenant before activation');
select lives_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease))$$,
  'eligible primary plus guarantor can activate a scheduled lease');
select public.terminate_lease((select organization_id from e43_org_result), (select lease_id from e43_guarantor_lease), current_date, 'finish guarantor fixture');
reset role;
select is((select count(*)::integer from public.lease_tenants where lease_id = (select lease_id from e43_guarantor_lease)
  and tenant_role = 'guarantor' and not is_primary), 1, 'guarantor remains a non-primary historical lease party');

-- Expired and cancelled leasing assignments cannot authorize lease writes.
update public.property_staff_assignments set cancelled_at = clock_timestamp()
where organization_id = (select organization_id from e43_org_result)
  and membership_id = '94000000-0000-4000-8000-000000000008';
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000026', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000026","role":"authenticated"}', true);
select throws_ok($$select public.create_lease((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000001', current_date, current_date + 5, 1000)$$,
  '42501', 'lease permission for this property is required', 'cancelled leasing assignment cannot authorize lease creation');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000027', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000027","role":"authenticated"}', true);
select throws_ok($$select public.create_lease((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000001', current_date, current_date + 5, 1000)$$,
  '42501', 'lease permission for this property is required', 'expired leasing assignment cannot authorize lease creation');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
reset role;
select is(private.lease_actor_membership_id((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000002'), null::uuid,
  'leasing authorization helper does not grant access to an unassigned property');
set local role authenticated;
insert into e43_staff_lease select public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000001', current_date, current_date + 5, 2500000);
select lives_ok($$select public.void_lease((select organization_id from e43_org_result), (select lease_id from e43_staff_lease), 'draft correction')$$,
  'assigned leasing staff can void an uncommitted draft lease');
select throws_ok($$select public.create_lease((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000002', current_date, current_date + 5, 1000)$$,
  '42501', 'lease permission for this property is required', 'leasing staff cannot create leases outside assigned properties');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_new_lease));
select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_new_lease));
insert into e43_lease_result values ('overlap', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000001', current_date, current_date + 20, 12000000));
select throws_ok($$select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'overlap'))$$,
  '23P01', null, 'overlapping committed lease schedule is rejected by the exclusion constraint');
insert into e43_lease_result values ('adjacent', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000001', current_date + 30, current_date + 45, 12000000));
select lives_ok($$select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'adjacent'))$$,
  'adjacent half-open lease ranges are permitted');
select throws_ok($$insert into public.leases (organization_id, unit_id, start_date, rent_minor) values ((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000001', current_date, 1000)$$,
  '42501', 'permission denied for table leases', 'authenticated clients cannot bypass lease RPCs with direct writes');
select throws_ok($$update public.organization_memberships set role = 'owner' where id = '94000000-0000-4000-8000-000000000002'$$,
  '42501', 'permission denied for table organization_memberships', 'authenticated clients cannot bypass membership transaction RPCs');
select throws_ok($$insert into public.lease_tenants (organization_id, lease_id, tenant_id, occupancy_start_date) values ((select organization_id from e43_org_result), (select lease_id from e43_new_lease), '97000000-0000-4000-8000-000000000002', current_date)$$,
  '42501', 'permission denied for table lease_tenants', 'authenticated clients cannot bypass lease tenant RPCs');
select throws_ok($$select public.create_lease((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000003', current_date, current_date + 5, 1000)$$,
  '22023', 'unit is unavailable', 'lease creation cannot reference a unit in another organization');
reset role;
select is((select status::text from public.leases where id = (select lease_id from e43_staff_lease)), 'void',
  'void operation preserves the canceled lease row');
select ok(exists (select 1 from public.lease_events where lease_id = (select lease_id from e43_staff_lease) and event_type = 'voided'),
  'void operation appends its immutable lease event');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_staff_lease))$$,
  '55000', 'only draft leases can be scheduled', 'void lease cannot be reopened by scheduling');
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_staff_lease))$$,
  '55000', 'only draft or scheduled leases can be activated', 'void lease cannot be reopened by activation');
reset role;
select is((select status::text from public.leases where id = (select lease_id from e43_new_lease)), 'active', 'lease activation commits the lifecycle state');
select is((select count(*)::integer from public.lease_tenants where lease_id = (select lease_id from e43_new_lease)), 2,
  'joint occupancy records are preserved');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_new_lease)
  and event_type in ('created', 'tenant_changed', 'scheduled', 'activated')), 5,
  'lease creation, occupancy changes and transitions each append immutable events');

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.schedule_lease(null, (select lease_id from e43_new_lease))$$,
  '22023', 'lease identifiers are required', 'schedule rejects a null organization argument');
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), null)$$,
  '22023', 'lease identifiers are required', 'activation rejects a null lease argument');

-- Activation must be within the half-open lease range; failed transitions
-- leave no scheduled state or event behind.
insert into e43_lease_result values ('future', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000004', current_date + 5, current_date + 15, 300000));
select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'future'),
  '97000000-0000-4000-8000-000000000009', 'tenant', true, current_date + 5, null);
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'future'))$$,
  '23514', 'lease is outside its active date range', 'future draft lease cannot activate before its start date');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'future')), 'draft',
  'failed early activation rolls status back to draft');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_lease_result where kind = 'future') and event_type = 'scheduled'), 0,
  'failed early activation writes no partial schedule event');
select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'future'));
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'future'))$$,
  '23514', 'lease is outside its active date range', 'future scheduled lease cannot activate before its start date');
select lives_ok($$select public.void_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'future'), 'cancel before occupancy')$$,
  'future scheduled lease may be voided before its effective date');

-- A draft range that has already elapsed cannot be newly scheduled.
insert into e43_lease_result values ('elapsed_draft', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000004', current_date - 20, current_date - 10, 300000));
select throws_ok($$select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'elapsed_draft'))$$,
  '23514', 'an elapsed lease range cannot be scheduled', 'expired draft lease range cannot be newly scheduled');
select lives_ok($$select public.void_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'elapsed_draft'), 'never-effective proposal')$$,
  'elapsed draft can be voided without reserving a past lease range');
insert into e43_lease_result values ('exclusive_end', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000004', current_date - 5, current_date, 300000));
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'exclusive_end'))$$,
  '23514', 'lease is outside its active date range', 'activation is rejected at the exclusive lease end date');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'exclusive_end')), 'draft',
  'exclusive-end activation failure rolls the lifecycle state back');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_lease_result where kind = 'exclusive_end') and event_type = 'scheduled'), 0,
  'exclusive-end activation failure writes no partial schedule event');
select public.void_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'exclusive_end'), 'past effective range');
insert into e43_lease_result values ('expired_scheduled', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000004', current_date - 20, current_date - 10, 300000));
reset role;
update public.leases set status = 'scheduled'
where id = (select lease_id from e43_lease_result where kind = 'expired_scheduled');
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.void_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'expired_scheduled'), 'scheduled range elapsed without activation')$$,
  'a never-activated scheduled lease whose full range elapsed can be closed as void');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'expired_scheduled')), 'void',
  'elapsed scheduled lease no longer remains stuck or reserves its unit');

insert into e43_lease_result values ('open_ended', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000002', current_date, null, 350000));
select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'open_ended'),
  '97000000-0000-4000-8000-000000000001', 'tenant', true, current_date, null);
select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'open_ended'));
select throws_ok($$select public.end_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'open_ended'))$$,
  '23514', 'lease has not reached its exclusive end date', 'open-ended lease cannot naturally end without a contractual end date');
select throws_ok($$select public.terminate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'open_ended'), current_date, 'invalid start boundary')$$,
  '23514', 'termination date is outside the valid half-open lease range', 'termination boundary must be after the lease start');
select throws_ok($$select public.terminate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'open_ended'), null, 'missing boundary')$$,
  '23514', 'termination date is outside the valid half-open lease range', 'termination explicitly rejects a null boundary');
select throws_ok($$select public.terminate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'open_ended'), current_date + 1, 'future boundary')$$,
  '23514', 'termination date is outside the valid half-open lease range', 'termination cannot be recorded in the future');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'open_ended')), 'active',
  'invalid ending and termination attempts leave the open lease active');

insert into e43_lease_result values ('scheduled_termination', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000005', current_date - 5, current_date + 10, 350000));
select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'scheduled_termination'));
select throws_ok($$select public.terminate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'scheduled_termination'), current_date, 'missing primary')$$,
  '23514', 'exactly one primary tenant must occupy the lease on activation', 'scheduled lease termination requires a valid primary occupant');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'scheduled_termination')), 'scheduled',
  'failed scheduled termination leaves the lease scheduled');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_lease_result where kind = 'scheduled_termination') and event_type in ('activated', 'terminated')), 0,
  'failed scheduled termination creates no partial lifecycle events');
select is((select count(*)::integer from public.audit_events where entity_id = (select lease_id from e43_lease_result where kind = 'scheduled_termination') and action in ('lease.activated', 'lease.terminated')), 0,
  'failed scheduled termination creates no partial audit events');
select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'scheduled_termination'),
  '97000000-0000-4000-8000-000000000001', 'tenant', true, current_date - 5, null);
select lives_ok($$select public.terminate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'scheduled_termination'), current_date, 'same-day move-out')$$,
  'effective scheduled lease can be activated and terminated atomically on the same day');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'scheduled_termination')), 'terminated',
  'same-day scheduled termination reaches terminal state');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_lease_result where kind = 'scheduled_termination') and event_type = 'activated'), 1,
  'same-day scheduled termination records one activation event');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_lease_result where kind = 'scheduled_termination') and event_type = 'terminated'), 1,
  'same-day scheduled termination records one termination event');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_new_lease),
  '97000000-0000-4000-8000-000000000003', 'co_tenant', false, current_date - 8, current_date - 2)$$,
  'previously completed occupancy can be retained before lease closure');
select lives_ok($$select public.add_lease_tenant((select organization_id from e43_org_result), (select lease_id from e43_new_lease),
  '97000000-0000-4000-8000-000000000013', 'co_tenant', false, current_date + 2, null)$$,
  'future tenant occupancy can be recorded for an active lease');
update public.properties set archived_at = clock_timestamp() where id = '95000000-0000-4000-8000-000000000001';
update public.units set archived_at = clock_timestamp() where id = '96000000-0000-4000-8000-000000000001';
select public.terminate_lease((select organization_id from e43_org_result), (select lease_id from e43_new_lease), current_date, 'move out');
reset role;
update public.properties set archived_at = null where id = '95000000-0000-4000-8000-000000000001';
update public.units set archived_at = null where id = '96000000-0000-4000-8000-000000000001';
select is((select status::text from public.leases where id = (select lease_id from e43_new_lease)), 'terminated', 'active lease can be terminated at a valid exclusive boundary');
select is((select count(*)::integer from public.lease_tenants where lease_id = (select lease_id from e43_new_lease)
  and occupancy_end_date = current_date), 2, 'termination closes current tenant occupancy at its half-open boundary');
select is((select occupancy_end_date from public.lease_tenants where lease_id = (select lease_id from e43_new_lease)
  and tenant_id = '97000000-0000-4000-8000-000000000003'), current_date - 2,
  'completed occupancy remains unchanged by later lease closure');
select is((select count(*)::integer from public.lease_tenants where lease_id = (select lease_id from e43_new_lease)
  and tenant_id = '97000000-0000-4000-8000-000000000013'), 0,
  'future occupancy is removed when the lease terminates before its start');
select ok(exists(select 1 from public.lease_events where lease_id = (select lease_id from e43_new_lease)
  and event_type = 'tenant_changed' and terms_snapshot->>'change' = 'future_tenant_cancelled'
  and terms_snapshot->>'tenant_id' = '97000000-0000-4000-8000-000000000013'
  and terms_snapshot->>'occupancy_start_date' = (current_date + 2)::text),
  'future occupancy cancellation preserves the original row values in an immutable event');
select ok(exists (select 1 from public.lease_events where lease_id = (select lease_id from e43_new_lease)
  and event_type = 'terminated' and new_status = 'terminated'), 'termination preserves an immutable lifecycle event');
select ok(exists (select 1 from public.audit_events where action = 'lease.terminated'
  and entity_id = (select lease_id from e43_new_lease)), 'lease termination writes an audit event');

set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_new_lease))$$,
  '55000', 'only draft or scheduled leases can be activated', 'terminated lease cannot be reopened');
select throws_ok($$select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_new_lease))$$,
  '55000', 'only draft leases can be scheduled', 'terminated lease cannot be rescheduled');
select throws_ok($$select public.void_lease((select organization_id from e43_org_result), (select lease_id from e43_new_lease), 'reopen')$$,
  '55000', 'only draft or scheduled leases can be voided', 'terminated lease cannot be voided or reopened');
select throws_ok($$select public.end_lease((select organization_id from e43_org_result), (select lease_id from e43_new_lease))$$,
  '23514', 'lease has not reached its exclusive end date', 'terminated lease cannot naturally end a second time');

-- Location archival blocks lease creation/scheduling/activation, while close
-- operations remain available for already-existing lease history.
insert into e43_lease_result values ('archival', public.create_lease((select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000002', current_date + 60, current_date + 70, 400000));
update public.properties set archived_at = clock_timestamp() where id = '95000000-0000-4000-8000-000000000002';
select throws_ok($$select public.create_lease((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000002', current_date + 80, current_date + 90, 400000)$$,
  '22023', 'property is unavailable', 'archived property cannot receive a new lease');
select throws_ok($$select public.schedule_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'archival'))$$,
  '22023', 'property is unavailable', 'archived property cannot receive a newly scheduled obligation');
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'archival'))$$,
  '22023', 'property is unavailable', 'archived property cannot activate a lease');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'archival')), 'draft',
  'archived-property denials preserve the draft lease');
reset role;
update public.properties set archived_at = null where id = '95000000-0000-4000-8000-000000000002';
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
update public.units set archived_at = clock_timestamp() where id = '96000000-0000-4000-8000-000000000002';
select throws_ok($$select public.create_lease((select organization_id from e43_org_result), '96000000-0000-4000-8000-000000000002', current_date + 80, current_date + 90, 400000)$$,
  '22023', 'unit is unavailable', 'archived unit cannot receive a new lease');
select throws_ok($$select public.activate_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'archival'))$$,
  '22023', 'unit is unavailable', 'archived unit cannot activate a lease');
select lives_ok($$select public.void_lease((select organization_id from e43_org_result), (select lease_id from e43_lease_result where kind = 'archival'), 'cancel while unit archived')$$,
  'voiding an uncommitted draft remains possible after unit archival');
reset role;
update public.units set archived_at = null where id = '96000000-0000-4000-8000-000000000002';
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'archival')), 'void',
  'archived-unit cancellation preserves the lease row as history');

-- A naturally ended lease remains closable on archived property/unit rows.
insert into public.leases (id, organization_id, unit_id, start_date, end_date, status, rent_minor)
values ('98000000-0000-4000-8000-000000000004', (select organization_id from e43_org_result),
  '96000000-0000-4000-8000-000000000004', current_date - 10, current_date, 'active', 425000);
insert into public.lease_tenants (organization_id, lease_id, tenant_id, tenant_role, is_primary, occupancy_start_date, occupancy_end_date)
values ((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000004',
  '97000000-0000-4000-8000-000000000005', 'tenant', true, current_date - 10, current_date - 2);
update public.properties set archived_at = clock_timestamp() where id = '95000000-0000-4000-8000-000000000002';
update public.units set archived_at = clock_timestamp() where id = '96000000-0000-4000-8000-000000000004';
set local role authenticated;
select set_config('request.jwt.claim.sub', '92000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"92000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select lives_ok($$select public.end_lease((select organization_id from e43_org_result), '98000000-0000-4000-8000-000000000004')$$,
  'natural lease end remains possible after its property and unit are archived');
reset role;
select is((select status::text from public.leases where id = '98000000-0000-4000-8000-000000000004'), 'ended',
  'archived-location natural end transitions to ended');
select is((select occupancy_end_date from public.lease_tenants where lease_id = '98000000-0000-4000-8000-000000000004'
  and tenant_id = '97000000-0000-4000-8000-000000000005'), current_date - 2,
  'already completed occupancy is preserved unchanged through natural lease end');

reset role;
reset role;

-- Transactional failure leaves neither partial membership nor partial lease state.
select is((select count(*)::integer from public.membership_events me
  where me.organization_id = (select organization_id from e43_org_result)
    and me.membership_id = '94000000-0000-4000-8000-000000000002' and me.event_type = 'role_changed'),
  0, 'failed role escalation creates no membership event');
select is((select status::text from public.leases where id = (select lease_id from e43_lease_result where kind = 'overlap')),
  'draft', 'failed overlapping schedule leaves lease draft unchanged');
select is((select count(*)::integer from public.lease_events where lease_id = (select lease_id from e43_lease_result where kind = 'overlap')
  and event_type = 'scheduled'), 0, 'failed overlap rolls back its would-be event');

select * from finish();
rollback;
