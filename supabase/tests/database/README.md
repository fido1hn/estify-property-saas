# E4.1 database foundation checks

Run only against the disposable local Supabase stack:

```sh
supabase start
supabase db reset --local
supabase test db --local
```

`schema_integrity.test.sql` validates the greenfield table inventory, RLS flags, absence of policies at this stage, organization-scoped foreign keys, uniqueness/exclusion foundations, minor-unit types, and append-only event guards. `privileges.test.sql` checks that `anon`, `authenticated`, and `service_role` have no table/sequence privileges (including `TRUNCATE`), no access to `private`, and no default function execution grants for objects created by the Supabase migration owner (`postgres`). E4.2/E4.3 may add only individually reviewed grants for client roles and narrowly scoped operations.

These tests verify schema structure and grants only. They do **not** demonstrate row-level authorization, organization isolation, transactional owner protection, invite redemption, lease lifecycle correctness, or financial allocation/refund correctness. Those require E4.2 policies and E4.3 operations plus multi-identity/concurrency tests.

No fixture seed runs during `db reset`; `supabase/config.toml` disables seeding until a deterministic disposable fixture set matches this schema. Tests should create any required data in their own transaction and roll it back. Supabase migrations must continue to run as `postgres`, the role whose default privileges this migration restricts. Never use these commands with `--linked`, a remote database URL, or production credentials.

## Constraints deferred to E4.3

The following invariants span rows or require authenticated transactional work and cannot be safely guaranteed by the declarative constraints in the initial migration alone:

- `private.assert_last_active_owner`: serialize membership role/status changes on the organization row and reject any commit that leaves zero active owners.
- `private.redeem_organization_invitation` and `private.redeem_tenant_invitation`: lock and consume one pending invitation, verify `auth.uid()` and confirmed email, and atomically create/reactivate membership or link tenant identity.
- `private.validate_membership_staff_profile`: require staff membership for staff profile and assignment writes; close profile/assignment before changing role.
- `private.validate_lease_transition` and `private.validate_lease_tenant_occupancy`: enforce allowed lease-state transitions, date-effective status changes, occupancy range containment, and immutable scheduled/active terms.
- `private.generate_recurring_invoice`: lock schedule, compute anchored/clamped monthly period, verify schedule lease/org, snapshot lease terms and idempotently issue at most one invoice for that period.
- `private.allocate_payment`: lock successful payment and issued invoice rows, enforce currency and available payment/invoice balances, and idempotently append allocation/events.
- `private.refund_payment`: lock payment and allocation rows, enforce allocation reversal and unallocated refund limits including pending reservations, and atomically append refund/event rows.
- `private.process_payment_provider_event`: claim provider event ID and digest exactly once, reject digest mismatch, and update payment state atomically.
- `private.validate_maintenance_request`: require tenant creator to hold occupancy of the requested unit and require assignment to be active with a permitted profile on the same property.
- `private.validate_conversation_participant`: require active same-organization membership or linked tenant identity and enforce conversation minimum distinct identities; message sender membership itself is protected by a composite FK now.

These are implementation acceptance requirements; the initial migration intentionally does not approximate them with broad policies or partial business triggers.
