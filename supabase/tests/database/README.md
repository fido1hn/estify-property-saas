# Estify local database tests

Run only against the disposable local Supabase stack:

```sh
supabase start
supabase db reset --local
supabase test db --local
```

The migration chain creates the greenfield schema, then installs fail-closed RLS policies and narrowly scoped authenticated privileges. The pgTAP suite checks schema structure, grants/default privileges, and row-level authorization while switching to PostgreSQL's real `authenticated` role and setting Supabase's local JWT claims for distinct Auth users. Fixtures are transaction-scoped and roll back after each test file.

`authorization_rls.test.sql` covers organization boundaries, owner/admin/staff/property-profile scopes, tenant identity and linked records, restricted invitations, participant-only conversations, authenticated message sender identity, and client denial of append-only event mutation. Joint tenants on the same active lease unit deliberately share read access to maintenance requests for that unit, including requests created by another joint tenant. `privileges.test.sql` checks table/sequence/function grants, hidden identity and invitation-token columns, and safe defaults. `schema_integrity.test.sql` checks the approved table inventory, RLS coverage, composite relationships, financial types, exclusions, and append-only foundations.

Private authorization functions remain `SECURITY DEFINER`, pin `search_path`, and have no client `EXECUTE` grants. PostgreSQL requires `EXECUTE` privilege for any function called in an RLS expression, including from a view. To keep client helper RPCs disabled, policies instead read the current user's relationship scopes from an owner-rights security-barrier view in the unexposed `private` schema. The view derives scopes directly from `auth.uid()` and database relationships, without calling the private functions, and only returns that user's authorized row scopes. Tenants do not receive organization metadata access solely through a tenant record; access follows their linked tenant, lease, unit, property, invoice, payment, maintenance and conversation relationships. Finance staff need current finance access to every allocated property for a payment; historical actor membership alone does not grant access. A payment with no allocation or allocations outside the finance user's current property scope remains hidden from finance staff.

These tests do not exercise E4.3 transactional workflows: invitation redemption, membership/owner lifecycle, lease state transitions, invoice generation, payment allocation/refunds, webhook idempotency, or concurrent financial operations. Those remain closed to direct client writes and must be implemented and tested through narrowly granted transaction functions in E4.3.

No fixture seed runs during `db reset`; each test creates disposable data and rolls its transaction back. Migrations run as `postgres`, whose default privileges are restricted by the initial migration. Never use these commands with `--linked`, a remote database URL, or production credentials.
