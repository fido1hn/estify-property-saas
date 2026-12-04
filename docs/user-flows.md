# User Flows

This document describes the expected workflows and whether the repository currently demonstrates them end to end.

## Owner Signup

1. The owner opens signup.
2. Supabase Auth creates the account.
3. The application creates or collects profile and organization data.
4. In the greenfield database, `bootstrap_organization()` creates the organization and caller's initial owner membership atomically.
5. The owner is routed to the dashboard.

**Current status:** the database bootstrap RPC is implemented and tested. The app still writes the legacy `user_roles` contract and is not yet wired to this RPC.

**Verify before release:** app/RPC integration, auth failure recovery, duplicate signup, organization selection, profile loading and RLS.

## Organization and Property Setup

1. The owner creates an organization.
2. The owner creates a property.
3. The property is associated with the organization.
4. Units are created or represented for the property.
5. The owner views the property and occupancy information.

**Current implementation:** property CRUD and unit data access exist. E4's canonical occupancy source is `leases` plus `lease_tenants`; the current frontend service contract has not yet been integrated with that model.

**Remaining work:** stabilize unit creation/editing and organization/member administration.

## Tenant Invitation

1. An owner/admin, or appropriately assigned leasing staff member, creates a tenant invitation for an existing eligible organization tenant/property relationship.
2. The database stores a token digest and expiry, and returns the raw token only once at creation.
3. The tenant authenticates with a confirmed matching email and redeems the invitation.
4. The transaction RPC locks and validates the invite, links that tenant identity to Auth, expires competing pending invites and writes audit history atomically.

**Current status:** the database lifecycle is implemented and tested. It does not create organization membership and does not require a lease. The current frontend/Edge Function flow is not yet integrated with these RPCs.

## Staff Invitation

Organization staff invitations are separate from tenant invitations. Redemption creates/reactivates an organization membership with the invited role. Staff access is then controlled by an active staff profile and explicit property permission assignments. Suspension, removal and promotion close active/future grants while preserving history.

**Current status:** database transactions and authorization are implemented and tested. Application integration remains pending.

**Verify:** invite redemption, inactive/active staff state, assignments and organization isolation.

## Maintenance Request

1. A tenant or authorized user opens maintenance.
2. The user describes and submits a request.
3. The request is stored with status and priority.
4. Staff or administrators update the status.
5. Maintenance events record status transitions.

**Current limitation:** the create service has placeholder property/unit IDs and comment fields that must be replaced with real relationships.

**Required completion:**

- Resolve tenant, unit and property from the authenticated tenant context.
- Enforce who can create and update requests.
- Add status transition rules.
- Record the status-changing user.
- Support assignment to staff.
- Define resolution and closure behavior.

## Billing

1. A lease is selected.
2. An invoice is created for a rent amount and due date.
3. The invoice is visible to authorized organization and tenant users.
4. Payments are recorded against the invoice.
5. Invoice status changes to paid or overdue according to defined rules.

**Current status:** E4.3.1 lease and occupancy lifecycle operations exist in the database. Invoice generation and payment/refund transactions remain deferred, and the frontend is not integrated with the greenfield lease model.

## Messaging

1. The user selects a contact.
2. The application loads message history.
3. A new message is inserted with sender and receiver IDs.
4. The UI refreshes or invalidates chat state.

**Remaining work:** contact discovery and RLS, unread state, pagination, real-time subscriptions and file/voice/video behavior.
