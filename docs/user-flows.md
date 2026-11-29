# User Flows

This document describes the expected workflows and whether the repository currently demonstrates them end to end.

## Owner Signup

1. The owner opens signup.
2. Supabase Auth creates the account.
3. The application creates or collects profile and organization data.
4. The owner role is assigned.
5. The owner is routed to the dashboard.

**Verify before release:** auth failure recovery, duplicate signup, organization ownership, profile loading and RLS.

## Organization and Property Setup

1. The owner creates an organization.
2. The owner creates a property.
3. The property is associated with the organization.
4. Units are created or represented for the property.
5. The owner views the property and occupancy information.

**Current implementation:** property CRUD and unit data access exist. Occupancy is calculated from active `unit_occupants` in the property detail service.

**Remaining work:** stabilize unit creation/editing and organization/member administration.

## Tenant Invitation

1. An owner or authorized administrator creates a tenant invitation code.
2. The invite record is stored with organization and expiration state.
3. The tenant signs up and submits the code.
4. The tenant invite Edge Function validates pending status and expiration.
5. The function creates the tenant record and role.
6. The invite is marked redeemed.

**Verify:** authorization, code uniqueness, expiration, replay behavior and partial-failure recovery.

## Staff Invitation

The staff flow mirrors tenant invitation but creates a staff record and staff role.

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

**Current status:** database entities and basic invoice reads/deletes exist. The end-to-end transaction workflow is incomplete.

## Messaging

1. The user selects a contact.
2. The application loads message history.
3. A new message is inserted with sender and receiver IDs.
4. The UI refreshes or invalidates chat state.

**Remaining work:** contact discovery and RLS, unread state, pagination, real-time subscriptions and file/voice/video behavior.
