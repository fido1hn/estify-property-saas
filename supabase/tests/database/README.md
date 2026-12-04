# Estify local database tests

Run only against the disposable local Supabase stack. A clean reset applies the complete greenfield schema and leaves fixtures to the test suites:

```sh
supabase start
supabase db reset --local
supabase test db
bash -n supabase/tests/database/transaction_concurrency.sh
bash supabase/tests/database/transaction_concurrency.sh
supabase stop --no-backup
```

The concurrency runner requires `psql`, accepts only the local endpoint at `127.0.0.1:54322`, and refuses to run unless the local organization table is empty. It uses separate PostgreSQL sessions and disposable synthetic identities. Do not point it at a hosted project or override `E43_LOCAL_DATABASE_URL` with a remote URL.

## Test files

- `schema_integrity.test.sql` checks the approved table/RLS inventory, composite relationships, financial types, exclusions, lifecycle constraints and append-only foundations.
- `authorization_rls.test.sql` exercises organization and resource isolation under real PostgreSQL roles and distinct local Auth identities.
- `privileges.test.sql` checks effective table, column, sequence and function grants, including the 17 E4.3.1 RPCs and private helper boundaries.
- `transaction_operations.test.sql` checks organization bootstrap, memberships, invitation creation/replacement/redemption, staff lifecycle and lease/occupancy operations, including denied access and rollback cases.
- `transaction_concurrency.sh` covers independent-session races for invitation redemption/creation/revocation, owner changes, staff assignments and authorization revocation, lease overlap/occupancy, and property archival. It checks final persisted state and treats deadlocks and unexpected failures as failures.

Each pgTAP file wraps its fixtures in a transaction and rolls them back. The independent-session runner cleans up its temporary logs and creates disposable fixtures only after the empty-database guard succeeds.

## Scope and limitations

The latest local verification baseline is 440 pgTAP assertions across four files and 16 passing independent-session scenarios. Passing tests establish only the cases asserted; they do not establish production deployment or application integration.

The E4.3.1 scope covers organization bootstrap, organization memberships and invitations, tenant invitations/linking, staff profile/assignment lifecycle, and lease lifecycle. Invoice generation, payment/refund operations, maintenance and messaging transaction workflows are deferred. The frontend still depends on the legacy `user_roles` contract and has not yet been integrated with the greenfield membership/RPC model.

No fixture seed runs during reset. The schema-aligned database test fixtures are isolated from the separate demo seed script. Never use `--linked`, a remote database URL, or production credentials for these commands.
