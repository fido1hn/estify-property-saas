begin;
select no_plan();

select ok(
  not exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
    cross join (values ('anon'), ('service_role')) as r(role_name)
    cross join (values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) as p(privilege_name)
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_table_privilege(r.role_name, format('%I.%I', n.nspname, c.relname), p.privilege_name)
  ),
  'anon and service_role have no direct table privileges, including TRUNCATE'
);

select ok(
  not exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
    cross join (values ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) as p(privilege_name)
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_table_privilege('authenticated', format('%I.%I', n.nspname, c.relname), p.privilege_name)
  ),
  'authenticated has no hard-delete, truncate, reference or trigger privileges'
);

select ok(
  not has_table_privilege('authenticated', 'public.leases', 'INSERT')
  and not has_table_privilege('authenticated', 'public.leases', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.invoices', 'INSERT')
  and not has_table_privilege('authenticated', 'public.invoices', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.payments', 'INSERT')
  and not has_table_privilege('authenticated', 'public.payments', 'UPDATE')
  and not has_table_privilege('authenticated', 'public.payment_allocations', 'INSERT')
  and not has_table_privilege('authenticated', 'public.payment_refunds', 'INSERT')
  and not has_table_privilege('authenticated', 'public.organization_memberships', 'INSERT')
  and not has_table_privilege('authenticated', 'public.organization_invitations', 'INSERT'),
  'transaction-governed tables have no direct client mutation privileges'
);

select ok(
  has_column_privilege('authenticated', 'public.messages', 'sender_participant_id', 'INSERT')
  and not has_column_privilege('authenticated', 'public.messages', 'sender_participant_id', 'UPDATE'),
  'message insertion is permitted while sender identity cannot be changed later'
);

select ok(
  not has_column_privilege('authenticated', 'public.organization_invitations', 'token_digest', 'SELECT')
  and not has_column_privilege('authenticated', 'public.tenant_invitations', 'token_digest', 'SELECT')
  and not has_column_privilege('authenticated', 'public.tenants', 'auth_user_id', 'SELECT')
  and not has_column_privilege('authenticated', 'public.tenants', 'normalized_email', 'SELECT'),
  'invitation digests and tenant Auth linkage/email columns are not selectable by clients'
);

select ok(
  not exists (
    select 1 from pg_class c join pg_namespace n on n.oid = c.relnamespace
    cross join (values ('anon'), ('service_role')) as r(role_name)
    cross join (values ('USAGE'), ('SELECT'), ('UPDATE')) as p(privilege_name)
    where n.nspname = 'public' and c.relkind = 'S'
      and has_sequence_privilege(r.role_name, format('%I.%I', n.nspname, c.relname), p.privilege_name)
  ),
  'anon and service_role have no sequence privileges'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    left join pg_roles grantee on grantee.oid = a.grantee
    where d.defaclobjtype = 'r'
      and d.defaclnamespace in ('public'::regnamespace, 'private'::regnamespace)
      and d.defaclrole = (select oid from pg_roles where rolname = 'postgres')
      and (a.grantee = 0 or grantee.rolname in ('anon', 'authenticated', 'service_role'))
      and a.privilege_type in ('SELECT', 'INSERT', 'UPDATE', 'DELETE', 'TRUNCATE', 'REFERENCES', 'TRIGGER')
  ),
  'future public and private tables default to no client or service-role privileges'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    left join pg_roles grantee on grantee.oid = a.grantee
    where d.defaclobjtype = 'S'
      and d.defaclnamespace in ('public'::regnamespace, 'private'::regnamespace)
      and d.defaclrole = (select oid from pg_roles where rolname = 'postgres')
      and (a.grantee = 0 or grantee.rolname in ('anon', 'authenticated', 'service_role'))
      and a.privilege_type in ('USAGE', 'SELECT', 'UPDATE')
  ),
  'future public and private sequences default to no client or service-role privileges'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    left join pg_roles grantee on grantee.oid = a.grantee
    where d.defaclobjtype = 'T'
      and d.defaclnamespace in ('public'::regnamespace, 'private'::regnamespace)
      and d.defaclrole = (select oid from pg_roles where rolname = 'postgres')
      and (a.grantee = 0 or grantee.rolname in ('anon', 'authenticated', 'service_role'))
      and a.privilege_type = 'USAGE'
  ),
  'future public and private types default to no client or service-role usage'
);

select ok(
  not exists (
    select 1 from pg_default_acl d
    cross join lateral aclexplode(d.defaclacl) a
    left join pg_roles grantee on grantee.oid = a.grantee
    where d.defaclobjtype = 'f'
      and d.defaclnamespace in ('public'::regnamespace, 'private'::regnamespace)
      and d.defaclrole = (select oid from pg_roles where rolname = 'postgres')
      and (a.grantee = 0 or grantee.rolname in ('anon', 'authenticated', 'service_role'))
      and a.privilege_type = 'EXECUTE'
  ),
  'future public and private functions do not grant execution by default'
);

select ok(
  not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'private'
      and (has_function_privilege('anon', p.oid, 'EXECUTE')
        or has_function_privilege('authenticated', p.oid, 'EXECUTE')
        or has_function_privilege('service_role', p.oid, 'EXECUTE'))
  )
  and not has_function_privilege('authenticated', 'private.current_org_role(uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.tenant_has_property(uuid,uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.can_send_as_participant(uuid,uuid,uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.reject_event_mutation()', 'EXECUTE'),
  'private authorization and trigger functions are not executable by client roles'
);

select ok(
  has_table_privilege('authenticated', 'private.authorization_scope', 'SELECT')
  and not has_function_privilege('anon', 'private.current_org_role(uuid)', 'EXECUTE')
  and not has_function_privilege('authenticated', 'private.current_org_role(uuid)', 'EXECUTE')
  and not has_function_privilege('service_role', 'private.current_org_role(uuid)', 'EXECUTE'),
  'authenticated policy evaluation uses the private scoped view without helper EXECUTE grants'
);

select ok(
  has_table_privilege('authenticated', 'public.maintenance_status_summaries', 'SELECT')
  and not has_table_privilege('anon', 'public.maintenance_status_summaries', 'SELECT')
  and not has_table_privilege('service_role', 'public.maintenance_status_summaries', 'SELECT')
  and has_table_privilege('authenticated', 'public.maintenance_request_contacts', 'SELECT')
  and not has_table_privilege('anon', 'public.maintenance_request_contacts', 'SELECT')
  and not has_table_privilege('service_role', 'public.maintenance_request_contacts', 'SELECT'),
  'minimized maintenance views are granted only to authenticated clients'
);

select ok(
  (select reloptions @> array['security_barrier=true'] from pg_class where oid = 'public.maintenance_status_summaries'::regclass)
  and (select reloptions @> array['security_barrier=true'] from pg_class where oid = 'public.maintenance_request_contacts'::regclass)
  and (select reloptions @> array['security_barrier=true'] from pg_class where oid = 'private.authorization_scope'::regclass),
  'maintenance and authorization views are security barriers'
);

select * from finish();
rollback;
