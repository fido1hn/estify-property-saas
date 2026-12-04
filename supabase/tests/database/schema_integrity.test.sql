begin;
select no_plan();

select is(
  (select count(*)::integer from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r'),
  28,
  'fresh schema contains the 28 approved public tables'
);

select ok(
  (select count(*) = 28 from pg_class c join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and c.relkind = 'r' and c.relrowsecurity),
  'RLS is enabled on every public table'
);

select is(
  (select count(distinct tablename)::integer from pg_policies where schemaname = 'public'),
  28,
  'every public table has an explicit E4.2 RLS policy'
);

select ok(
  (select a.attnotnull from pg_attribute a
   where a.attrelid = 'public.organization_memberships'::regclass and a.attname = 'user_id' and not a.attisdropped),
  'organization membership identity is non-null'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.invoices'::regclass and contype = 'f'
    and pg_get_constraintdef(oid) like '%schedule_id%lease_id%'),
  'invoice recurring schedule relationship includes schedule and lease columns'
);

select ok(
  exists(select 1 from pg_indexes where schemaname = 'public' and indexname = 'invoices_nonvoid_exact_period_key'),
  'nonvoid exact invoice period uniqueness is indexed'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.invoices'::regclass and contype = 'x')
  and exists(select 1 from pg_constraint where conrelid = 'public.leases'::regclass and contype = 'x'),
  'lease occupancy and invoice billing periods have exclusion constraints'
);

select is(
  (select count(*)::integer from information_schema.columns
   where table_schema = 'public' and column_name like '%\_minor' escape '\' and data_type = 'bigint'),
  8,
  'all minor-unit financial columns use bigint'
);

select ok(
  not exists(select 1 from information_schema.columns
    where table_schema = 'public' and column_name like '%\_minor' escape '\' and data_type <> 'bigint'),
  'no minor-unit column uses floating point or numeric representation'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.financial_events'::regclass and contype = 'c'
    and pg_get_constraintdef(oid) like '%num_nonnulls%'),
  'financial events require exactly one parent row'
);

select ok(
  (select count(*) = 5 from pg_trigger t join pg_class c on c.oid = t.tgrelid
   join pg_namespace n on n.oid = c.relnamespace
   where n.nspname = 'public' and not t.tgisinternal and t.tgname like '%_append_only'),
  'append-only mutation guards exist on membership, lease, financial, maintenance and audit events'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.messages'::regclass and contype = 'f'
    and pg_get_constraintdef(oid) like '%conversation_id%sender_participant_id%'),
  'message sender must be a participant in that exact conversation'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.payment_allocations'::regclass and contype = 'f'
    and pg_get_constraintdef(oid) like '%organization_id%payment_id%')
  and exists(select 1 from pg_constraint where conrelid = 'public.payment_allocations'::regclass and contype = 'f'
    and pg_get_constraintdef(oid) like '%organization_id%invoice_id%'),
  'payment allocations cannot cross organization boundaries'
);

select ok(
  not exists (
    select 1
    from pg_constraint fk
    join pg_class child on child.oid = fk.conrelid
    join pg_namespace child_ns on child_ns.oid = child.relnamespace
    join pg_class parent on parent.oid = fk.confrelid
    join pg_namespace parent_ns on parent_ns.oid = parent.relnamespace
    where fk.contype = 'f'
      and child_ns.nspname = 'public'
      and parent_ns.nspname = 'public'
      and parent.relname <> 'organizations'
      and (
        not exists (select 1 from unnest(fk.conkey) k(attnum)
          join pg_attribute a on a.attrelid = fk.conrelid and a.attnum = k.attnum
          where a.attname = 'organization_id')
        or not exists (select 1 from unnest(fk.confkey) k(attnum)
          join pg_attribute a on a.attrelid = fk.confrelid and a.attnum = k.attnum
          where a.attname = 'organization_id')
      )
  ),
  'all public-to-public foreign keys except the organization root carry organization scope'
);

select ok(
  exists(select 1 from pg_type t join pg_namespace n on n.oid = t.typnamespace
    where n.nspname = 'public' and t.typname = 'property_type' and t.typtype = 'e')
  and exists(select 1 from pg_type t join pg_namespace n on n.oid = t.typnamespace
    where n.nspname = 'public' and t.typname = 'staff_permission_profile' and t.typtype = 'e'),
  'domain enums are defined as PostgreSQL enum types'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.maintenance_requests'::regclass and contype = 'f'
    and pg_get_constraintdef(oid) like '%property_id%assigned_assignment_id%'),
  'maintenance assignment relationship is scoped to the same property'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.audit_events'::regclass
    and conname = 'audit_events_actor_user_id_fkey' and confdeltype = 'r'),
  'audit actor deletion is restricted and cannot require mutating an append-only audit row'
);

select ok(
  exists(select 1 from information_schema.columns where table_schema = 'public'
    and table_name = 'property_staff_assignments' and column_name = 'cancelled_at' and data_type = 'timestamp with time zone')
  and exists(select 1 from pg_constraint where conrelid = 'public.property_staff_assignments'::regclass
    and conname = 'property_staff_assignments_cancelled_at_ck'),
  'staff assignment cancellation is represented as a constrained timestamp without rewriting its scheduled interval'
);

select ok(
  exists(select 1 from pg_indexes where schemaname = 'public'
    and indexname = 'property_staff_assignments_active_profile_uq'
    and indexdef like '%cancelled_at IS NULL%'),
  'cancelled staff assignments no longer occupy the active property assignment slot'
);

-- Deterministic disposable fixtures for the integrity constraints below.
insert into auth.users (id) values
  ('00000000-0000-4000-8000-000000000001'),
  ('00000000-0000-4000-8000-000000000002'),
  ('00000000-0000-4000-8000-000000000003'),
  ('00000000-0000-4000-8000-000000000004'),
  ('00000000-0000-4000-8000-000000000005');

insert into public.organizations (id, name)
values ('10000000-0000-4000-8000-000000000001', 'E4.1.2 pgTAP fixture org');

insert into public.organization_memberships (id, organization_id, user_id, role)
values
  ('20000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000001', 'owner'),
  ('20000000-0000-4000-8000-000000000002', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000002', 'admin'),
  ('20000000-0000-4000-8000-000000000003', '10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000003', 'staff');

select lives_ok(
  $$insert into public.staff_profiles (organization_id, membership_id)
    values ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000003')$$,
  'a staff membership can have a staff profile'
);

select throws_ok(
  $$insert into public.staff_profiles (organization_id, membership_id, employment_status)
    values ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'active')$$,
  '23514',
  'active staff profile requires an active staff membership',
  'an owner membership cannot have an active staff profile'
);

select throws_ok(
  $$insert into public.staff_profiles (organization_id, membership_id, employment_status)
    values ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000002', 'active')$$,
  '23514',
  'active staff profile requires an active staff membership',
  'an admin membership cannot have an active staff profile'
);
select lives_ok(
  $$insert into public.staff_profiles (organization_id, membership_id, employment_status)
    values ('10000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000002', 'inactive')$$,
  'inactive staff history can remain linked to a promoted membership'
);
select throws_ok(
  $$update public.organization_memberships set role = 'admin'
    where id = '20000000-0000-4000-8000-000000000003'$$,
  '23514',
  'deactivate the staff profile before changing staff role or status',
  'membership role cannot bypass active staff-profile deactivation'
);

insert into public.properties (id, organization_id, name, address, property_type)
values ('30000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'Fixture property', 'Fixture address', 'residential');

select lives_ok(
  $$insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
    values ('10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000003', 'read_only')$$,
  'a property assignment can reference a valid staff profile'
);

select throws_ok(
  $$insert into public.property_staff_assignments (organization_id, property_id, membership_id, permission_profile)
    values ('10000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '20000000-0000-4000-8000-000000000001', 'read_only')$$,
  '23514',
  'active property assignment requires an active staff membership and profile',
  'an owner cannot receive a property staff assignment without a staff profile'
);

insert into public.audit_events (organization_id, actor_user_id, action, entity_kind)
values ('10000000-0000-4000-8000-000000000001', '00000000-0000-4000-8000-000000000004', 'fixture', 'test');

select throws_ok(
  $$delete from auth.users where id = '00000000-0000-4000-8000-000000000004'$$,
  '23503',
  'update or delete on table "users" violates foreign key constraint "audit_events_actor_user_id_fkey" on table "audit_events"',
  'an Auth user referenced by audit history cannot be deleted'
);

select throws_ok(
  $$update public.audit_events set request_id = 'forbidden' where action = 'fixture'$$,
  '55000',
  'append-only event rows cannot be updated or deleted',
  'audit rows remain append-only'
);

insert into public.organization_invitations (
  organization_id, target_email, target_role, purpose, token_digest, expires_at, bootstrap_user_id
) values (
  '10000000-0000-4000-8000-000000000001', 'first@example.test', 'owner', 'bootstrap_owner', repeat('a', 32), now() + interval '1 day', '00000000-0000-4000-8000-000000000005'
);

select throws_ok(
  $$insert into public.organization_invitations (
      organization_id, target_email, target_role, purpose, token_digest, expires_at, bootstrap_user_id
    ) values (
      '10000000-0000-4000-8000-000000000001', 'second@example.test', 'owner', 'bootstrap_owner', repeat('b', 32), now() + interval '1 day', '00000000-0000-4000-8000-000000000005'
    )$$,
  '23505',
  'duplicate key value violates unique constraint "organization_invitations_single_bootstrap_uq"',
  'a second pending bootstrap invitation for the organization is rejected'
);

update public.organization_invitations
set status = 'expired'
where organization_id = '10000000-0000-4000-8000-000000000001' and target_email = 'first@example.test';

select lives_ok(
  $$insert into public.organization_invitations (
      organization_id, target_email, target_role, purpose, token_digest, expires_at, bootstrap_user_id
    ) values (
      '10000000-0000-4000-8000-000000000001', 'second@example.test', 'owner', 'bootstrap_owner', repeat('b', 32), now() + interval '1 day', '00000000-0000-4000-8000-000000000005'
    )$$,
  'a replacement bootstrap invitation is allowed after expiry'
);

update public.organization_invitations
set status = 'revoked'
where organization_id = '10000000-0000-4000-8000-000000000001' and target_email = 'second@example.test';

select lives_ok(
  $$insert into public.organization_invitations (
      organization_id, target_email, target_role, purpose, token_digest, expires_at, bootstrap_user_id
    ) values (
      '10000000-0000-4000-8000-000000000001', 'third@example.test', 'owner', 'bootstrap_owner', repeat('c', 32), now() + interval '1 day', '00000000-0000-4000-8000-000000000005'
    )$$,
  'a replacement bootstrap invitation is allowed after revocation'
);

select is(
  (select count(*)::integer from public.organization_invitations
   where organization_id = '10000000-0000-4000-8000-000000000001' and purpose = 'bootstrap_owner'),
  3,
  'expired and revoked bootstrap invitations remain as history'
);

select throws_ok(
  $$insert into public.organization_invitations (
      organization_id, target_email, target_role, purpose, token_digest, expires_at, bootstrap_user_id
    ) values (
      '10000000-0000-4000-8000-000000000001', '', 'owner', 'bootstrap_owner', repeat('d', 32), now() + interval '1 day', '00000000-0000-4000-8000-000000000005'
    )$$,
  '23514',
  'new row for relation "organization_invitations" violates check constraint "organization_invitations_target_email_check"',
  'organization invitation target email cannot be empty'
);

insert into public.tenants (id, organization_id, full_name)
values ('40000000-0000-4000-8000-000000000001', '10000000-0000-4000-8000-000000000001', 'Fixture tenant');

select throws_ok(
  $$insert into public.tenants (organization_id, full_name, normalized_email)
    values ('10000000-0000-4000-8000-000000000001', 'Fixture tenant', '')$$,
  '23514',
  'new row for relation "tenants" violates check constraint "tenants_normalized_email_check"',
  'a non-null tenant normalized email cannot be empty'
);

select throws_ok(
  $$insert into public.tenant_invitations (
      organization_id, tenant_id, property_id, target_email, token_digest, expires_at, created_by_membership_id
    ) values (
      '10000000-0000-4000-8000-000000000001', '40000000-0000-4000-8000-000000000001', '30000000-0000-4000-8000-000000000001', '', repeat('e', 32), now() + interval '1 day', '20000000-0000-4000-8000-000000000001'
    )$$,
  '23514',
  'new row for relation "tenant_invitations" violates check constraint "tenant_invitations_target_email_check"',
  'tenant invitation target email cannot be empty'
);

select ok(
  exists(select 1 from pg_indexes where schemaname = 'public' and indexname = 'organization_invitations_pending_email_uq')
  and exists(select 1 from pg_indexes where schemaname = 'public' and indexname = 'tenant_invitations_pending_email_uq'),
  'staff and tenant invitations have separate pending-email uniqueness'
);

select ok(
  exists(select 1 from pg_constraint where conrelid = 'public.lease_tenants'::regclass
    and conname = 'lease_tenants_guarantor_not_primary_ck' and contype = 'c'),
  'lease tenant constraint prevents guarantors from being primary occupants'
);

select ok(
  has_schema_privilege('anon', 'public', 'USAGE')
  and has_schema_privilege('authenticated', 'public', 'USAGE')
  and not has_schema_privilege('anon', 'private', 'USAGE')
  and has_schema_privilege('authenticated', 'private', 'USAGE')
  and not has_schema_privilege('service_role', 'private', 'USAGE'),
  'private helper schema is available only to authenticated policy evaluation and not exposed by the API'
);

select ok(
  not has_function_privilege('authenticated', 'private.current_org_role(uuid)', 'EXECUTE')
  and not has_function_privilege('anon', 'private.current_org_role(uuid)', 'EXECUTE')
  and not has_function_privilege('service_role', 'private.current_org_role(uuid)', 'EXECUTE')
  and has_table_privilege('authenticated', 'private.authorization_scope', 'SELECT')
  and not has_function_privilege('authenticated', 'private.reject_event_mutation()', 'EXECUTE'),
  'authorization helpers are not client executable and policy scope view is available internally'
);

select * from finish();
rollback;
