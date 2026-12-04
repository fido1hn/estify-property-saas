# Database Architecture and Implementation Status

## Source of truth

The approved target model is documented in [E3 greenfield database architecture](e3-greenfield-database-architecture.md). The clean local schema is built by the ordered Supabase migrations:

1. `20261130000100_estify_initial_schema.sql` — final tables, relationships, constraints, indexes, RLS enabled, and restricted default privileges.
2. `20261130000200_estify_authorization.sql` — authorization helpers, organization and property scopes, tenant visibility, RLS policies, and the minimum authenticated table privileges.
3. `20261130000300_estify_transaction_operations.sql` — E4.3.1 transactional organization, membership, invitation, staff lifecycle and lease operations.

These migrations define the greenfield schema. Do not apply or document the former `user_roles`, `unit_occupants`, or owner-pointer model as the current database design. The approved E3 document is not changed by implementation notes in this file.

## E4.3.1 transaction surface

The migration provides authenticated RPCs for:

- Atomic organization bootstrap and initial owner membership.
- Organization invitation creation, revocation and redemption; membership suspension, reactivation, removal, role changes and ownership transfer.
- Tenant invitation creation, revocation and identity linking. Tenant identity remains independent of organization membership and lease existence.
- Lease creation, tenant/guarantor occupancy, scheduling, activation, voiding, termination and natural ending.

Owners may invite administrators or staff; administrators may invite staff only. Membership removal is archival through status and event history, and removed memberships require a fresh invitation to reactivate. Lease transitions are `draft → scheduled|void`, `scheduled → active|void`, and `active → ended|terminated`; terminal leases cannot reopen. Lease and tenant occupancy ranges use half-open date intervals, and only eligible non-guarantor primary tenants satisfy activation.

Membership and lease changes, invitation lifecycle changes, and staff-access closure record their related immutable events/audit entries in the same transaction. Client roles cannot directly mutate the workflow tables to bypass these RPCs.

## Security and locking

Public transaction RPCs derive the user from `auth.uid()`, use `SECURITY DEFINER` with an empty `search_path`, and are executable only by `authenticated`. Private authorization/transaction helpers have no client `EXECUTE` grants. `anon` and `service_role` receive no direct table privileges; E4.3.1 does not add service-role table access.

Membership and invitation operations serialize organization state using the organization row lock. Lease operations acquire locks in organization → property → unit → lease order. This serializes lease obligations with property/unit archival and authorization changes that use the same organization lock. Staff profile and assignment eligibility is checked against current membership and active property assignment state.

## Verification

The local database suite checks RLS and schema/catalog properties, transaction behavior and effective grants. The separate concurrency harness opens independent PostgreSQL sessions and verifies committed outcomes. Commands and limitations are in [database test instructions](../supabase/tests/database/README.md) and [testing overview](testing.md).

## Deferred work and known decisions

E4.3.1 is database support, not a completed application workflow. The React application still queries the legacy `user_roles` table, so frontend/Auth/service integration with organization memberships and these RPCs remains required.

Additional requirements:

- Historical, non-void leases may establish a tenant-to-property relationship for leasing staff invitations, including ended/terminated leases. This is provisional; E3 does not explicitly require it.
- Invitation redemption revalidates the creator's current authorization. If the creator later regains the required role/status before expiry or revocation, the invitation may again be redeemed.
- A never-activated scheduled lease starting today cannot be voided or terminated that day without either fabricating activation or creating an empty occupancy interval. Define cancellation semantics before implementing the resolution.
- Unresolved maintenance assignments block certain staff suspension, removal and promotion transitions. Maintenance operations must support immediate access revocation without first completing the unresolved work before production readiness.
- Invitation email delivery, metadata/assignment management operations, invoice generation, payments/allocations, refunds, maintenance and messaging transactions, application integration and background lifecycle processing remain deferred.
