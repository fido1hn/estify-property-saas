begin;
select no_plan();

-- Disposable identity and domain fixtures. All assertions below run as
-- authenticated after installing a test JWT subject, never as service_role.
insert into auth.users (id) values
  ('00000000-0000-4000-8000-000000000001'), ('00000000-0000-4000-8000-000000000002'),
  ('00000000-0000-4000-8000-000000000003'), ('00000000-0000-4000-8000-000000000004'),
  ('00000000-0000-4000-8000-000000000005'), ('00000000-0000-4000-8000-000000000006'),
  ('00000000-0000-4000-8000-000000000007'), ('00000000-0000-4000-8000-000000000008'),
  ('00000000-0000-4000-8000-000000000009'), ('00000000-0000-4000-8000-000000000010'),
  ('00000000-0000-4000-8000-000000000011'), ('00000000-0000-4000-8000-000000000012'),
  ('00000000-0000-4000-8000-000000000013'), ('00000000-0000-4000-8000-000000000014'),
  ('00000000-0000-4000-8000-000000000015'), ('00000000-0000-4000-8000-000000000016');

insert into public.organizations (id, name) values
  ('10000000-0000-4000-8000-000000000001', 'RLS Org A'),
  ('10000000-0000-4000-8000-000000000002', 'RLS Org B');

insert into public.profiles (id, display_name) values
  ('00000000-0000-4000-8000-000000000001', 'Owner A'),
  ('00000000-0000-4000-8000-000000000002', 'Admin A');

insert into public.organization_memberships (id, organization_id, user_id, role) values
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000001', 'owner'),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000002', 'admin'),
  ('20000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000004', 'staff'),
  ('20000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000005', 'staff'),
  ('20000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000006', 'staff'),
  ('20000000-0000-4000-8000-000000000007', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000007', 'staff'),
  ('20000000-0000-4000-8000-000000000008', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000008', 'staff'),
  ('20000000-0000-4000-8000-000000000009', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000009', 'staff'),
  ('20000000-0000-4000-8000-000000000016', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000016', 'staff'),
  ('20000000-0000-4000-8000-000000000011', '10000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000003', 'owner');

insert into public.staff_profiles (organization_id, membership_id, job_title) values
  ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000004', 'Chief Everything Officer'),
  ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000005', 'Electrician'),
  ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000006', 'Manager'),
  ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000007', 'Cleaner'),
  ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000008', 'Assistant'),
  ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000009', 'Unassigned staff'),
  ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000016', 'Other read-only staff');

insert into public.properties (id, organization_id, name, address, property_type) values
  ('30000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'Org A assigned property', 'A1 address', 'residential'),
  ('30000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', 'Org A unassigned property', 'A2 address', 'commercial'),
  ('30000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', 'Org B property', 'B address', 'residential');

insert into public.property_staff_assignments (id, organization_id, property_id, membership_id, permission_profile) values
  ('32000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000004', 'property_manager'),
  ('32000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000005', 'maintenance'),
  ('32000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000006', 'leasing'),
  ('32000000-0000-4000-8000-000000000007', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000007', 'finance'),
  ('32000000-0000-4000-8000-000000000008', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000008', 'read_only'),
  ('32000000-0000-4000-8000-000000000016', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000002', '20000000-0000-4000-8000-000000000016', 'read_only');

insert into public.tenants (id, organization_id, auth_user_id, full_name, normalized_email, status) values
  ('40000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000010', 'Tenant A', 'tenant-a@example.test', 'active'),
  ('40000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000011', 'Tenant B', 'tenant-b@example.test', 'active'),
  ('40000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '00000000-0000-4000-8000-000000000012', 'Tenant C', 'tenant-c@example.test', 'active'),
  ('40000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000014', 'Joint Tenant D', 'tenant-d@example.test', 'active'),
  ('40000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000015', 'No Lease Tenant E', 'tenant-e@example.test', 'active');

insert into public.units (id, organization_id, property_id, unit_code) values
  ('31000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', 'A-1'),
  ('31000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000002', 'A-2'),
  ('31000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '30000000-0000-4000-8000-000000000003', 'B-1');

insert into public.leases (id, organization_id, unit_id, start_date, status, rent_minor) values
  ('50000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '31000000-0000-4000-8000-000000000001', current_date - 30, 'active', 100000),
  ('50000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '31000000-0000-4000-8000-000000000002', current_date - 30, 'active', 200000),
  ('50000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '31000000-0000-4000-8000-000000000003', current_date - 30, 'active', 300000);

insert into public.lease_tenants (organization_id, lease_id, tenant_id, is_primary, occupancy_start_date) values
  ('10000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', true, current_date - 30),
  ('10000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000004', false, current_date - 30),
  ('10000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000002', true, current_date - 30),
  ('10000000-0000-4000-8000-000000000002', '50000000-0000-4000-8000-000000000003', '40000000-0000-4000-8000-000000000003', true, current_date - 30);

insert into public.invoices (id, organization_id, lease_id, period_start, period_end, issued_on, due_on, amount_minor, lifecycle_state, idempotency_key) values
  ('60000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000001', current_date - 30, current_date, current_date - 30, current_date + 5, 100000, 'issued', 'rls-invoice-a'),
  ('60000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '50000000-0000-4000-8000-000000000002', current_date - 30, current_date, current_date - 30, current_date + 5, 200000, 'issued', 'rls-invoice-b'),
  ('60000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '50000000-0000-4000-8000-000000000003', current_date - 30, current_date, current_date - 30, current_date + 5, 300000, 'issued', 'rls-invoice-c');

insert into public.payments (id, organization_id, amount_minor, method, lifecycle_state, actor_membership_id, idempotency_key, succeeded_at) values
  ('70000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 100000, 'manual_bank_transfer', 'succeeded', '20000000-0000-4000-8000-000000000001', 'rls-payment-a', now()),
  ('70000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', 200000, 'manual_bank_transfer', 'succeeded', '20000000-0000-4000-8000-000000000001', 'rls-payment-b', now()),
  ('70000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', 300000, 'manual_bank_transfer', 'succeeded', '20000000-0000-4000-8000-000000000011', 'rls-payment-c', now()),
  ('70000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', 50000, 'manual_bank_transfer', 'succeeded', '20000000-0000-4000-8000-000000000001', 'rls-payment-shared', now()),
  ('70000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000001', 25000, 'manual_bank_transfer', 'succeeded', '20000000-0000-4000-8000-000000000001', 'rls-payment-unallocated', now()),
  ('70000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000001', 40000, 'manual_bank_transfer', 'succeeded', '20000000-0000-4000-8000-000000000007', 'rls-payment-finance-actor-only', now());

insert into public.payment_allocations (id, organization_id, payment_id, invoice_id, amount_minor, idempotency_key) values
  ('71000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000001', 100000, 'rls-allocation-a'),
  ('71000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000002', '60000000-0000-4000-8000-000000000002', 200000, 'rls-allocation-b'),
  ('71000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '70000000-0000-4000-8000-000000000003', '60000000-0000-4000-8000-000000000003', 300000, 'rls-allocation-c'),
  ('71000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000004', '60000000-0000-4000-8000-000000000001', 25000, 'rls-allocation-shared-a'),
  ('71000000-0000-4000-8000-000000000005', '10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000004', '60000000-0000-4000-8000-000000000002', 25000, 'rls-allocation-shared-b'),
  ('71000000-0000-4000-8000-000000000006', '10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000005', '60000000-0000-4000-8000-000000000001', 10000, 'rls-allocation-unallocated-payment');

insert into public.payment_refunds (id, organization_id, payment_id, amount_minor, currency, idempotency_key, lifecycle_state, actor_membership_id, reason, completed_at) values
  ('72000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000001', 50000, 'NGN', 'rls-refund-a', 'succeeded', '20000000-0000-4000-8000-000000000001', 'fixture', now()),
  ('72000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000004', 20000, 'NGN', 'rls-refund-shared', 'succeeded', '20000000-0000-4000-8000-000000000001', 'shared fixture', now());
insert into public.refund_allocations (organization_id, payment_id, refund_id, payment_allocation_id, amount_minor)
values
  ('10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000001', '72000000-0000-4000-8000-000000000001', '71000000-0000-4000-8000-000000000001', 50000),
  ('10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000004', '72000000-0000-4000-8000-000000000002', '71000000-0000-4000-8000-000000000004', 10000),
  ('10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000004', '72000000-0000-4000-8000-000000000002', '71000000-0000-4000-8000-000000000005', 10000);

insert into public.financial_events (organization_id, invoice_id, event_type, amount_minor, operation_id, event_sequence) values
  ('10000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000001', 'issued', 100000, 'rls-event-invoice-a', 0),
  ('10000000-0000-4000-8000-000000000001', '60000000-0000-4000-8000-000000000002', 'issued', 200000, 'rls-event-invoice-b', 0);
insert into public.financial_events (organization_id, payment_id, event_type, amount_minor, operation_id, event_sequence) values
  ('10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000001', 'payment_succeeded', 100000, 'rls-event-payment-a', 0),
  ('10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000002', 'payment_succeeded', 200000, 'rls-event-payment-b', 0);

insert into public.payment_provider_events (organization_id, payment_id, provider, provider_event_id, event_type, payload_digest, processing_status, processed_at)
values ('10000000-0000-4000-8000-000000000001', '70000000-0000-4000-8000-000000000001', 'fixture', 'rls-provider-event-a', 'settled', repeat('a', 64), 'processed', now());

insert into public.maintenance_requests (id, organization_id, property_id, unit_id, created_by_tenant_id, assigned_assignment_id, title, description) values
  ('80000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '31000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', '32000000-0000-4000-8000-000000000004', 'Tenant A request', 'Fixture request A'),
  ('80000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000002', '31000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000002', null, 'Tenant B request', 'Fixture request B'),
  ('80000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '30000000-0000-4000-8000-000000000003', '31000000-0000-4000-8000-000000000003', '40000000-0000-4000-8000-000000000003', null, 'Tenant C request', 'Fixture request C'),
  ('80000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000002', '31000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000004', null, 'Joint Tenant request', 'Visible within shared leased unit');

insert into public.maintenance_events (organization_id, request_id, to_status, actor_tenant_id, detail) values
  ('10000000-0000-4000-8000-000000000001', '80000000-0000-4000-8000-000000000001', 'open', '40000000-0000-4000-8000-000000000001', 'fixture'),
  ('10000000-0000-4000-8000-000000000001', '80000000-0000-4000-8000-000000000002', 'open', '40000000-0000-4000-8000-000000000002', 'fixture');

insert into public.conversations (id, organization_id, created_by_tenant_id) values
  ('90000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001'),
  ('90000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000002'),
  ('90000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000003');
insert into public.conversation_participants (id, organization_id, conversation_id, tenant_id) values
  ('91000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001');
insert into public.conversation_participants (id, organization_id, conversation_id, membership_id) values
  ('91000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000004');
insert into public.conversation_participants (id, organization_id, conversation_id, tenant_id) values
  ('91000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000002'),
  ('91000000-0000-4000-8000-000000000004', '10000000-0000-4000-8000-000000000002', '90000000-0000-4000-8000-000000000003', '40000000-0000-4000-8000-000000000003');

insert into public.messages (id, organization_id, conversation_id, sender_participant_id, body, idempotency_key) values
  ('92000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000001', 'Tenant A message', 'rls-message-a'),
  ('92000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', '91000000-0000-4000-8000-000000000003', 'Tenant B message', 'rls-message-b');

insert into public.audit_events (organization_id, actor_user_id, action, entity_kind)
values ('10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000001', 'fixture', 'test');
insert into public.organization_invitations (organization_id, target_email, target_role, purpose, token_digest, status, expires_at, created_by_membership_id)
values ('10000000-0000-4000-8000-000000000001', 'invite@example.test', 'staff', 'member', repeat('f', 32), 'pending', now() + interval '1 day', '20000000-0000-4000-8000-000000000001');
insert into public.tenant_invitations (organization_id, tenant_id, property_id, target_email, token_digest, status, expires_at, created_by_membership_id)
values ('10000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', 'tenant-a@example.test', repeat('e', 32), 'pending', now() + interval '1 day', '20000000-0000-4000-8000-000000000006');

-- Owner Org A: organization A access and cross-organization CRUD denial.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000001', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000001","role":"authenticated"}', true);
select is((select count(*)::integer from public.properties where organization_id = '10000000-0000-4000-8000-000000000001'), 2, 'owner sees all properties in own organization');
select is((select count(*)::integer from public.properties where organization_id = '10000000-0000-4000-8000-000000000002'), 0, 'owner cannot select another organization properties');
select is((select count(*)::integer from public.profiles where id = '00000000-0000-4000-8000-000000000001'), 1, 'user can read their own profile');
select is((select count(*)::integer from public.profiles where id = '00000000-0000-4000-8000-000000000002'), 0, 'user cannot read another user profile');
select throws_ok($$select private.current_org_role('10000000-0000-4000-8000-000000000001')$$,
  '42501', 'permission denied for function current_org_role', 'private authorization helper is not executable directly');
select throws_ok(
  $$insert into public.properties (organization_id, name, address, property_type) values ('10000000-0000-4000-8000-000000000002', 'spoof', 'spoof', 'residential')$$,
  '42501',
  'new row violates row-level security policy for table "properties"',
  'owner cannot insert a property into another organization'
);
select lives_ok(
  $$update public.properties set name = 'spoofed' where id = '30000000-0000-4000-8000-000000000003'$$,
  'cross-organization update attempt completes without exposing the row'
);
select throws_ok(
  $$delete from public.properties where id = '30000000-0000-4000-8000-000000000003'$$,
  '42501', 'permission denied for table properties', 'owner cannot delete a property'
);
select is((select count(*)::integer from public.invoices where organization_id = '10000000-0000-4000-8000-000000000001'), 2, 'owner reads organization invoices');
select is((select count(*)::integer from public.payment_provider_events), 1, 'owner reads organization provider events');
select is((select count(*)::integer from public.audit_events), 1, 'owner reads organization audit history');
select is((select count(*)::integer from public.maintenance_requests), 3, 'owner reads maintenance requests in own organization');
select is((select count(*)::integer from public.payment_allocations), 5, 'owner reads all organization payment allocations');
select is((select count(*)::integer from public.refund_allocations), 3, 'owner reads all organization refund allocations');
select throws_ok(
  $$update public.audit_events set request_id = 'spoof' where action = 'fixture'$$,
  '42501', 'permission denied for table audit_events', 'owner cannot update append-only audit history'
);
select throws_ok(
  $$delete from public.membership_events$$,
  '42501', 'permission denied for table membership_events', 'owner cannot delete append-only membership history'
);
select is((select count(*)::integer from public.organization_invitations where target_email = 'invite@example.test'), 1, 'owner can inspect invitation metadata');
select throws_ok($$select token_digest from public.organization_invitations$$, '42501', 'permission denied for table organization_invitations', 'invitation token digest is not selectable');
reset role;

-- Anonymous role has neither table privileges nor RLS-mediated access.
set local role anon;
select throws_ok($$select * from public.profiles$$, '42501', 'permission denied for table profiles', 'anonymous users cannot read profiles');
select throws_ok($$select * from public.properties$$, '42501', 'permission denied for table properties', 'anonymous users cannot read organization data');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select is((select name from public.properties where id = '30000000-0000-4000-8000-000000000003'), 'Org B property', 'cross-organization update did not modify Org B property');
reset role;

-- Admin Org A retains org scope but cannot access Org B.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000002', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000002","role":"authenticated"}', true);
select is((select count(*)::integer from public.tenants where organization_id = '10000000-0000-4000-8000-000000000001'), 4, 'admin sees tenants in own organization');
select is((select count(*)::integer from public.tenants where organization_id = '10000000-0000-4000-8000-000000000002'), 0, 'admin cannot see another organization tenants');
select is((select count(*)::integer from public.payment_allocations), 5, 'admin reads all organization payment allocations');
select is((select count(*)::integer from public.refund_allocations), 3, 'admin reads all organization refund allocations');
reset role;

-- Property manager: assigned property only, and only manager capabilities.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000004', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000004","role":"authenticated"}', true);
select is((select count(*)::integer from public.properties), 1, 'property manager sees only assigned property');
select is((select count(*)::integer from public.tenants), 1, 'property manager sees only tenants associated with assigned property');
select is((select count(*)::integer from public.maintenance_requests), 1, 'property manager sees assigned property maintenance requests');
select is((select count(*)::integer from public.maintenance_request_contacts), 1, 'property manager can see contact information for assigned work only');
select lives_ok($$update public.properties set name = 'manager updated' where id = '30000000-0000-4000-8000-000000000001'$$, 'property manager update on assigned property is permitted');
select is((select name from public.properties where id = '30000000-0000-4000-8000-000000000001'), 'manager updated', 'property manager change applies on assigned property');
select lives_ok($$update public.properties set name = 'should not update' where id = '30000000-0000-4000-8000-000000000002'$$, 'unassigned property update attempt is filtered by RLS');
select is((select count(*)::integer from public.properties where id = '30000000-0000-4000-8000-000000000002'), 0, 'property manager cannot access unassigned property for update');
select is((select count(*)::integer from public.payments), 0, 'property manager cannot read payment details');
reset role;

-- Maintenance staff: assigned work and property essentials, no tenant roster.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000005', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000005","role":"authenticated"}', true);
select is((select count(*)::integer from public.properties), 1, 'maintenance staff sees assigned property');
select is((select count(*)::integer from public.maintenance_requests), 1, 'maintenance staff sees assigned work only');
select is((select count(*)::integer from public.maintenance_requests where id = '80000000-0000-4000-8000-000000000002'), 0, 'maintenance staff cannot access work on an unassigned property');
select is((select count(*)::integer from public.tenants), 0, 'maintenance staff cannot enumerate tenant records');
select is((select count(*)::integer from public.organization_memberships where user_id = '00000000-0000-4000-8000-000000000005'), 1, 'staff can read own organization membership');
select is((select count(*)::integer from public.organization_memberships where user_id = '00000000-0000-4000-8000-000000000002'), 0, 'staff cannot read another user organization membership');
select is((select count(*)::integer from private.authorization_scope where scope = 'org_admin'), 0, 'scoped view returns no admin authorization for maintenance staff');
select is((select count(*)::integer from public.maintenance_request_contacts), 1, 'maintenance staff sees minimal tenant contacts for assigned work');
select is((select full_name from public.maintenance_request_contacts where request_id = '80000000-0000-4000-8000-000000000001'), 'Tenant A', 'maintenance contact view exposes only the assigned work requester identity');
select is((select count(*)::integer from public.leases), 0, 'maintenance staff cannot read lease records');
reset role;

-- Leasing staff: assigned tenant, lease, invoice and tenant-invitation rows, no payments.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000006', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000006","role":"authenticated"}', true);
select is((select count(*)::integer from public.tenants), 1, 'leasing sees tenants for assigned property only');
select is((select count(*)::integer from public.leases), 1, 'leasing sees leases for assigned property only');
select is((select count(*)::integer from public.invoices), 1, 'leasing sees invoices for assigned property only');
select is((select count(*)::integer from public.tenant_invitations), 1, 'leasing sees tenant invitations for assigned property');
select is((select count(*)::integer from public.organization_invitations), 0, 'leasing cannot inspect organization membership invitations');
select is((select count(*)::integer from public.payments), 0, 'leasing cannot read payment details');
reset role;

-- Finance staff: financial rows are limited to fully allocated payments at an
-- assigned property; unrelated property and organization rows stay hidden.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000007', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000007","role":"authenticated"}', true);
select is((select count(*)::integer from public.invoices), 1, 'finance sees invoices for assigned property only');
select is((select count(*)::integer from public.payments), 1, 'finance sees payment fully allocated to assigned property');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000006'), 0, 'historical actor identity alone does not grant finance payment access');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000004'), 0, 'finance cannot see a payment allocated across authorized and unauthorized properties');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000003'), 0, 'finance cannot read another organization payment');
select is((select count(*)::integer from public.payment_allocations), 3, 'finance allocation visibility remains scoped to assigned-property invoices');
select is((select count(*)::integer from public.payment_refunds), 1, 'finance sees refunds associated with assigned property payment');
select is((select count(*)::integer from public.payment_provider_events), 1, 'finance sees provider event for assigned property payment');
select is((select count(*)::integer from public.financial_events), 2, 'finance sees only financial events associated with assigned property');
reset role;

-- Read-only staff receive the minimized maintenance view and no write policy.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000008', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000008","role":"authenticated"}', true);
select is((select count(*)::integer from public.properties), 1, 'read-only staff sees assigned property');
select is((select count(*)::integer from public.maintenance_requests), 0, 'read-only staff cannot read detailed maintenance requests');
select is((select count(*)::integer from public.maintenance_status_summaries), 1, 'read-only staff sees minimized maintenance status summary for assigned property');
select is((select count(*)::integer from public.maintenance_request_contacts), 0, 'read-only staff cannot access maintenance contact details');
select ok(not exists (select 1 from pg_attribute a where a.attrelid = 'public.maintenance_status_summaries'::regclass
  and not a.attisdropped and a.attname in ('title','description','created_by_tenant_id','assigned_assignment_id')),
  'maintenance summary view omits restricted request fields');
select lives_ok($$update public.properties set name = 'forbidden' where id = '30000000-0000-4000-8000-000000000001'$$, 'read-only update attempt is filtered by RLS');
select is((select name from public.properties where id = '30000000-0000-4000-8000-000000000001'), 'manager updated', 'read-only staff cannot mutate property data');
select is((select count(*)::integer from public.payments), 0, 'read-only staff cannot read payment data');
reset role;

-- Read-only staff assigned to property 2 cannot access property 1's summary.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000016', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000016","role":"authenticated"}', true);
select is((select count(*)::integer from public.maintenance_status_summaries), 2, 'read-only staff sees summaries for their assigned property');
select is((select count(*)::integer from public.maintenance_status_summaries where id = '80000000-0000-4000-8000-000000000001'), 0, 'read-only staff cannot see another property summary');
select is((select count(*)::integer from public.maintenance_requests), 0, 'read-only staff cannot query full maintenance records');
select is((select count(*)::integer from public.maintenance_request_contacts), 0, 'read-only staff cannot obtain maintenance contact information');
reset role;

-- Unassigned staff and a user with no membership have no property visibility.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000009', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000009","role":"authenticated"}', true);
select is((select count(*)::integer from public.properties), 0, 'unassigned staff sees no properties');
select is((select count(*)::integer from public.maintenance_status_summaries), 0, 'unassigned staff cannot see another property summary');
reset role;
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000013', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000013","role":"authenticated"}', true);
select is((select count(*)::integer from public.organizations), 0, 'no-membership user sees no organizations');
select is((select count(*)::integer from public.properties), 0, 'no-membership user sees no properties');
reset role;

-- Tenant A: exact linked tenant and lease relationships only.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000010', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000010","role":"authenticated"}', true);
select is((select count(*)::integer from public.tenants), 1, 'tenant sees only the linked tenant row');
select is((select count(*)::integer from public.tenants where id = '40000000-0000-4000-8000-000000000003'), 0, 'tenant cannot read an unrelated organization tenant');
select is((select count(*)::integer from public.organizations), 0, 'tenant identity alone does not grant organization metadata access');
select is((select count(*)::integer from public.properties), 1, 'tenant sees property connected to its own lease');
select is((select count(*)::integer from public.units), 1, 'tenant sees only units connected to its own lease');
select is((select count(*)::integer from public.leases), 1, 'tenant sees only leases linked through lease_tenants');
select is((select count(*)::integer from public.leases where id = '50000000-0000-4000-8000-000000000002'), 0, 'tenant cannot read another tenant lease');
select is((select count(*)::integer from public.invoices), 1, 'tenant sees only invoices for own lease');
select is((select count(*)::integer from public.payments), 1, 'tenant sees fully allocated payment for own invoice');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000002'), 0, 'tenant cannot read another tenant payment');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000004'), 0, 'tenant cannot read payment partly allocated to another tenant');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000005'), 0, 'tenant cannot read payment with unallocated balance');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000003'), 0, 'tenant cannot read unrelated organization payment');
select is((select count(*)::integer from public.payment_allocations), 1, 'tenant sees allocations only when the parent payment is visible');
select is((select count(*)::integer from public.payment_allocations where id = '71000000-0000-4000-8000-000000000001'), 1, 'Tenant A sees allocation for fully allocated tenant-only payment');
select is((select count(*)::integer from public.payment_allocations where payment_id = '70000000-0000-4000-8000-000000000004'), 0, 'Tenant A cannot see any allocations from a payment shared across tenants');
select is((select count(*)::integer from public.payment_allocations where id = '71000000-0000-4000-8000-000000000006'), 0, 'Tenant A cannot see allocation from a payment with unallocated balance');
select is((select count(*)::integer from public.payment_allocations where id = '71000000-0000-4000-8000-000000000002'), 0, 'Tenant A cannot see Tenant B allocation');
select is((select count(*)::integer from public.payment_refunds), 1, 'tenant sees refund reversing own allocation');
select is((select count(*)::integer from public.refund_allocations), 1, 'tenant sees only refund allocations whose parent refund is visible');
select is((select count(*)::integer from public.refund_allocations where refund_id = '72000000-0000-4000-8000-000000000001'), 1, 'Tenant A sees allowed refund allocation for own invoice');
select is((select count(*)::integer from public.refund_allocations where refund_id = '72000000-0000-4000-8000-000000000002'), 0, 'Tenant A cannot see refund allocations from an invisible shared refund');
select is((select count(*)::integer from public.financial_events), 2, 'tenant sees only own invoice/payment financial events');
select is((select count(*)::integer from public.maintenance_requests), 1, 'tenant sees requests for own leased unit only');
select is((select count(*)::integer from public.maintenance_requests where id = '80000000-0000-4000-8000-000000000004'), 0, 'tenant on another unit cannot read joint-unit maintenance request');
select is((select count(*)::integer from public.maintenance_events), 1, 'tenant sees events for own maintenance request only');
select is((select count(*)::integer from public.conversations), 1, 'tenant sees only conversations they participate in');
select is((select count(*)::integer from public.conversations where id = '90000000-0000-4000-8000-000000000003'), 0, 'tenant cannot read a cross-organization conversation');
select is((select count(*)::integer from public.messages), 1, 'tenant sees messages only in participating conversations');
select is((select count(*)::integer from public.conversation_participants), 2, 'tenant sees participant rows only in their conversation');
select lives_ok(
  $$insert into public.messages (organization_id, conversation_id, sender_participant_id, body, idempotency_key)
    values ('10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000001', 'Tenant A authenticated message', 'tenant-a-valid-message')$$,
  'conversation participant can send as their own participant identity'
);
select throws_ok(
  $$insert into public.messages (organization_id, conversation_id, sender_participant_id, body, idempotency_key)
    values ('10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000001', '91000000-0000-4000-8000-000000000003', 'spoof', 'tenant-a-spoof')$$,
  '42501', 'new row violates row-level security policy for table "messages"', 'tenant cannot spoof another participant as message sender'
);
select throws_ok(
  $$insert into public.conversation_participants (organization_id, conversation_id, tenant_id)
    values ('10000000-0000-4000-8000-000000000001', '90000000-0000-4000-8000-000000000002', '40000000-0000-4000-8000-000000000001')$$,
  '42501', 'permission denied for table conversation_participants', 'tenant cannot add itself to an arbitrary conversation'
);
select throws_ok($$select auth_user_id from public.tenants$$, '42501', 'permission denied for table tenants', 'tenant cannot read or spoof Auth linkage identifiers');
select throws_ok($$select token_digest from public.tenant_invitations$$, '42501', 'permission denied for table tenant_invitations', 'tenant cannot read invitation token digests');
reset role;

-- Joint tenant shares unit-level maintenance visibility; tenant on another
-- unit and a linked tenant with no lease do not receive that access.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000014', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000014","role":"authenticated"}', true);
select is((select count(*)::integer from public.maintenance_requests where id = '80000000-0000-4000-8000-000000000002'), 1, 'joint tenant sees request created by co-tenant on shared unit');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000011', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000011","role":"authenticated"}', true);
select is((select count(*)::integer from public.maintenance_requests where id = '80000000-0000-4000-8000-000000000001'), 0, 'tenant on another unit cannot read the other unit maintenance request');
select is((select count(*)::integer from public.maintenance_requests), 2, 'tenant remains limited to own shared leased unit requests');
reset role;

set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000015', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000015","role":"authenticated"}', true);
select is((select count(*)::integer from public.organizations), 0, 'linked tenant without lease cannot see organization metadata');
select is((select count(*)::integer from public.tenants), 1, 'tenant without lease can see only its own linked tenant row');
select is((select count(*)::integer from public.properties), 0, 'tenant without lease cannot see any property');
select is((select count(*)::integer from public.leases), 0, 'tenant without lease cannot see any lease');
reset role;

-- Tenant B is isolated from Tenant A despite sharing Org A.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000011', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000011","role":"authenticated"}', true);
select is((select count(*)::integer from public.tenants), 1, 'tenant B sees only its tenant row');
select is((select count(*)::integer from public.payments where id = '70000000-0000-4000-8000-000000000004'), 0, 'Tenant B cannot read shared payment');
select is((select count(*)::integer from public.payment_allocations where payment_id = '70000000-0000-4000-8000-000000000004'), 0, 'Tenant B cannot read any shared payment allocation');
select is((select count(*)::integer from public.payment_allocations), 1, 'Tenant B retains its allowed payment allocation only');
select is((select count(*)::integer from public.refund_allocations where refund_id = '72000000-0000-4000-8000-000000000002'), 0, 'Tenant B cannot read allocations from invisible shared refund');
select is((select count(*)::integer from public.invoices where id = '60000000-0000-4000-8000-000000000001'), 0, 'tenant B cannot read tenant A invoice');
select is((select count(*)::integer from public.maintenance_requests where id = '80000000-0000-4000-8000-000000000001'), 0, 'tenant B cannot read tenant A maintenance request');
select is((select count(*)::integer from public.conversations where id = '90000000-0000-4000-8000-000000000001'), 0, 'tenant B cannot read tenant A conversation');
reset role;

-- Org B owner and Org A staff/tenant identities remain distinct.
set local role authenticated;
select set_config('request.jwt.claim.sub', '00000000-0000-4000-8000-000000000003', true);
select set_config('request.jwt.claims', '{"sub":"00000000-0000-4000-8000-000000000003","role":"authenticated"}', true);
select is((select count(*)::integer from public.properties), 1, 'Org B owner sees only Org B property');
select is((select count(*)::integer from public.invoices), 1, 'Org B owner sees only Org B invoices');
select is((select count(*)::integer from public.tenants), 1, 'Org B owner sees only Org B tenants');
reset role;

select * from finish();
rollback;
