# Database Model

## Schema Source

The initial schema and RLS migration is:

`supabase/migrations/20260211114908_init_tables_with_rls.sql`

Generated TypeScript types are in `types/database.types.ts`.

## Core Entity Relationship

```text
auth.users
  |-- profiles
  |-- user_roles
  |-- organizations.owner_id
  |-- tenants
  |-- staff
  `-- unit_occupants

organizations
  |-- properties
  |-- staff_invites
  `-- tenant_invites

properties
  |-- units
  |-- staff_assignments
  `-- maintenance_requests

units
  |-- unit_occupants
  |-- leases
  `-- maintenance_requests

tenants
  `-- leases

leases
  `-- invoices

invoices
  `-- payments

maintenance_requests
  `-- maintenance_events
```

## Major Entities

| Entity | Purpose |
| --- | --- |
| `profiles` | Public identity, contact and avatar fields |
| `user_roles` | Application role for owner, admin, staff or tenant |
| `organizations` | Top-level tenant boundary for an owner |
| `properties` | Buildings or real estate assets belonging to an organization |
| `units` | Individual rentable units inside a property |
| `tenants` | Tenant account state |
| `staff` | Staff account state |
| `staff_assignments` | Staff assignment to a property and staff role |
| `unit_occupants` | Active or historical tenant occupancy |
| `leases` | Relationship between a tenant and unit, with rent and dates |
| `maintenance_requests` | Repair and maintenance work |
| `maintenance_events` | Status transitions for maintenance |
| `invoices` | Amounts due under leases |
| `payments` | Recorded payment amounts and methods |
| `messages` | Direct sender/receiver messages |
| `tenant_invites` | Tenant onboarding invitations |
| `staff_invites` | Staff onboarding invitations |

## Enums

The schema includes enums for:

- Building type
- Invoice status
- Lease status
- Maintenance priority
- Maintenance status
- Staff invite status
- Staff role
- Staff status
- Tenant invite status
- Tenant status
- User role

Enums provide clear status domains, but lifecycle rules should be implemented and tested at the data-access boundary as workflows mature.

## Money Representation

Invoices and leases use:

- `rent_kobo`
- `amount_kobo`

The UI converts `kobo / 100` for display. Money should continue to use integer minor units in database records and calculations. Avoid floating-point currency arithmetic.

Before production use, also define:

- Currency code or organization currency
- Decimal display convention
- Refund or reversal behavior
- Payment idempotency
- Invoice status transitions
- Partial payment handling

## Relationships and Constraints

Important constraints visible in the migration include:

- Units reference properties.
- Leases reference units and tenants.
- Each lease has one unit in the model.
- Invoices reference leases.
- Payments reference invoices.
- Maintenance requests reference properties, units and creators.
- Maintenance events reference requests and the user who changed status.

Some payload fields and domain relationships should be verified against the migration rather than inferred from UI models.

## RLS Coverage

The migration enables RLS on domain tables, but policy coverage differs.

More complete policy families exist for:

- Organizations
- Profiles
- Properties
- Staff invites
- Tenant invites
- Units
- User roles

The maintenance, invoice, lease, payment, tenant, staff, assignment and message policy coverage should be audited table by table and tested across roles and organizations.

The database policy must answer:

1. Can an owner see all organization data?
2. Can an admin act within the same organization?
3. Can staff see only assigned work?
4. Can tenants see only their lease and unit information?
5. Can one organization access another organization's records?
6. Can privileged invite operations be performed without exposing the service role?

## Migration Workflow

```bash
supabase start
supabase db reset
supabase status
```

`supabase db reset` is destructive. Use it only in disposable local environments.

Create future schema changes through a new migration rather than editing an applied migration in shared environments.

## Seed Data

`seed-db.ts` creates demonstration users and domain records using administrative access. It requires an explicitly approved disposable target via `.env.seed`, verifies the project reference, refuses remote targets without a second explicit opt-in, performs no automatic deletion, and exits on write errors. Existing demo data must be cleaned up manually by reviewed IDs until the schema supports a seed ownership marker.

The seed script should:

- Be used only in local/demo environments
- Use server-only administrative credentials
- Avoid deleting production or mixed customer data
- Clearly identify seed auth accounts
- Keep generated credentials out of source control
