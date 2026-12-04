#!/usr/bin/env bash
set -euo pipefail

# Fail with a useful message before repository validation or database access
# when the runner is missing one of this script's external dependencies.
for dependency in dirname rg psql mktemp cat rm basename sleep seq tail; do
  if ! command -v "$dependency" >/dev/null 2>&1; then
    printf 'Required command not found: %s\n' "$dependency" >&2
    exit 2
  fi
done

# This runner intentionally accepts only Supabase's default local PostgreSQL
# endpoint. It refuses a caller-supplied remote URL and requires an empty local
# organization table before creating disposable fixtures.
repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
cd "$repo_root"

if [[ ! -f supabase/config.toml ]] || ! rg -q '^project_id = "estify-property-saas"$' supabase/config.toml; then
  printf '%s\n' 'Refusing to run: this is not the Estify repository.' >&2
  exit 2
fi

db_url='postgresql://postgres:postgres@127.0.0.1:54322/postgres'
if [[ "${E43_LOCAL_DATABASE_URL:-$db_url}" != "$db_url" ]]; then
  printf '%s\n' 'Refusing to run: concurrency tests accept only the disposable local Supabase database.' >&2
  exit 2
fi

if ! command -v psql >/dev/null 2>&1; then
  printf '%s\n' 'psql is required to open independent local database sessions.' >&2
  exit 2
fi

psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc 'select 1' >/dev/null
if [[ "$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc 'select count(*) from public.organizations')" != '0' ]]; then
  printf '%s\n' 'Refusing to run: local organizations exist. Reset the disposable local database first.' >&2
  exit 2
fi

tmp_dir="$(mktemp -d "${TMPDIR:-/tmp}/estify-e43-concurrency.XXXXXX")"
cleanup() {
  local exit_status=$?

  # Stop and reap any independent sessions still running if a scenario failed
  # or the harness was interrupted. On success, all scenario processes have
  # already been waited for by their assertion helpers.
  local -a background_pids=()
  local pid
  while IFS= read -r pid; do
    if [[ -n "$pid" ]]; then
      background_pids+=("$pid")
    fi
  done < <(jobs -pr)
  if [[ "${#background_pids[@]}" -gt 0 ]]; then
    kill "${background_pids[@]}" 2>/dev/null || true
    for pid in "${background_pids[@]}"; do
      wait "$pid" 2>/dev/null || true
    done
  fi

  if [[ "$exit_status" -ne 0 ]]; then
    for log_file in "$tmp_dir"/*.log; do
      if [[ -f "$log_file" ]]; then
        printf '%s\n' "--- $(basename "$log_file") ---" >&2
        cat "$log_file" >&2
      fi
    done
  fi
  rm -rf "$tmp_dir"
  return "$exit_status"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

psql "$db_url" -X -v ON_ERROR_STOP=1 -q <<'SQL'
insert into auth.users (id, email, email_confirmed_at) values
 ('98100000-0000-4000-8000-000000000001','owner-a@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000002','owner-b@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000003','admin@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000004','org-target@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000005','wrong-org-target@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000006','tenant-target@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000007','wrong-tenant@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000008','tenant-c@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000009','tenant-d@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000010','racing-promotion@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000011','racing-removal@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000012','invitation-admin@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000013','revoke-target@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000014','tenant-revoke@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000015','expired-race@concurrency.test',now()),
 ('98100000-0000-4000-8000-000000000016','property-archive-redeemer@concurrency.test',now());

insert into public.organizations (id,name) values
 ('99100000-0000-4000-8000-000000000001','Invite race'),
 ('99100000-0000-4000-8000-000000000002','Owner suspension race'),
 ('99100000-0000-4000-8000-000000000003','Owner transfer race'),
 ('99100000-0000-4000-8000-000000000004','Lease race');

insert into public.organization_memberships (id,organization_id,user_id,role,status) values
 ('99200000-0000-4000-8000-000000000001','99100000-0000-4000-8000-000000000001','98100000-0000-4000-8000-000000000001','owner','active'),
 ('99200000-0000-4000-8000-000000000002','99100000-0000-4000-8000-000000000002','98100000-0000-4000-8000-000000000001','owner','active'),
 ('99200000-0000-4000-8000-000000000003','99100000-0000-4000-8000-000000000002','98100000-0000-4000-8000-000000000002','owner','active'),
 ('99200000-0000-4000-8000-000000000004','99100000-0000-4000-8000-000000000003','98100000-0000-4000-8000-000000000001','owner','active'),
 ('99200000-0000-4000-8000-000000000005','99100000-0000-4000-8000-000000000003','98100000-0000-4000-8000-000000000002','owner','active'),
 ('99200000-0000-4000-8000-000000000006','99100000-0000-4000-8000-000000000003','98100000-0000-4000-8000-000000000003','admin','active'),
 ('99200000-0000-4000-8000-000000000007','99100000-0000-4000-8000-000000000004','98100000-0000-4000-8000-000000000001','owner','active'),
 ('99200000-0000-4000-8000-000000000008','99100000-0000-4000-8000-000000000001','98100000-0000-4000-8000-000000000010','staff','active'),
 ('99200000-0000-4000-8000-000000000009','99100000-0000-4000-8000-000000000001','98100000-0000-4000-8000-000000000011','staff','active');
insert into public.organization_memberships (id,organization_id,user_id,role,status)
values ('99200000-0000-4000-8000-000000000010','99100000-0000-4000-8000-000000000001','98100000-0000-4000-8000-000000000012','admin','active');
insert into public.organization_memberships (id,organization_id,user_id,role,status)
values ('99200000-0000-4000-8000-000000000011','99100000-0000-4000-8000-000000000004','98100000-0000-4000-8000-000000000016','staff','active');

insert into public.staff_profiles (organization_id,membership_id)
values ('99100000-0000-4000-8000-000000000001','99200000-0000-4000-8000-000000000008'),
       ('99100000-0000-4000-8000-000000000001','99200000-0000-4000-8000-000000000009'),
       ('99100000-0000-4000-8000-000000000004','99200000-0000-4000-8000-000000000011');

insert into public.tenants (id,organization_id,full_name,normalized_email,status) values
 ('99300000-0000-4000-8000-000000000001','99100000-0000-4000-8000-000000000004','Tenant A','tenant-c@concurrency.test','active'),
 ('99300000-0000-4000-8000-000000000002','99100000-0000-4000-8000-000000000004','Tenant B','tenant-d@concurrency.test','active'),
 ('99300000-0000-4000-8000-000000000003','99100000-0000-4000-8000-000000000004','Tenant C','tenant-c@concurrency.test','active'),
 ('99300000-0000-4000-8000-000000000004','99100000-0000-4000-8000-000000000004','Tenant D','tenant-d@concurrency.test','active'),
 ('99300000-0000-4000-8000-000000000005','99100000-0000-4000-8000-000000000001','Tenant invite target','tenant-target@concurrency.test','prospect'),
 ('99300000-0000-4000-8000-000000000006','99100000-0000-4000-8000-000000000001','Wrong tenant','wrong-tenant@concurrency.test','prospect'),
 ('99300000-0000-4000-8000-000000000007','99100000-0000-4000-8000-000000000001','Revoke tenant','tenant-revoke@concurrency.test','prospect'),
 ('99300000-0000-4000-8000-000000000008','99100000-0000-4000-8000-000000000001','Archive race tenant','property-archive-redeemer@concurrency.test','prospect');

insert into public.organization_invitations (organization_id,target_email,target_role,purpose,token_digest,status,expires_at,created_by_membership_id)
values ('99100000-0000-4000-8000-000000000001','org-target@concurrency.test','staff','member',
 encode(extensions.digest(convert_to('org-race-token-0123456789abcdef0','UTF8'),'sha256'),'hex'),
 'pending',clock_timestamp()+interval '1 hour','99200000-0000-4000-8000-000000000001');
insert into public.organization_invitations (organization_id,target_email,target_role,purpose,token_digest,status,expires_at,created_by_membership_id)
values ('99100000-0000-4000-8000-000000000001','revoke-target@concurrency.test','staff','member',
 encode(extensions.digest(convert_to('org-revoke-race-token-0123456789abcdef','UTF8'),'sha256'),'hex'),
 'pending',clock_timestamp()+interval '1 hour','99200000-0000-4000-8000-000000000001'),
 ('99100000-0000-4000-8000-000000000001','expired-race@concurrency.test','staff','member',
 encode(extensions.digest(convert_to('org-expired-race-token-0123456789abcdef','UTF8'),'sha256'),'hex'),
 'pending',clock_timestamp()-interval '1 minute','99200000-0000-4000-8000-000000000001');

insert into public.properties (id,organization_id,name,address,property_type)
values ('99400000-0000-4000-8000-000000000001','99100000-0000-4000-8000-000000000004','Race property','1 Race Road','residential'),
 ('99400000-0000-4000-8000-000000000002','99100000-0000-4000-8000-000000000001','Invite property','2 Race Road','residential'),
 ('99400000-0000-4000-8000-000000000003','99100000-0000-4000-8000-000000000001','Promotion race','3 Race Road','residential'),
 ('99400000-0000-4000-8000-000000000004','99100000-0000-4000-8000-000000000001','Removal race','4 Race Road','residential'),
 ('99400000-0000-4000-8000-000000000005','99100000-0000-4000-8000-000000000004','Create archive race','5 Race Road','residential'),
 ('99400000-0000-4000-8000-000000000006','99100000-0000-4000-8000-000000000004','Schedule archive race','6 Race Road','residential'),
 ('99400000-0000-4000-8000-000000000007','99100000-0000-4000-8000-000000000004','Authorization race','7 Race Road','residential');

insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
values ('99100000-0000-4000-8000-000000000001','99300000-0000-4000-8000-000000000005',
 '99400000-0000-4000-8000-000000000002','tenant-target@concurrency.test',
 encode(extensions.digest(convert_to('tenant-race-token-0123456789abcdef','UTF8'),'sha256'),'hex'),
 'pending',clock_timestamp()+interval '1 hour','99200000-0000-4000-8000-000000000001');
insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
values ('99100000-0000-4000-8000-000000000001','99300000-0000-4000-8000-000000000007',
 '99400000-0000-4000-8000-000000000002','tenant-revoke@concurrency.test',
 encode(extensions.digest(convert_to('tenant-revoke-race-token-0123456789','UTF8'),'sha256'),'hex'),
 'pending',clock_timestamp()+interval '1 hour','99200000-0000-4000-8000-000000000001');
insert into public.tenant_invitations (organization_id,tenant_id,property_id,target_email,token_digest,status,expires_at,created_by_membership_id)
values ('99100000-0000-4000-8000-000000000001','99300000-0000-4000-8000-000000000008',
 '99400000-0000-4000-8000-000000000002','property-archive-redeemer@concurrency.test',
 encode(extensions.digest(convert_to('tenant-property-archive-race-token-0123456789','UTF8'),'sha256'),'hex'),
 'pending',clock_timestamp()+interval '1 hour','99200000-0000-4000-8000-000000000001');
insert into public.units (id,organization_id,property_id,unit_code)
values ('99500000-0000-4000-8000-000000000001','99100000-0000-4000-8000-000000000004','99400000-0000-4000-8000-000000000001','R-1'),
 ('99500000-0000-4000-8000-000000000002','99100000-0000-4000-8000-000000000004','99400000-0000-4000-8000-000000000005','R-2'),
 ('99500000-0000-4000-8000-000000000003','99100000-0000-4000-8000-000000000004','99400000-0000-4000-8000-000000000006','R-3'),
 ('99500000-0000-4000-8000-000000000004','99100000-0000-4000-8000-000000000004','99400000-0000-4000-8000-000000000007','R-4');
insert into public.property_staff_assignments (organization_id,property_id,membership_id,permission_profile)
values ('99100000-0000-4000-8000-000000000004','99400000-0000-4000-8000-000000000007','99200000-0000-4000-8000-000000000011','leasing');

insert into public.leases (id,organization_id,unit_id,start_date,end_date,status,rent_minor)
values ('99600000-0000-4000-8000-000000000001','99100000-0000-4000-8000-000000000004','99500000-0000-4000-8000-000000000001',current_date-1,current_date+30,'draft',100000),
 ('99600000-0000-4000-8000-000000000002','99100000-0000-4000-8000-000000000004','99500000-0000-4000-8000-000000000001',current_date-1,current_date+30,'draft',100000),
 ('99600000-0000-4000-8000-000000000003','99100000-0000-4000-8000-000000000004','99500000-0000-4000-8000-000000000001',current_date-1,current_date+30,'draft',100000),
 ('99600000-0000-4000-8000-000000000004','99100000-0000-4000-8000-000000000004','99500000-0000-4000-8000-000000000003',current_date+10,current_date+30,'draft',100000),
 ('99600000-0000-4000-8000-000000000005','99100000-0000-4000-8000-000000000004','99500000-0000-4000-8000-000000000004',current_date-1,current_date+30,'draft',100000);
insert into public.lease_tenants (organization_id,lease_id,tenant_id,is_primary,occupancy_start_date,occupancy_end_date)
values ('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000001','99300000-0000-4000-8000-000000000001',true,current_date-1,current_date+30),
 ('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000002','99300000-0000-4000-8000-000000000002',true,current_date-1,current_date+30),
 ('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000005','99300000-0000-4000-8000-000000000001',true,current_date-1,current_date+30);
SQL

run_sql() {
  local output_file="$1"
  PGOPTIONS='-c statement_timeout=15000' psql "$db_url" -X -v ON_ERROR_STOP=1 -Atq >"$output_file" 2>&1
}

wait_for_marker() {
  local output_file="$1"
  local attempt
  for attempt in $(seq 1 60); do
    if rg -q '^LOCK_HELD$' "$output_file"; then return 0; fi
    sleep 0.05
  done
  printf 'Timed out waiting for the first transaction marker: %s\n' "$(basename "$output_file")" >&2
  return 1
}

expect_first_success_second_failure() {
  local name="$1" first_pid="$2" second_pid="$3" second_log="$4" expected_error="$5"
  local first_status=0 second_status=0
  wait "$first_pid" || first_status=$?
  wait "$second_pid" || second_status=$?
  if rg -qi 'deadlock detected|40P01' "$tmp_dir"/*.log; then
    printf 'FAIL %s (deadlock detected; not an expected integrity rejection)\n' "$name" >&2
    exit 1
  fi
  if [[ "$first_status" -ne 0 || "$second_status" -eq 0 ]]; then
    printf 'FAIL %s (first=%s second=%s)\n' "$name" "$first_status" "$second_status" >&2
    exit 1
  fi
  if ! rg -qi "$expected_error" "$second_log"; then
    printf 'FAIL %s (unexpected transaction failure; expected rejection did not match)\n' "$name" >&2
    exit 1
  fi
  printf 'PASS %s (expected database rejection)\n' "$name"
}

expect_both_success() {
  local name="$1" first_pid="$2" second_pid="$3"
  local first_status=0 second_status=0
  wait "$first_pid" || first_status=$?
  wait "$second_pid" || second_status=$?
  if [[ "$first_status" -ne 0 || "$second_status" -ne 0 ]]; then
    if rg -qi 'deadlock detected|40P01' "$tmp_dir"/*.log; then
      printf 'FAIL %s (deadlock detected)\n' "$name" >&2
    else
      printf 'FAIL %s (unexpected transaction failure: first=%s second=%s)\n' "$name" "$first_status" "$second_status" >&2
    fi
    exit 1
  fi
  if rg -qi 'deadlock detected|40P01' "$tmp_dir"/*.log; then
    printf 'FAIL %s (deadlock detected)\n' "$name" >&2
    exit 1
  fi
  printf 'PASS %s\n' "$name"
}

# Two authenticated identities race for one email-bound organization invitation.
run_sql "$tmp_dir/org-invite-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000004';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000004","role":"authenticated"}';
select public.redeem_organization_invitation('org-race-token-0123456789abcdef0');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
org_first=$!
wait_for_marker "$tmp_dir/org-invite-first.log"
run_sql "$tmp_dir/org-invite-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000005';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000005","role":"authenticated"}';
select public.redeem_organization_invitation('org-race-token-0123456789abcdef0');
SQL
org_second=$!
expect_first_success_second_failure 'concurrent organization invitation redemption (two users)' "$org_first" "$org_second" "$tmp_dir/org-invite-second.log" 'invitation is expired or unavailable'
org_invite_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select i.status::text || ':' || count(m.id)::text from public.organization_invitations i left join public.organization_memberships m on m.organization_id=i.organization_id and m.user_id='98100000-0000-4000-8000-000000000004' where i.token_digest=encode(extensions.digest(convert_to('org-race-token-0123456789abcdef0','UTF8'),'sha256'),'hex') group by i.status")"
[[ "$org_invite_state" == 'redeemed:1' ]]

# Two authenticated identities race for one tenant invitation.
run_sql "$tmp_dir/tenant-invite-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000006';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000006","role":"authenticated"}';
select public.redeem_tenant_invitation('tenant-race-token-0123456789abcdef');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
tenant_first=$!
wait_for_marker "$tmp_dir/tenant-invite-first.log"
run_sql "$tmp_dir/tenant-invite-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000007';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000007","role":"authenticated"}';
select public.redeem_tenant_invitation('tenant-race-token-0123456789abcdef');
SQL
tenant_second=$!
expect_first_success_second_failure 'concurrent tenant invitation redemption (two users)' "$tenant_first" "$tenant_second" "$tmp_dir/tenant-invite-second.log" 'invitation is expired or unavailable'
tenant_invite_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select i.status::text || ':' || coalesce(t.auth_user_id::text,'null') || ':' || (select count(*) from public.organization_memberships m where m.user_id='98100000-0000-4000-8000-000000000006')::text from public.tenant_invitations i join public.tenants t on t.organization_id=i.organization_id and t.id=i.tenant_id where i.token_digest=encode(extensions.digest(convert_to('tenant-race-token-0123456789abcdef','UTF8'),'sha256'),'hex')")"
[[ "$tenant_invite_state" == 'redeemed:98100000-0000-4000-8000-000000000006:0' ]]

# Each owner attempts to suspend the other owner concurrently. Organization
# row serialization permits one operation and leaves the actor as sole owner.
run_sql "$tmp_dir/suspend-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.set_organization_membership_status('99100000-0000-4000-8000-000000000002','99200000-0000-4000-8000-000000000003','suspended','race');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
suspend_first=$!
wait_for_marker "$tmp_dir/suspend-first.log"
run_sql "$tmp_dir/suspend-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000002';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000002","role":"authenticated"}';
select public.set_organization_membership_status('99100000-0000-4000-8000-000000000002','99200000-0000-4000-8000-000000000002','suspended','race');
SQL
suspend_second=$!
expect_first_success_second_failure 'concurrent owner suspensions serialize and revoke the second caller authorization' "$suspend_first" "$suspend_second" "$tmp_dir/suspend-second.log" 'owner or admin authorization required'
[[ "$(psql "$db_url" -X -Atqc "select count(*) from public.organization_memberships where organization_id='99100000-0000-4000-8000-000000000002' and role='owner' and status='active'")" == '1' ]]

# Both existing owners transfer to the same admin concurrently. Exactly one
# transfer succeeds; the other observes the target's changed role.
run_sql "$tmp_dir/transfer-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.transfer_organization_ownership('99100000-0000-4000-8000-000000000003','99200000-0000-4000-8000-000000000006','admin');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
transfer_first=$!
wait_for_marker "$tmp_dir/transfer-first.log"
run_sql "$tmp_dir/transfer-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000002';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000002","role":"authenticated"}';
select public.transfer_organization_ownership('99100000-0000-4000-8000-000000000003','99200000-0000-4000-8000-000000000006','admin');
SQL
transfer_second=$!
expect_first_success_second_failure 'concurrent owner transfer/promotion attempts' "$transfer_first" "$transfer_second" "$tmp_dir/transfer-second.log" 'active admin or staff target is required'
transfer_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select (select count(*) from public.organization_memberships where organization_id='99100000-0000-4000-8000-000000000003' and role='owner' and status='active')::text || ':' || (select string_agg(role::text,',' order by id) from public.organization_memberships where organization_id='99100000-0000-4000-8000-000000000003')")"
[[ "$transfer_state" == '2:admin,owner,owner' ]]

# Two overlapping draft leases are activated concurrently on the same unit.
run_sql "$tmp_dir/lease-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.activate_lease('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000001');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
lease_first=$!
wait_for_marker "$tmp_dir/lease-first.log"
run_sql "$tmp_dir/lease-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.activate_lease('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000002');
SQL
lease_second=$!
expect_first_success_second_failure 'concurrent overlapping lease activation attempts' "$lease_first" "$lease_second" "$tmp_dir/lease-second.log" 'conflicting key value violates exclusion constraint'
[[ "$(psql "$db_url" -X -Atqc "select count(*) from public.leases where organization_id='99100000-0000-4000-8000-000000000004' and status='active'")" == '1' ]]

# Competing primary occupants use distinct tenant identities and are attempted
# concurrently against one draft lease. GiST exclusion plus lease row locking
# allows only one overlapping primary period.
run_sql "$tmp_dir/primary-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.add_lease_tenant('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000003','99300000-0000-4000-8000-000000000003','tenant',true,current_date-1,current_date+30);
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
primary_first=$!
wait_for_marker "$tmp_dir/primary-first.log"
run_sql "$tmp_dir/primary-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.add_lease_tenant('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000003','99300000-0000-4000-8000-000000000004','tenant',true,current_date-1,current_date+30);
SQL
primary_second=$!
expect_first_success_second_failure 'concurrent conflicting primary tenant additions' "$primary_first" "$primary_second" "$tmp_dir/primary-second.log" 'conflicting key value violates exclusion constraint|duplicate key value violates unique constraint'
[[ "$(psql "$db_url" -X -Atqc "select count(*) from public.lease_tenants where organization_id='99100000-0000-4000-8000-000000000004' and lease_id='99600000-0000-4000-8000-000000000003' and is_primary")" == '1' ]]

# Assignment creation wins the membership lock first. Promotion waits, then
# cancels the newly committed grant before changing the role.
run_sql "$tmp_dir/promotion-assignment-first.log" <<'SQL' &
begin;
insert into public.property_staff_assignments (organization_id,property_id,membership_id,permission_profile)
values ('99100000-0000-4000-8000-000000000001','99400000-0000-4000-8000-000000000003','99200000-0000-4000-8000-000000000008','maintenance');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
promotion_assignment_first=$!
wait_for_marker "$tmp_dir/promotion-assignment-first.log"
run_sql "$tmp_dir/promotion-call.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.change_organization_membership_role('99100000-0000-4000-8000-000000000001','99200000-0000-4000-8000-000000000008','admin','assignment race');
SQL
promotion_call=$!
expect_both_success 'assignment creation racing staff promotion (assignment commits first)' "$promotion_assignment_first" "$promotion_call"
[[ "$(psql "$db_url" -X -Atqc "select role::text || ':' || employment_status::text || ':' || (select count(*) from public.property_staff_assignments where membership_id='99200000-0000-4000-8000-000000000008' and cancelled_at is not null) from public.organization_memberships m join public.staff_profiles sp on sp.organization_id=m.organization_id and sp.membership_id=m.id where m.id='99200000-0000-4000-8000-000000000008'")" == 'admin:inactive:1' ]]
[[ "$(psql "$db_url" -X -Atqc "select set_config('request.jwt.claim.sub','98100000-0000-4000-8000-000000000010',false); select private.has_property_profile('99100000-0000-4000-8000-000000000001','99400000-0000-4000-8000-000000000003',array['maintenance']::public.staff_permission_profile[])" | tail -1)" == 'f' ]]

# Removal wins the membership lock first. The competing assignment insert
# waits for that row and then fails eligibility validation.
run_sql "$tmp_dir/removal-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.set_organization_membership_status('99100000-0000-4000-8000-000000000001','99200000-0000-4000-8000-000000000009','removed','assignment race');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
removal_first=$!
wait_for_marker "$tmp_dir/removal-first.log"
run_sql "$tmp_dir/removal-assignment.log" <<'SQL' &
insert into public.property_staff_assignments (organization_id,property_id,membership_id,permission_profile,starts_at,ends_at)
values ('99100000-0000-4000-8000-000000000001','99400000-0000-4000-8000-000000000004','99200000-0000-4000-8000-000000000009','leasing',clock_timestamp()+interval '1 day',clock_timestamp()+interval '2 days');
SQL
removal_assignment=$!
wait "$removal_first"
removal_status=0
wait "$removal_assignment" || removal_status=$?
if [[ "$removal_status" -eq 0 ]] || rg -qi 'deadlock detected|40P01' "$tmp_dir"/*.log; then
  printf 'FAIL assignment creation racing staff removal (expected eligibility rejection; deadlocks are failures)\n' >&2
  exit 1
fi
if ! rg -q 'active property assignment requires an active staff membership and profile' "$tmp_dir/removal-assignment.log"; then
  printf 'FAIL assignment creation racing staff removal (unexpected transaction failure)\n' >&2
  exit 1
fi
printf '%s\n' 'PASS assignment creation racing staff removal (removal commits first; assignment rejected)'
[[ "$(psql "$db_url" -X -Atqc "select status::text || ':' || employment_status::text || ':' || (select count(*) from public.property_staff_assignments where membership_id='99200000-0000-4000-8000-000000000009' and cancelled_at is not null) from public.organization_memberships m join public.staff_profiles sp on sp.organization_id=m.organization_id and sp.membership_id=m.id where m.id='99200000-0000-4000-8000-000000000009'")" == 'removed:inactive:0' ]]
[[ "$(psql "$db_url" -X -Atqc "select set_config('request.jwt.claim.sub','98100000-0000-4000-8000-000000000011',false); select private.has_property_profile('99100000-0000-4000-8000-000000000001','99400000-0000-4000-8000-000000000004',array['leasing']::public.staff_permission_profile[])" | tail -1)" == 'f' ]]

# Membership authorization revocation serializes with a lease operation that
# depends on the staff assignment. Suspension wins; activation must re-check
# and reject after the organization lock is released.
run_sql "$tmp_dir/lease-suspension-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.set_organization_membership_status('99100000-0000-4000-8000-000000000004','99200000-0000-4000-8000-000000000011','suspended','authorization race');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
lease_suspension_first=$!
wait_for_marker "$tmp_dir/lease-suspension-first.log"
run_sql "$tmp_dir/lease-activation-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000016';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000016","role":"authenticated"}';
select public.activate_lease('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000005');
SQL
lease_activation_second=$!
expect_first_success_second_failure 'staff suspension racing assigned lease activation' "$lease_suspension_first" "$lease_activation_second" "$tmp_dir/lease-activation-second.log" 'lease permission for this property is required'
lease_suspension_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select m.status::text || ':' || sp.employment_status::text || ':' || (a.cancelled_at is not null)::text || ':' || l.status::text || ':' || (select count(*) from public.lease_events e where e.lease_id=l.id and e.event_type='activated')::text from public.organization_memberships m join public.staff_profiles sp on sp.organization_id=m.organization_id and sp.membership_id=m.id join public.property_staff_assignments a on a.organization_id=m.organization_id and a.membership_id=m.id join public.leases l on l.organization_id=m.organization_id and l.unit_id='99500000-0000-4000-8000-000000000004' where m.id='99200000-0000-4000-8000-000000000011'")"
[[ "$lease_suspension_state" == 'suspended:inactive:true:draft:0' ]]

# Competing organization invitation creation serializes on the organization row.
run_sql "$tmp_dir/org-create-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select * from public.create_organization_invitation('99100000-0000-4000-8000-000000000001','create-race@concurrency.test','staff');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
org_create_first=$!
wait_for_marker "$tmp_dir/org-create-first.log"
run_sql "$tmp_dir/org-create-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000012';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000012","role":"authenticated"}';
select * from public.create_organization_invitation('99100000-0000-4000-8000-000000000001','CREATE-RACE@concurrency.test','staff');
SQL
org_create_second=$!
expect_first_success_second_failure 'competing organization invitation creation' "$org_create_first" "$org_create_second" "$tmp_dir/org-create-second.log" 'an unexpired organization invitation already exists'
org_create_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select count(*)::text || ':' || count(*) filter(where status='pending')::text from public.organization_invitations where organization_id='99100000-0000-4000-8000-000000000001' and target_email='create-race@concurrency.test'")"
[[ "$org_create_state" == '1:1' ]]
org_pending_count="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select count(*) from public.organization_invitations where organization_id='99100000-0000-4000-8000-000000000001' and target_email='create-race@concurrency.test' and status='pending'")"
[[ "$org_pending_count" == '1' ]]

# Competing tenant invitation creation uses the same organization-first lock.
run_sql "$tmp_dir/tenant-create-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select * from public.create_tenant_invitation('99100000-0000-4000-8000-000000000001','99300000-0000-4000-8000-000000000006','99400000-0000-4000-8000-000000000002','wrong-tenant@concurrency.test');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
tenant_create_first=$!
wait_for_marker "$tmp_dir/tenant-create-first.log"
run_sql "$tmp_dir/tenant-create-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000012';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000012","role":"authenticated"}';
select * from public.create_tenant_invitation('99100000-0000-4000-8000-000000000001','99300000-0000-4000-8000-000000000006','99400000-0000-4000-8000-000000000002','wrong-tenant@concurrency.test');
SQL
tenant_create_second=$!
expect_first_success_second_failure 'competing tenant invitation creation' "$tenant_create_first" "$tenant_create_second" "$tmp_dir/tenant-create-second.log" 'an unexpired tenant invitation already exists'
tenant_create_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select count(*)::text || ':' || count(*) filter(where status='pending')::text from public.tenant_invitations where organization_id='99100000-0000-4000-8000-000000000001' and tenant_id='99300000-0000-4000-8000-000000000006'")"
[[ "$tenant_create_state" == '1:1' ]]
tenant_pending_count="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select count(*) from public.tenant_invitations where organization_id='99100000-0000-4000-8000-000000000001' and tenant_id='99300000-0000-4000-8000-000000000006' and status='pending'")"
[[ "$tenant_pending_count" == '1' ]]

# Tenant redemption waits for an in-flight authorized revocation and observes
# its persisted status, rather than linking the identity from a stale read.
run_sql "$tmp_dir/tenant-revoke-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.revoke_tenant_invitation('99100000-0000-4000-8000-000000000001',
 (select id from public.tenant_invitations where tenant_id='99300000-0000-4000-8000-000000000007'));
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
tenant_revoke_first=$!
wait_for_marker "$tmp_dir/tenant-revoke-first.log"
run_sql "$tmp_dir/tenant-redeem-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000014';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000014","role":"authenticated"}';
select public.redeem_tenant_invitation('tenant-revoke-race-token-0123456789');
SQL
tenant_redeem_second=$!
expect_first_success_second_failure 'tenant invitation redemption competing with revocation' "$tenant_revoke_first" "$tenant_redeem_second" "$tmp_dir/tenant-redeem-second.log" 'invitation is expired or unavailable'
tenant_revoke_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select i.status::text || ':' || coalesce(t.auth_user_id::text,'null') from public.tenant_invitations i join public.tenants t on t.id=i.tenant_id where i.tenant_id='99300000-0000-4000-8000-000000000007'")"
[[ "$tenant_revoke_state" == 'revoked:null' ]]

# A stale organization token cannot redeem while its replacement transaction
# wins the organization lock and persists the old invitation as expired.
run_sql "$tmp_dir/org-replacement-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select * from public.create_organization_invitation('99100000-0000-4000-8000-000000000001','expired-race@concurrency.test','staff');
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
replacement_first=$!
wait_for_marker "$tmp_dir/org-replacement-first.log"
run_sql "$tmp_dir/org-old-redeem-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000015';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000015","role":"authenticated"}';
select public.redeem_organization_invitation('org-expired-race-token-0123456789abcdef');
SQL
old_redeem_second=$!
expect_first_success_second_failure 'expired invitation replacement competing with old-token redemption' "$replacement_first" "$old_redeem_second" "$tmp_dir/org-old-redeem-second.log" 'invitation is expired or unavailable'
expired_replacement_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select (select i.status::text from public.organization_invitations i where i.token_digest=encode(extensions.digest(convert_to('org-expired-race-token-0123456789abcdef','UTF8'),'sha256'),'hex')) || ':' || (select count(*) from public.organization_invitations where organization_id='99100000-0000-4000-8000-000000000001' and target_email='expired-race@concurrency.test' and status='pending')")"
[[ "$expired_replacement_state" == 'expired:1' ]]
expired_redeemer_memberships="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select count(*) from public.organization_memberships where user_id='98100000-0000-4000-8000-000000000015'")"
[[ "$expired_redeemer_memberships" == '0' ]]

# Property archival obtains the property row first. Redemption must wait for
# it and then reject the invitation without linking the tenant.
run_sql "$tmp_dir/property-archive-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
update public.properties set archived_at = clock_timestamp()
where organization_id='99100000-0000-4000-8000-000000000001' and id='99400000-0000-4000-8000-000000000002';
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
property_archive_first=$!
wait_for_marker "$tmp_dir/property-archive-first.log"
run_sql "$tmp_dir/property-archive-redeem-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000016';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000016","role":"authenticated"}';
select public.redeem_tenant_invitation('tenant-property-archive-race-token-0123456789');
SQL
property_archive_redeem_second=$!
expect_first_success_second_failure 'property archival competing with tenant invitation redemption' "$property_archive_first" "$property_archive_redeem_second" "$tmp_dir/property-archive-redeem-second.log" 'tenant invitation property is unavailable'
property_archive_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select (case when p.archived_at is not null then 'archived' else 'active' end) || ':' || i.status::text || ':' || coalesce(t.auth_user_id::text,'null') from public.properties p join public.tenant_invitations i on i.organization_id=p.organization_id and i.property_id=p.id join public.tenants t on t.organization_id=i.organization_id and t.id=i.tenant_id where i.id=(select id from public.tenant_invitations where tenant_id='99300000-0000-4000-8000-000000000008')")"
[[ "$property_archive_state" == 'archived:pending:null' ]]

# Property archival wins the row lock; lease creation waits and then rejects.
run_sql "$tmp_dir/lease-create-archive-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
update public.properties set archived_at = clock_timestamp()
where organization_id='99100000-0000-4000-8000-000000000004' and id='99400000-0000-4000-8000-000000000005';
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
lease_create_archive_first=$!
wait_for_marker "$tmp_dir/lease-create-archive-first.log"
run_sql "$tmp_dir/lease-create-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.create_lease('99100000-0000-4000-8000-000000000004','99500000-0000-4000-8000-000000000002',current_date+1,current_date+8,1000);
SQL
lease_create_second=$!
expect_first_success_second_failure 'lease creation competing with property archival' "$lease_create_archive_first" "$lease_create_second" "$tmp_dir/lease-create-second.log" 'property is unavailable'
lease_create_archive_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select (p.archived_at is not null)::text || ':' || (select count(*) from public.leases where organization_id=p.organization_id and unit_id='99500000-0000-4000-8000-000000000002')::text from public.properties p where p.id='99400000-0000-4000-8000-000000000005'")"
[[ "$lease_create_archive_state" == 'true:0' ]]

# Property archival also serializes with lease scheduling; the rejected call
# leaves both the draft state and event history unchanged.
run_sql "$tmp_dir/lease-schedule-archive-first.log" <<'SQL' &
begin;
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
update public.properties set archived_at = clock_timestamp()
where organization_id='99100000-0000-4000-8000-000000000004' and id='99400000-0000-4000-8000-000000000006';
\echo LOCK_HELD
select pg_sleep(0.7);
commit;
SQL
lease_schedule_archive_first=$!
wait_for_marker "$tmp_dir/lease-schedule-archive-first.log"
run_sql "$tmp_dir/lease-schedule-second.log" <<'SQL' &
set request.jwt.claim.sub = '98100000-0000-4000-8000-000000000001';
set request.jwt.claims = '{"sub":"98100000-0000-4000-8000-000000000001","role":"authenticated"}';
select public.schedule_lease('99100000-0000-4000-8000-000000000004','99600000-0000-4000-8000-000000000004');
SQL
lease_schedule_second=$!
expect_first_success_second_failure 'lease scheduling competing with property archival' "$lease_schedule_archive_first" "$lease_schedule_second" "$tmp_dir/lease-schedule-second.log" 'property is unavailable'
lease_schedule_archive_state="$(psql "$db_url" -X -v ON_ERROR_STOP=1 -Atqc "select (p.archived_at is not null)::text || ':' || l.status::text || ':' || (select count(*) from public.lease_events where lease_id=l.id and event_type='scheduled')::text from public.properties p join public.units u on u.organization_id=p.organization_id and u.property_id=p.id join public.leases l on l.organization_id=u.organization_id and l.unit_id=u.id where p.id='99400000-0000-4000-8000-000000000006'")"
[[ "$lease_schedule_archive_state" == 'true:draft:0' ]]

printf '%s\n' 'All sixteen independent-session concurrency checks passed.'
