begin;
select no_plan();

select ok(
  not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    cross join (values ('anon'), ('authenticated'), ('service_role')) as r(role_name)
    cross join (values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE'), ('REFERENCES'), ('TRIGGER')) as p(privilege_name)
    where n.nspname = 'public'
      and c.relkind in ('r', 'p')
      and has_table_privilege(r.role_name, format('%I.%I', n.nspname, c.relname), p.privilege_name)
  ),
  'anon, authenticated and service_role have no direct table privileges, including TRUNCATE'
);

select ok(
  not exists (
    select 1
    from pg_class c
    join pg_namespace n on n.oid = c.relnamespace
    cross join (values ('anon'), ('authenticated'), ('service_role')) as r(role_name)
    cross join (values ('USAGE'), ('SELECT'), ('UPDATE')) as p(privilege_name)
    where n.nspname = 'public'
      and c.relkind = 'S'
      and has_sequence_privilege(r.role_name, format('%I.%I', n.nspname, c.relname), p.privilege_name)
  ),
  'anon, authenticated and service_role have no sequence privileges'
);

select ok(
  not exists (
    select 1
    from pg_default_acl d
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
    select 1
    from pg_default_acl d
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
    select 1
    from pg_default_acl d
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
    select 1
    from pg_default_acl d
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

select * from finish();
rollback;
