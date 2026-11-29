begin;
select plan(21);

-- Baseline: verify every currently declared public table has RLS enabled.
select ok((select relrowsecurity from pg_class where oid = 'public.invoices'::regclass), 'invoices RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.leases'::regclass), 'leases RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.maintenance_events'::regclass), 'maintenance_events RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.maintenance_requests'::regclass), 'maintenance_requests RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.messages'::regclass), 'messages RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.organizations'::regclass), 'organizations RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.payments'::regclass), 'payments RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.profiles'::regclass), 'profiles RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.properties'::regclass), 'properties RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.staff'::regclass), 'staff RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.staff_assignments'::regclass), 'staff_assignments RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.staff_invites'::regclass), 'staff_invites RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.tenant_invites'::regclass), 'tenant_invites RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.tenants'::regclass), 'tenants RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.unit_occupants'::regclass), 'unit_occupants RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.units'::regclass), 'units RLS enabled');
select ok((select relrowsecurity from pg_class where oid = 'public.user_roles'::regclass), 'user_roles RLS enabled');

-- Policies that exist today; tests assert actual policy metadata, not aspirational access.
select ok(exists(select 1 from pg_policies where schemaname='public' and tablename='organizations' and policyname='Enable users to view their own data only' and roles @> array['authenticated']::name[]), 'organization self-owner select policy exists');
select ok(exists(select 1 from pg_policies where schemaname='public' and tablename='properties' and policyname='Enable owner to see own properties' and cmd='SELECT'), 'owner property select policy exists');
select ok(exists(select 1 from pg_policies where schemaname='public' and tablename='units' and policyname='Enable authenticated owners & tenants to select' and cmd='SELECT'), 'owner/occupant unit select policy exists');
select ok(not exists(select 1 from pg_policies where schemaname='public' and tablename='messages'), 'messages currently have no policies (known gap)');

select * from finish();
rollback;
