# E3.1.3 — Greenfield database architecture: final review

## Scope

This is the final target design for a new Estify database. The initial Supabase migration will create the final schema from an empty local database. It will not preserve or bridge the current schema, seed production data, or contain backfill/compatibility logic.

The design retains the approved business decisions: multiple owners with a concurrency-safe last-owner invariant; one primary organization role per user/org; independent organization-owned tenant records; multiple tenants per lease; date-only, half-open lease periods; monthly rent invoices; NGN minor-unit accounting; partial payments/refunds; append-only membership and financial events; and archive/controlled anonymization rather than destructive business-history cascades.

## Target ER diagram

```mermaid
erDiagram
    AUTH_USERS ||--o| PROFILES : has
    AUTH_USERS ||--o{ ORGANIZATION_MEMBERSHIPS : joins
    ORGANIZATIONS ||--o{ ORGANIZATION_MEMBERSHIPS : includes
    ORGANIZATION_MEMBERSHIPS ||--o| STAFF_PROFILES : may_have
    ORGANIZATION_MEMBERSHIPS ||--o{ PROPERTY_STAFF_ASSIGNMENTS : assigned
    ORGANIZATIONS ||--o{ PROPERTIES : owns
    PROPERTIES ||--o{ UNITS : contains

    ORGANIZATIONS ||--o{ TENANTS : records
    AUTH_USERS o|--o{ TENANTS : optionally_links
    ORGANIZATIONS ||--o{ ORGANIZATION_INVITATIONS : issues
    ORGANIZATION_MEMBERSHIPS ||--o{ ORGANIZATION_INVITATIONS : creates
    ORGANIZATIONS ||--o{ TENANT_INVITATIONS : issues
    ORGANIZATION_MEMBERSHIPS ||--o{ TENANT_INVITATIONS : creates
    TENANTS ||--o{ TENANT_INVITATIONS : invited
    ORGANIZATION_MEMBERSHIPS ||--o{ MEMBERSHIP_EVENTS : changes

    UNITS ||--o{ LEASES : has_history
    LEASES ||--o{ LEASE_EVENTS : records
    LEASES ||--|{ LEASE_TENANTS : includes
    TENANTS ||--o{ LEASE_TENANTS : occupies
    LEASES ||--o{ RECURRING_INVOICE_SCHEDULES : schedules
    LEASES ||--o{ INVOICES : billed
    RECURRING_INVOICE_SCHEDULES o|--o{ INVOICES : generates
    PAYMENTS ||--o{ PAYMENT_ALLOCATIONS : allocates
    INVOICES ||--o{ PAYMENT_ALLOCATIONS : receives
    PAYMENTS ||--o{ PAYMENT_REFUNDS : refunded
    PAYMENT_REFUNDS ||--o{ REFUND_ALLOCATIONS : reverses
    PAYMENT_ALLOCATIONS ||--o{ REFUND_ALLOCATIONS : reverses
    INVOICES ||--o{ FINANCIAL_EVENTS : records
    PAYMENTS ||--o{ FINANCIAL_EVENTS : records
    PAYMENT_ALLOCATIONS ||--o{ FINANCIAL_EVENTS : records
    PAYMENT_REFUNDS ||--o{ FINANCIAL_EVENTS : records
    PAYMENT_PROVIDER_EVENTS }o--o| PAYMENTS : confirms

    ORGANIZATIONS ||--o{ MAINTENANCE_REQUESTS : owns
    PROPERTIES ||--o{ MAINTENANCE_REQUESTS : receives
    UNITS o|--o{ MAINTENANCE_REQUESTS : concerns
    PROPERTY_STAFF_ASSIGNMENTS o|--o{ MAINTENANCE_REQUESTS : assigned
    MAINTENANCE_REQUESTS ||--o{ MAINTENANCE_EVENTS : records

    ORGANIZATIONS ||--o{ CONVERSATIONS : owns
    CONVERSATIONS ||--o{ CONVERSATION_PARTICIPANTS : includes
    CONVERSATION_PARTICIPANTS ||--o{ MESSAGES : sends
    CONVERSATIONS ||--o{ MESSAGES : contains
    ORGANIZATIONS ||--o{ AUDIT_EVENTS : retains
```

Every organization-owned row has a non-null `organization_id`. Composite foreign keys enforce that every parent and child in an organization-scoped relationship belongs to the same organization.

## Final table contracts

UUID primary keys are used unless a composite key is more natural. Event timestamps use `timestamptz`; lease and invoice-period boundaries use `date`. All currency amounts are integer minor units and carry an explicit `currency='NGN'` check.

| Table | Final columns and integrity contract |
| --- | --- |
| `profiles` | `id` PK/FK to `auth.users(id)`, display name, optional avatar, timestamps. Email is verified using Auth, not profile input. |
| `organizations` | `id`, name, nullable `created_by` Auth user, timestamps, `archived_at`. No owner pointer; ownership is exclusively membership-based. Archive, do not cascade-delete business records. |
| `organization_memberships` | `id`, `organization_id NOT NULL`, `user_id NOT NULL`, `role` (`owner`,`admin`,`staff`), `status` (`active`,`suspended`,`removed`), `joined_at`, timestamps. PK `id`; unique `(organization_id,user_id)`; unique `(organization_id,id)` and `(organization_id,id,role)` for composite FKs. Auth-user FK uses `ON DELETE RESTRICT`; controlled anonymization is separate. A removed membership can be reactivated in place; `membership_events` preserves every role/status interval. |
| `membership_events` | `id`, `organization_id`, `membership_id`, nullable actor, prior/new role and status, reason, `occurred_at`, request ID. Composite FK `(organization_id,membership_id)`; append-only. Every membership role/status change writes an event in the same transaction. |
| `properties` | `id`, `organization_id`, name/address, optional image reference, property type, timestamps, `archived_at`. PK `id`; unique `(organization_id,id)`; FK to organization with restrictive delete. |
| `units` | `id`, `organization_id`, `property_id`, `unit_code text`, description, timestamps, `archived_at`. PK `id`; unique `(organization_id,id)`, `(organization_id,property_id,id)`, and `(organization_id,property_id,unit_code)`; composite FK `(organization_id,property_id)` to properties. |
| `staff_profiles` | `organization_id`, `membership_id`, employment status, `job_title`, timestamps. PK `(organization_id,membership_id)`; composite FK to membership. A trigger prevents profiles for non-staff memberships and requires the profile to be inactive before changing a membership to a different role. Job title never grants access. |
| `property_staff_assignments` | `id`, `organization_id`, `property_id`, `membership_id`, one `permission_profile`, `starts_at`, nullable `ends_at`, timestamps. Unique `(organization_id,property_id,id)`; composite FKs to property and staff profile. `ends_at` must be later than `starts_at`. One active profile per membership/property: partial unique `(organization_id,property_id,membership_id) WHERE ends_at IS NULL`. Close and replace assignment to change access. |
| `tenants` | `id`, `organization_id`, nullable `auth_user_id`, tenant name/contact, status (`prospect`,`active`,`former`,`archived`), timestamps, `archived_at`, `anonymized_at`. PK `id`; unique `(organization_id,id)`; partial unique `(organization_id,auth_user_id) WHERE auth_user_id IS NOT NULL`. An account is optional. Auth deletion unlinks the account but does not delete the tenant or lease history. |
| `organization_invitations` | `id`, `organization_id`, normalized target email, `target_role` (`owner`,`admin`,`staff`), `purpose` (`member`,`bootstrap_owner`), unique token digest, status, expiry, nullable `created_by_membership_id`, nullable `bootstrap_user_id`, nullable redeemer/time, timestamps. Composite FK to creator membership for member invites; Auth FK for bootstrap identity. Member invites allow `admin`/`staff`; an owner invite is allowed only for the one-time bootstrap purpose. Partial unique pending `(organization_id,email)` and one bootstrap-owner invite per organization. CHECK: member purpose requires creator membership and admin/staff role; bootstrap purpose requires no creator membership, bootstrap user, owner role and target identity match. Owners may invite admin/staff; admins may invite staff only. An invitation is not a membership. |
| `tenant_invitations` | Separate table/lifecycle: `id`, `organization_id`, `tenant_id`, required `property_id`, normalized target email, unique token digest, status, expiry, creator membership, nullable redeemer/time, timestamps. Composite FKs to tenant, property and creator membership. The property scope supports leasing staff invitations within assigned properties. An invitation is not a tenant account or membership. |
| `leases` | `id`, `organization_id`, `unit_id`, `start_date date`, nullable exclusive `end_date date`, nullable exclusive `terminated_on date`, status (`draft`,`scheduled`,`active`,`ended`,`terminated`,`void`), positive `rent_minor`, `currency='NGN'`, timestamps, `archived_at`. PK `id`; unique `(organization_id,id)`; composite FK `(organization_id,unit_id)` to units. Terms are immutable once scheduled/active; rent/date/party changes require ending/terminating and creating a new lease, with an event. See lifecycle and exclusion rules below. |
| `lease_tenants` | `organization_id`, `lease_id`, `tenant_id`, tenant role, `is_primary`, `occupancy_start_date`, nullable exclusive `occupancy_end_date`, `created_at`. PK `(lease_id,tenant_id)`; composite FKs to lease and tenant; occupancy interval must be within lease interval; partial unique one primary tenant per lease at a time. Multiple tenant rows per lease are supported. Changes are recorded in `lease_events`. |
| `lease_events` | `id`, `organization_id`, `lease_id`, event type, prior/new status and terms snapshot, nullable actor membership/tenant, occurred time, reason/request ID. Composite FK to lease and actor identity; append-only. Lease transition, tenant membership and permitted pre-commit corrections write events atomically. |
| `recurring_invoice_schedules` | `id`, `organization_id`, `lease_id`, `cadence='monthly'`, `anchor_day`, next `period_start`, due-days offset, status (`active`,`cancelled`), timestamps. Composite FK `(organization_id,lease_id)` to lease; unique `(organization_id,id,lease_id)`. One active schedule per lease with partial unique `(organization_id,lease_id) WHERE status='active'`; cancellation is terminal and a replacement schedule receives a new ID. Amount is taken from the lease and snapshotted on each invoice. |
| `invoices` | `id`, `organization_id`, `lease_id`, nullable `schedule_id`, **required** `period_start date`, **required** exclusive `period_end date`, issue/due dates, positive `amount_minor`, `currency='NGN'`, lifecycle (`draft`,`issued`,`void`), timestamps, nullable `voided_at`, creator and idempotency key. Composite FK `(organization_id,lease_id)` to lease and `(organization_id,schedule_id,lease_id)` to schedule. All nonvoid invoices, including manual/one-off, reserve a billing period. See period constraints below. |
| `payments` | `id`, `organization_id`, positive `amount_minor`, `currency='NGN'`, method/provider, lifecycle (`pending`,`succeeded`,`failed`), provider reference, nullable actor for provider-originated records, non-null idempotency key, timestamps. Unique `(organization_id,id)` and `(organization_id,idempotency_key)`; provider references unique per provider. Settled payment data is immutable. |
| `payment_allocations` | `id`, `organization_id`, `payment_id`, `invoice_id`, positive `amount_minor`, non-null idempotency key, created time. Unique `(organization_id,id)` and `(organization_id,id,payment_id)` for refund references; unique `(organization_id,idempotency_key)` for retry safety; composite FKs to payment and invoice. Many-to-many between payments and invoices. Successful allocations are immutable; corrections use refunds. |
| `payment_refunds` | `id`, `organization_id`, `payment_id`, positive total `amount_minor`, `unallocated_amount_minor` default zero, non-null idempotency key, `currency='NGN'`, lifecycle (`pending`,`succeeded`,`failed`), provider reference, actor, reason, timestamps. Unique `(organization_id,id,payment_id)` and `(organization_id,idempotency_key)`; composite FK to payment. Successful refund data is immutable. |
| `refund_allocations` | `id`, `organization_id`, `payment_id`, `refund_id`, `payment_allocation_id`, positive `amount_minor`. Unique `(refund_id,payment_allocation_id)`. Composite FKs require refund and original allocation to belong to the same payment and organization. Reverses particular invoice allocations; transactional function enforces aggregate limits. |
| `financial_events` | `id`, `organization_id`, exactly one parent (`invoice_id`, `payment_id`, `payment_allocation_id`, or `refund_id`), event type, optional amount, NGN currency, nullable actor, occurred time, non-null operation ID and event sequence, minimal metadata. Composite FKs; check exactly one parent; unique `(organization_id,operation_id,event_sequence)`; append-only. Inserted with the financial operation. Refund allocation detail remains in immutable `refund_allocations`. |
| `payment_provider_events` | `id`, `organization_id`, provider, provider event ID, payment ID, event type, payload digest, processing status, received/processed times, outcome. Unique `(provider,provider_event_id)`; composite FK `(organization_id,payment_id)` to payment. Store a digest and necessary processing metadata, not secret credentials or unnecessary raw payment payload. |
| `maintenance_requests` | `id`, `organization_id`, `property_id`, nullable `unit_id`, exactly one nullable creator identity (`created_by_membership_id` or `created_by_tenant_id`), nullable `assigned_assignment_id`, title/description, status (`open`,`in_progress`,`resolved`,`closed`), priority, timestamps, `archived_at`. Composite FKs enforce same-org property/unit/creator and `(organization_id,property_id,assigned_assignment_id)` assignment consistency. A tenant creator must have an active lease for that unit. Assignment must have an active `maintenance` or `property_manager` profile, enforced by a trigger/transaction operation. |
| `maintenance_events` | `id`, `organization_id`, `request_id`, from/to status, exactly one nullable actor identity (membership or tenant) for user actions, timestamp/detail. Composite FK to request and actor identity; system events may have neither actor. Append-only. |
| `conversations` | `id`, `organization_id`, creator identity, created/archived timestamps. Unique `(organization_id,id)`. One-to-one and group conversations are represented as two or more participants. |
| `conversation_participants` | `id`, `organization_id`, `conversation_id`, exactly one of nullable `membership_id` or `tenant_id`, join/leave/read timestamps. Unique `(organization_id,conversation_id,id)`; composite FKs to conversation, membership and tenant; check exactly one identity reference. Insert trigger requires an active membership or an account-linked tenant in the same organization. Partial unique indexes prevent duplicate membership-identity or tenant-identity participants per conversation. |
| `messages` | `id`, `organization_id`, `conversation_id`, `sender_participant_id`, body, created/edited timestamps, nullable `deleted_at` and idempotency key. Composite FKs `(organization_id,conversation_id)` and `(organization_id,conversation_id,sender_participant_id)` require a sender participant in that conversation. Messages are append-oriented; edits/deletion are controlled and audited. RLS requires the authenticated identity to match an active participant in that conversation. |
| `audit_events` | `id`, `organization_id`, nullable actor, action, entity kind/id, occurred time, request ID and minimized before/after data. Append-only; composite FK to organization. Account retention/anonymization is handled by a separate policy, not destructive cascades. |

### Organization identity and invitations

- `organization_memberships.user_id` is `NOT NULL`. A membership exists only after an authenticated user redeems an invitation. No other operation inserts a membership.
- Invite creation writes only an invitation row. Redemption locks and validates a pending, unexpired invitation, verifies the authenticated identity and confirmed email match, and creates/reactivates the membership plus membership event while consuming the invitation in one transaction. Replay cannot create a second membership.
- Organization onboarding uses a system-issued, one-use `bootstrap_owner` invitation inside the authenticated create-organization transaction. It is immediately redeemed against the creator's verified Auth identity before commit; the organization cannot commit without its initial owner membership. Bootstrap invitations are not user-sent staff/admin invitations and cannot be reused.
- One row per `(organization_id,user_id)` means one primary role in each organization. A person may be owner in Org A and staff in Org B. In the same organization, they may also have an independent linked tenant identity; tenant access is additive only for their own tenant/lease data and does not change the primary organization role.
- The bootstrap owner is established only through the atomic bootstrap invitation redemption. After setup, an active owner may promote an existing admin or staff membership to owner; there is no separate owner invitation path. Suspension/removal cannot be bypassed by redeeming another invitation while the existing membership is suspended; an explicitly removed membership may be reactivated through a fresh invitation and audited event.
- Role changes and reactivation update the stable membership row and append `membership_events`; role changes are not silently overwritten.
- A last-active-owner guard is implemented by a database operation/trigger that locks the organization row before role/status changes and verifies an active owner remains at commit. Organization creation and initial owner membership are atomic. Multiple active owners are allowed.

### Composite foreign-key inventory

Every relationship below includes `organization_id` in both the child and parent key, preventing a valid ID from another organization from being substituted:

- Membership → organization; membership event → membership.
- Property → organization; unit → `(organization,property)`.
- Staff profile → `(organization,membership)`; property assignment → `(organization,property)` and `(organization,membership)`.
- Tenant → organization; tenant invitation → `(organization,tenant)` and `(organization,property)`; member organization invitation → creator `(organization,membership)`.
- Lease → `(organization,unit)`; lease event → `(organization,lease)`; lease tenant → `(organization,lease)` and `(organization,tenant)`; recurring schedule → `(organization,lease)`.
- Invoice → `(organization,lease)` and, when present, `(organization,schedule,lease)`.
- Payment allocation → `(organization,payment)` and `(organization,invoice)`; refund → `(organization,payment)`; refund allocation → same `(organization,payment,refund)` and `(organization,payment,allocation)`.
- Financial event → exactly one of four nullable composite references: `(organization,invoice)`, `(organization,payment)`, `(organization,payment_allocation)`, or `(organization,refund)`.
- Maintenance request → `(organization,property)`, `(organization,property,unit)`, and `(organization,property,assignment)`; maintenance event → `(organization,request)`.
- Conversation → organization; conversation participant → `(organization,conversation)` and exactly one `(organization,membership)` or `(organization,tenant)`; message → `(organization,conversation)` and `(organization,conversation,participant)`.
- Audit event → organization. Actor references may point to Auth identities, but actor identity never determines the organization scope.

Parent tables expose matching unique keys for each composite reference; referenced columns are not assumed unique merely because their ID is globally unique.

Required composite referenced keys include: `(organization_id,id)` on organizations, memberships, properties, tenants, leases, invoices, payments, payment allocations, maintenance requests and conversations; `(organization_id,property_id,id)` on units and property assignments; `(organization_id,id,role)` on memberships; `(organization_id,membership_id)` on staff profiles; `(organization_id,id,lease_id)` on schedules; `(organization_id,id,payment_id)` on payment allocations/refunds; `(organization_id,conversation_id,id)` on conversation participants; and `(organization_id,conversation_id)` on messages. Lease events additionally reference `(organization_id,lease_id)`; maintenance events reference `(organization_id,request_id)`; each financial-event parent column references the corresponding table's `(organization_id,id)` key. Additional parent keys are listed on the table contracts above.

### CHECKs, unique indexes, triggers and transaction operations

**Row-level CHECK constraints:** role/status/cadence/profile values are constrained enums; `organization_id` and membership `user_id` are non-null; active membership requires an authenticated identity; staff assignment end is after start; lease rent and financial amounts are positive; currency is NGN; lease end is after start; terminated lease has `start_date < terminated_on` and `terminated_on < end_date` when a finite contract end exists; ended lease has finite end; only terminated leases carry `terminated_on`; invoice periods are non-null and `period_start < period_end`; schedule cadence is monthly, anchor is 1–31 and due-day offset is nonnegative; invitation purpose/target-role/creator fields agree; exactly one invoice/payment/payment-allocation/refund parent is set on a financial event; exactly one membership/tenant identity is set on a conversation participant and maintenance creator; a system maintenance event may have no actor; primary tenant uniqueness is per lease. Aggregate rules (allocation totals, refund component totals, last owner) are enforced by transaction operations/triggers, not cross-row `CHECK`s.

**Unique and partial unique constraints:**

- Membership `(organization_id,user_id)`; membership composite reference keys `(organization_id,id)` and `(organization_id,id,role)`.
- Tenant `(organization_id,id)` and linked account `(organization_id,auth_user_id)` only when linked.
- Invitation token digest; one pending invite per `(organization_id,normalized_email)` within each invitation table; at most one bootstrap-owner invite per organization.
- Property `(organization_id,id)`; units `(organization_id,property_id,id)` and `(organization_id,property_id,unit_code)`.
- Property assignment `(organization_id,property_id,id)` and one open assignment per `(organization_id,property_id,membership_id)`.
- Schedule `(organization_id,id,lease_id)` and one active schedule per `(organization_id,lease_id)`.
- Invoice exact-period partial unique `(organization_id,lease_id,period_start,period_end) WHERE lifecycle_state <> 'void'` for nonvoid sources; unconditional unique `(organization_id,schedule_id,period_start)` (NULL schedule IDs remain distinct); invoice-generation operation idempotency key.
- Payment, allocation and refund operation idempotency keys scoped to organization; provider reference and event `(provider,provider_reference)` / `(provider,provider_event_id)`.
- Refund allocation unique per refund/original allocation pair; conversation participant unique per membership identity or tenant identity; audit/financial operation event sequence unique within its operation.

**Exclusion constraints:** leases reserve `daterange(start_date, CASE WHEN status='terminated' THEN terminated_on ELSE end_date END, '[)')` by `(organization_id,unit_id)` for `scheduled`, `active`, `ended`, and `terminated`; invoices reserve `daterange(period_start,period_end,'[)')` by `(organization_id,lease_id)` for `draft` and `issued`. Both use a GiST index with `btree_gist`. Voiding the invoice or voiding a never-effective lease releases the reservation; ended/terminated lease history does not.

**Triggers and transaction functions:**

- Deferred owner-invariant trigger and owner/membership mutation operation serialize on the organization row; they append `membership_events` and reject a commit with no active owner.
- Staff profile/assignment validation rejects non-staff membership and prevents assignment end-time/profile changes from leaving open maintenance work assigned to an invalid capability.
- Lease lifecycle function validates allowed transitions, date rules and terminated/ended boundaries; a terminated lease must end before its contractual end (otherwise it ends naturally); the exclusion constraint arbitrates concurrent occupancy writes. It appends `lease_events` on every transition and tenant-period change. Active/scheduled lease terms are immutable; amendments end the prior lease and create a new one at a non-overlapping boundary.
- Invitation redemption functions (organization-member and tenant separately) lock invitation rows, require `auth.uid()`, verified matching email, pending/unexpired state and one-time status. Member redemption creates membership/profile/event in one transaction; tenant redemption links the existing tenant to the Auth user and consumes the invite without creating an organization membership. Organization bootstrap internally creates and redeems its bootstrap-owner invitation in the same transaction.
- Monthly invoice generation locks the schedule, derives the period from the original anchor day, snapshots lease rent/currency and performs an idempotent insert; the period unique/exclusion constraints remain the final concurrency guard.
- Manual/provider payment operation, allocation, refund and webhook processing use row locks and idempotency keys as defined in Financial behavior. They append `financial_events` within the same transaction.
- Maintenance operations validate tenant occupancy, assignment profile and allowed status transitions; conversation creation requires at least two distinct authenticated users in one organization; participant operation validates same-org identity and active/link status. Message sender must be an existing participant row.
- Audit/membership/financial events reject `UPDATE` and `DELETE` for ordinary roles and are written only by approved operations/triggers.

All trigger/function writes are transactional. Revoke default `EXECUTE`; expose only the specific authenticated or server-side entry points needed by their caller.

### Lease lifecycle and occupancy constraint

`end_date` is exclusive. A lease from June 1 to July 1 occupies June 1–30; another may start July 1.

| Status | Meaning | Included in unit overlap exclusion? |
| --- | --- | --- |
| `draft` | Unsigned/nonbinding proposal; no occupancy reservation. May be edited or voided. | No |
| `scheduled` | Committed lease whose occupancy starts in the future (or awaits activation). Reserves its full contractual range. | Yes |
| `active` | Lease in effect. Reserves from `start_date` through exclusive `end_date`, or indefinitely when end is null. | Yes |
| `ended` | Natural completion. Requires a finite `end_date` and retains its full historical range. | Yes, as historical range |
| `terminated` | Early termination after occupancy began. Requires `terminated_on > start_date` and, if a contract end exists, `terminated_on < end_date`; that date is the exclusive vacate boundary. Retains the actual occupied range. | Yes, using `terminated_on` as upper bound |
| `void` | Never-effective/cancelled record retained for audit. | No |

Allowed transitions: `draft → scheduled|void`; `scheduled → active|void`; `active → ended|terminated`. Ended, terminated and void are terminal. A scheduled commitment cancelled before it becomes effective is voided; if it has become effective, the operation first activates it and then terminates it at a valid vacate boundary in the same transaction. A transaction function verifies date/status transitions and prevents an active lease before its start or an ended lease before natural end. Lease tenant occupancy windows are bounded by the lease’s effective range. A deferred GiST exclusion constraint uses organization, unit and the effective half-open range for `scheduled`, `active`, `ended`, and `terminated`. It excludes `draft`/`void`. Thus history remains protected while a terminated lease stops reserving the unit on its vacate date.

### Invoice period and lifecycle constraints

- Every invoice has a non-null `period_start < period_end`, whether schedule-generated or manually issued. `schedule_id` is nullable, but no invoice can omit its service period.
- A partial unique constraint on `(organization_id,lease_id,period_start,period_end) WHERE lifecycle_state <> 'void'` applies to every nonvoid invoice, not only scheduled rows. An exclusion constraint also prohibits overlapping nonvoid periods for the same organization and lease. This prevents a one-off invoice with slightly different boundaries from bypassing a recurring period. Voided invoices remain history and release the period for a controlled replacement.
- An unconditional unique constraint on `(organization_id,schedule_id,period_start)` gives schedule generation a stable retry key; PostgreSQL permits multiple NULL schedule IDs, so one-off invoices use the shared nonvoid period constraints. A voided scheduled period remains consumed by that schedule; correction reissue uses a manual replacement invoice. The schedule FK includes organization and lease, so a schedule belonging to another lease/org cannot be attached.
- V1 permits at most one invoice period per lease at once. Combine rent/charges into that invoice; adding separately invoiced concurrent charge categories requires an explicit invoice-line/charge-kind design later.
- Invoice lifecycle is `draft → issued → void`. `paid`, `partially_paid`, and `overdue` are derived from balance and due date; they are not stored lifecycle values.
- Only `issued` invoices may receive successful allocations. Draft and void invoices reject allocation. Voiding is permitted only when net applied balance is zero; any settlement is first reversed through the refund process. An issued invoice’s amount/period cannot be edited. Corrections use void/reissue and financial events.
- Monthly schedules anchor to the lease start day. Each month’s anniversary is recalculated from the original anchor day (e.g. Jan 31 → Feb 28 → Mar 31), clamping to the month’s last day without drifting the anchor. First period begins on the lease start date; each period end is the next anniversary and is exclusive. Issue at period start; due date is issue date plus the configured integer day offset. No automatic proration in v1.

## Financial behavior and transaction invariants

Payment lifecycle is `pending → succeeded|failed`; `succeeded` and `failed` are terminal. Pending or failed payments cannot be allocated. A provider settlement changes a pending payment to succeeded once; later corrections are separate refund/reversal operations, never edits to the settled amount or status. Refund lifecycle is `pending → succeeded|failed`; terminal outcomes cannot be rewritten. Pending refunds reserve the affected refundable balances until a terminal provider/manual result is recorded.

### Allocations and balances

- One successful payment may allocate to many invoices; an invoice may receive many successful payments.
- A payment may have an unallocated balance. `available_unallocated = successful payment amount − successful gross allocations − pending or successful refunds of unallocated funds`. A failed refund releases its reservation. Refunding a previous allocation does not make that cash available for reallocation.
- An invoice’s net applied amount is `successful payment allocations − successful refund allocations`. Outstanding balance is `invoice amount − net applied amount`. It may never become negative.
- Pending and failed payments cannot have successful allocations. Allocation is allowed only when payment is `succeeded` and invoice lifecycle is `issued`.
- A refund may reverse one or more specific allocations. It may also include an explicitly recorded unallocated-payment refund amount. For every refund: total equals allocation reversals plus its unallocated refund component. Pending and successful refunds reserve balances; failed refunds release reservations. An allocation reversal cannot exceed the unreversed balance of that allocation; an unallocated refund cannot exceed the payment’s current unallocated balance.
- Partial allocation and partial refund are supported. A refund is a new immutable transaction, not an edit to payment or allocation rows.

### Concurrency, idempotency and manual operations

- Direct client writes to payments, allocations, refunds, provider-event and financial-event rows are not granted. A transaction function performs validation, locks the payment and affected invoices/allocations in stable ID order, checks balances/currencies/statuses, inserts records and appends events atomically.
- Payment allocation locks the payment and each invoice before calculating available balances. Concurrent allocations against one invoice serialize; none may over-allocate it. Use unique per-operation idempotency keys so a retry returns the original result.
- Refund operation locks the payment and all reversed allocations in stable ID order, validates remaining refundable amounts including other pending reservations and unallocated funds, writes the refund/reversal rows and financial events atomically. Unique idempotency keys prevent duplicate refunds on retry. A pending refund does not reduce invoice balance; only a succeeded refund does.
- Provider requests happen outside the database transaction with provider idempotency keys. Provider webhooks first claim `(provider,provider_event_id)` under a unique constraint and store a payload digest. The same event ID/digest returns the recorded outcome; the same ID with a different digest is rejected and surfaced for review. Payment state, allocations and event rows change in one transaction. Provider calls remain server-side.
- Owners and admins may record manual payments. Staff with `finance` permission may also record a manual payment after confirming receipt. The operation records actor, method, amount, currency, idempotency key and financial event; only confirmed receipts are recorded as succeeded.
- Refund authorization is owner/admin only in v1. Finance staff cannot initiate refunds.
- Corrections never silently overwrite settled records. Before settlement, void and reissue. After settlement, refund affected allocations as needed, then void/reissue. Automatic proration and credit notes are deferred; if a business case requires carrying forward a credit instead of refunding/reissuing, add an explicit credit-note design before implementing that workflow.

### Financial checks, keys and supporting indexes

- Checks: all amount values positive (zero allowed only for explicitly defined event metadata and the refund's optional unallocated component); `currency='NGN'`; `period_start < period_end`; valid lease date ordering; nonnegative due offset; invoice lifecycle constraints. Refund total/component equality and all cross-row aggregate rules run only through transaction functions/triggers, not unsupported cross-table `CHECK`s.
- Unique/idempotency keys: membership `(org,user)`; tenant account `(org,auth_user)` where linked; pending invitation `(org,email)` by invite table; invitation token digest; one active schedule `(org,lease)`; invoice exact period among nonvoid invoices and schedule-period unique `(org,schedule,period_start)`; payment operation key; allocation operation key; refund operation key; provider `(provider,event_id)`; message/event operation IDs as applicable.
- Lease exclusion: GiST over `(organization_id,unit_id, effective daterange)` for `scheduled|active|ended|terminated`.
- Invoice exclusion: GiST over `(organization_id,lease_id,daterange(period_start,period_end,'[)'))` for lifecycle other than `void`; this prevents any source from issuing a second overlapping period.
- Read indexes: memberships `(user_id,organization_id,status)` and `(organization_id,status,role)`; properties/units by org and parent; assignments by org/property and org/member; tenants by `(organization_id,auth_user_id)` and normalized email; leases by `(organization_id,unit_id,start_date)` and lease-tenants by tenant/lease; invoices by `(organization_id,due_date)` and lease/period; allocations by payment and invoice; refunds by payment; events by `(organization_id,occurred_at DESC)`; conversations/participants/messages by `(organization_id,conversation_id,created_at)`.
- PostgreSQL does not automatically index every referencing FK. Add indexes for FK columns used for reads/deletes and test query plans once representative data exists.

## Staff permission profiles

One active permission profile per staff membership/property is the v1 rule. Changing access closes the existing assignment and opens a new one. Job title (`manager`, `cleaner`, `electrician`, etc.) is descriptive only; it is never checked by RLS or a transaction function.

| Profile | Tables and allowed operations on assigned properties | Explicit exclusions |
| --- | --- | --- |
| `property_manager` | Read/update property and units; create/archive units (no hard delete); read/update tenant operational details; read leases and occupancy; create/update maintenance requests and assign them only to eligible assignments; read invoice/balance summaries; read/participate in conversations. | Cannot change organization memberships, invite staff/admins, edit lease terms/schedules, record/allocate/refund payments, view payment-provider details, or access unassigned properties. |
| `maintenance` | Read property/unit essentials and minimum tenant contact needed for a work order; read assigned-property maintenance requests; update permitted status fields and append maintenance events; receive assignments only through an eligible maintenance/property-manager assignment. | No tenant invitation, lease/schedule changes, billing/payment access, staff management, or other property access. Cannot edit/delete history events. |
| `leasing` | Read property/units; create/update tenant records for assigned property; issue tenant invitations scoped to that property; create and transition leases through approved functions; create/update/cancel monthly schedules; read invoice lifecycle and balance summaries; converse with valid participants. | Cannot invite staff/admins, change membership/permission assignments, record/allocate payments, refund, change settled invoice data, or access unassigned properties. |
| `finance` | Read assigned property/unit basics and minimum tenant/lease identifiers; read invoice/payment/allocation/refund/financial-event details; create manual successful payment records and allocate through transaction functions; issue/void eligible one-off invoices through a protected operation. | Cannot change lease/rent/schedule terms, edit settled records, invite users, alter staff access, or issue refunds in v1. |
| `read_only` | Select assigned property/unit, minimal tenant identity, lease/occupancy, invoice balance summaries, and maintenance status. | No writes, no payment method/provider/refund detail, no invitations, memberships, generic audit, or unassigned-property reads. |

Owners can perform all organization operations, including owner/member management and refunds, subject to the last-owner invariant. Admins can manage the organization’s operations and finances, invite staff/tenants, and issue refunds, but cannot invite/promote another admin, create/remove owners, or archive the organization. Both owners and admins can access organization-wide records. Tenants can read their own linked tenant record, leases, invoice balances, payment receipts/refunds, maintenance requests and conversations; tenants cannot mutate the financial ledger. Anonymous access is denied.

## Maintenance and messaging constraints

- A maintenance request stores `assigned_assignment_id`, not a bare staff user ID. Composite FK `(organization_id,property_id,assigned_assignment_id)` references an assignment on the same property. A trigger/transaction operation confirms the permission profile is `maintenance` or `property_manager` and the assignment is active. Closing an assignment requires open work to be reassigned or explicitly left unassigned under an audited operation. A tenant can submit only for a unit with their active lease; staff can act only within assigned-property capabilities.
- A conversation is scoped to one organization. `conversation_participants` has exactly one identity FK: same-org organization membership or same-org tenant. A trigger requires active membership, or a linked tenant account, when adding a participant. Partial unique indexes prevent duplicate identity rows in a conversation. The creation operation requires two distinct Auth user IDs, so one user’s member and tenant identities cannot satisfy the minimum by themselves.
- Composite FK `(organization_id,conversation_id,sender_participant_id)` requires each message sender to be a participant in that exact conversation. RLS allows only active participants to read/send within it. A group message is visible to participants in that conversation only. Cross-org participant insertion and message reads are denied.
- A user who is both a staff member and a tenant in one org may participate through either identity; each identity still sees only its allowed rows. Removing/suspending a membership revokes membership-derived conversation access without affecting tenant-derived access if the tenant relationship remains valid.

## RLS and database privilege strategy

RLS and policies are part of the initial schema. To maintain the E3 release boundary, the initial schema creates the policies but grants no ordinary client table privileges before E4. E4 may add only grants justified by tests; policies and grants are separate gates.

| Resource | Owner | Admin | Staff | Tenant | Anonymous |
| --- | --- | --- | --- | --- | --- |
| Organization/profile basics | Org-wide | Org-wide operational fields | Minimal assigned-org data | Minimum own tenancy context | Deny |
| Memberships/events | Manage roles/invitations; owner changes via invariant function | Read roster; invite staff only | Own membership/events only | Deny | Deny |
| Property, unit, assignment | Org-wide; manage staff access | Org-wide; manage staff assignments | Assigned property and profile capabilities | Units tied to own leases | Deny |
| Tenant and invitations | Org-wide | Org-wide | Per capability; leasing can invite only for assigned property | Own linked tenant record | Deny |
| Lease/schedule/invoice | Org-wide | Org-wide | Leasing changes lease/schedule; finance can issue eligible invoice; other profiles read only as matrix | Own lease and derived invoice status | Deny |
| Payments/refunds/events | Org-wide; refunds via function | Org-wide; refunds via function | Finance can record/allocate manual payment; no refunds | Own receipts/refund records read-only | Deny |
| Maintenance | Org-wide | Org-wide | Assigned-property maintenance capability | Own leased-unit request/status | Deny |
| Conversations/messages | Org data only if participant | Org data only if participant | Participant access only | Participant access only | Deny |
| Audit | Org-wide | Org-wide, sensitive fields minimized | Own/explicitly permitted operational events | No generic audit | Deny |

Guardrails:

1. Explicitly revoke table, sequence and function privileges from `PUBLIC`, `anon`, and `authenticated`; never grant browser roles `TRUNCATE`.
2. Review default privileges for the actual migration-owner role and revoke privileges per object as defense against Supabase defaults.
3. Grant only required operations after E4; use column grants or transaction RPCs for membership, invitation redemption, lease transitions, invoice generation, allocation, refund and webhook paths.
4. Internal helpers live in a non-exposed schema. `SECURITY DEFINER` functions pin `search_path`, fully qualify names, validate `auth.uid()`, revoke default public execution and grant execution narrowly.
5. Policies derive roles from database memberships and tenant links, never client-editable user metadata or email alone.
6. Staff policies check active membership, active property assignment and permission profile. Tenant policies check linked tenant plus lease relationship. Conversation policies check same-org active participation.
7. Tests assert RLS flags, policies and effective privileges. Missing grant or policy fails closed.

Supabase documents grants and RLS as separate checks and recommends testing allowed and denied operations ([RLS and grants](https://supabase.com/docs/guides/database/postgres/row-level-security), [database function privileges](https://supabase.com/docs/guides/database/functions)).

## Clean migration structure and bootstrap

```text
supabase/
  config.toml
  migrations/
    <new-timestamp>_estify_initial_schema.sql
  seed.sql
  tests/
    database/
      schema_integrity.test.sql
      privileges.test.sql
      organization_rls.test.sql
      membership.test.sql
      lease_billing.test.sql
      maintenance_messaging.test.sql
```

One initial migration creates the complete final schema from empty state: extensions/types; private helper schema; identity/organizations; properties, units, tenants and separate invitation tables; leases; invoice/payment/refund/event ledger; maintenance, conversations/messages and audit; composite constraints and indexes; invariant/transaction functions and triggers; RLS policies; explicit ordinary-role revokes. No compatibility columns, backfills, staging tables, or legacy paths. Future changes use new forward-only migrations.

CI starts an ephemeral local Docker Supabase stack, runs `supabase db reset --local` to prove empty bootstrap, runs pgTAP and applicable integration tests, and stops the stack with cleanup in an always-run step. It receives no hosted project ref, access token, DB password or production credentials. Never add `--linked` or `--db-url` to CI reset commands. A remote project must be inventoried and explicitly confirmed before any human chooses to deploy or reset it; no remote reset is automated. Supabase documents local reset as rebuilding from repository migrations and remote reset as destructive ([local migrations](https://supabase.com/docs/guides/local-development/database-migrations), [CLI reset](https://supabase.com/docs/reference/cli/supabase-db-reset)).

## E2 testing requirements

Retain Vitest, Playwright, pgTAP, deterministic local fixtures and GitHub Actions. Replace the previous 17-table baseline assertions with tests for this schema. Test fixtures create two organizations, multiple owners, admins, staff with all profiles, unassigned staff, linked/unlinked tenants, a dual-identity user, and a user without membership. All IDs and identities are fake and disposable.

### Bootstrap, catalog and grants

- Empty local reset succeeds and creates all expected tables, enums, indexes, composite FKs, exclusions, checks, functions and triggers.
- Every exposed application table has RLS enabled and every intended API table has its specified policies.
- Before E4, `anon` and `authenticated` cannot select or mutate protected tables/sequences; neither has `TRUNCATE` or function execution on internal operations.
- After E4, assert exact per-role grants, no unexpected `PUBLIC` grants, function execution boundaries and non-exposure of helper schema.
- Assert membership `user_id` is non-null; invitations can exist without a target membership; redemption creates membership and event atomically.
- Test composite FK failures for cross-org properties/units, memberships/assignments, tenant/lease, invoice/schedule/lease, payments/invoices, maintenance assignments and conversation participants/messages.

### RLS and role tests

- Owner/admin/staff/tenant in Org A cannot read or mutate Org B records; anonymous and no-membership users have no access.
- Multiple owners can operate independently; last owner cannot be removed/demoted. Admin may invite staff, cannot invite/promote admin or change owners. Staff invitations and tenant invitations are distinct.
- A user can be owner in Org A and staff in Org B. A user can also be a tenant in the same org as their primary role, but receives only the union of their explicit membership and tenant-linked access.
- Test each staff permission profile’s positive and negative table/operation cases. Changing `job_title` alone never changes privileges.
- Tenant row/lease/invoice/payment/maintenance/message access is limited to that tenant’s account-linked identity and relevant relationship.
- Group conversation participants can read/send within that organization conversation; nonparticipants and all cross-org participants are denied.
- Exercise allowed and denied `SELECT`, `INSERT`, `UPDATE`, `DELETE` for `anon` and authenticated JWTs. Test data visibility and affected row counts, not only policy metadata.

### Invariants, transactional and concurrent tests

- Last-owner: multiple owners succeed; final removal fails. Two independent connections concurrently removing the last two owners cannot both commit.
- Lease lifecycle: validate every allowed transition and reject invalid transitions; draft/void do not reserve; scheduled/active reserve; ended retains history; terminated reserves only through `terminated_on`; overlapping ranges fail; adjacent half-open ranges succeed; concurrent overlapping insertions cannot both commit.
- Invoice periods: all invoices require valid non-null periods; recurring schedule must match the same org and lease; duplicate exact or overlapping periods fail for both scheduled and manual invoices; void periods may be reissued only after prior settlements are correctly reversed.
- Schedule generation: lease-start-day anchors and month-end clamping are stable (including Jan 29–31 leap/non-leap cases); retries and concurrent generation create one invoice per schedule period.
- Payment operations: one payment to many invoices, many payments to one invoice, unallocated balance, partial allocation, exact balance, over-allocation rejection, and pending/failed allocation denial.
- Allocation concurrency: concurrent payment allocations against one invoice serialize without negative balance; retries with the same idempotency key return one result.
- Refunds: partial/full refunds reverse specific original allocations; pending refunds reserve balances, failed refunds release them; unallocated refunds cannot exceed free payment balance; allocation reversal cannot exceed the original allocation’s unreversed amount; duplicate and concurrent refunds are idempotent and cannot over-refund.
- Manual payment: owner/admin/finance operations succeed with actor audit; other roles fail. Refund operation is owner/admin-only.
- Provider webhook: duplicate provider event ID/digest is a no-op returning prior result; event ID with different payload digest is rejected; duplicate settlement/refund events do not duplicate ledger changes.
- Atomic event tracking: failed allocation/refund/webhook transaction leaves no partial financial events or state changes. Settled rows cannot be silently updated/deleted.
- Anonymization/retention: business rows and events remain; identity fields are handled under separate retention policy.

Concurrency cases require two independent database connections with synchronization barriers; sequential pgTAP statements alone are not sufficient. Keep concurrency harness local-only and run it against the disposable CI Supabase stack.

## Final v1 decisions

- One primary role per user per organization; roles can differ across organizations.
- Tenant identity is independent and may coexist with a membership in the same organization. Tenant data access remains relationship-specific.
- One active permission profile per staff/property assignment. Job title grants nothing.
- Lease end is exclusive; month-end clamping uses the original lease-start day.
- Monthly billing begins on the lease start date, issues at each period start and is due a configured whole number of days later.
- No automatic proration or credit notes in v1. Correct invoice errors by void/reissue and, when settled, explicit refund/reversal operations.
- Owners/admins and authorized finance staff may record manual payments. Only owners/admins may refund initially.
- One-off invoices must have a period and cannot overlap an existing nonvoid period for that lease. V1 has one invoice per lease period; combine charges on that invoice.
- Individual and group conversations use the same organization-scoped participant model.

## Remaining decisions and blockers

No schema-design blocker remains for implementation from an empty local database. Account deletion, pseudonymization fields, legal retention periods and tenant contact-data erasure timelines should be documented as a separate operational/privacy policy. V1 retains the Auth subject while organization membership history references it; a controlled anonymization operation scrubs profile/contact PII and revokes access while preserving stable IDs and audit/financial history. Tenant account links may be nulled without deleting the tenant. If policy later requires hard deletion of Auth subjects while retaining membership history, introduce a dedicated immutable subject/tombstone identity before enabling that deletion path.

Provider selection, provider-specific verification fields and webhook authentication are integration configuration, not blockers for the provider-neutral ledger and idempotency schema. If launch requires a non-refund correction to remain as tenant credit rather than refund/reissue, credit notes must be designed before that workflow is built.
