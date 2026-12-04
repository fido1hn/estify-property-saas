# Architecture

## System Overview

Estify is a React single-page application backed directly by Supabase services. It avoids an application-server tier for ordinary CRUD while using Supabase Auth, PostgreSQL and Edge Functions for identity and privileged workflows.

```text
Browser
  |
  | React Router and protected route composition
  v
React 19 application
  |-- React Query server-state cache and mutations
  |-- React Hook Form
  `-- Role-aware navigation and pages
  |
  v
Supabase JavaScript client
  |-- Auth
  |-- PostgreSQL
  |-- Row Level Security
  |-- Storage
  `-- Edge Functions
```

## Frontend Structure

| Area | Responsibility |
| --- | --- |
| `App.tsx` | Route composition, auth/session guard and role guard |
| `contexts/AuthContext.tsx` | Session, profile and role state |
| `components/layouts/` | Application and authentication layouts |
| `pages/` | Screen-level composition |
| `hooks/` | Queries, mutations, invalidation and UI state |
| `services/` | Supabase reads, writes and transformations |
| `types/` | Generated database types and UI domain types |
| `utils/` | Role mapping and shared constants |

## Main Data Flow

1. `AuthContext` restores the Supabase session.
2. The profile and role queries load the user's application identity.
3. Protected routes require an authenticated session.
4. Role routes validate the database role before rendering a page.
5. Page components use React Query hooks for server state.
6. Hook mutation callbacks invalidate relevant query keys.
7. Supabase executes database operations.
8. PostgreSQL RLS remains the final server-side authorization boundary.

## Authentication Flow

Supabase owns account credentials and sessions. The application also stores a profile and role record in public tables.

The current frontend auth context restores the Supabase session, subscribes to auth state changes and loads `profiles` plus the legacy `user_roles` record. The greenfield database uses `organization_memberships` for organization-specific owner/admin/staff roles and separate linked tenant identities. Frontend integration with that model is not complete; the current app must not be represented as compatible with the new migrations until its auth/data services are migrated and tested.

The greenfield database uses profiles, organization memberships, staff profiles/assignments and Auth-independent tenant records. It has no `user_roles` compatibility table. The frontend's current `user_roles` query is therefore an integration gap, not the new database authorization model.

## Authorization Model

The application recognizes four UI roles:

- Owner
- Admin
- Staff
- Tenant

Frontend route guards improve navigation and user experience, but they are not an authorization boundary. Organization-scoped database access must be enforced with RLS.

The E4.1/E4.2 migrations provide the greenfield organization membership, property-scoped staff and linked-tenant authorization model, RLS policies and restricted client grants. E4.3.1 adds authenticated transaction RPCs for organization/membership, invitation, staff lifecycle and lease operations. The React route guards remain a UI convenience; PostgreSQL/RPC authorization is the security boundary. See [Database](database.md) and the approved [E3 architecture](e3-greenfield-database-architecture.md).

## Invite Redemption

The greenfield database keeps organization membership invitations separate from tenant identity invitations. A tenant invitation links only the authenticated, confirmed email to the invited organization-owned tenant record; it does not create an organization membership. E4.3.1 performs creation, revocation and redemption through transaction RPCs that store token digests and revalidate authorization. The existing frontend/Edge Function paths have not been integrated with these RPCs. Service-role credentials are not part of this RPC privilege model and must never be bundled through a Vite `VITE_*` variable.

## State Management

TanStack Query is the source of truth for most server data. Mutations:

- Send Supabase writes
- Surface errors through React Hot Toast
- Invalidate relevant cached query keys after success

The application does not currently use one global domain state library. React context is reserved for auth and local page state remains local where possible.

## Storage

Property image URLs are stored in the property record. The property service constructs public URLs and supports both URL values and file uploads to the `property-images` bucket.

Storage bucket policies and production retention behavior should be documented and tested explicitly.

## External Services

Google Gemini integration code exists for maintenance summarization, but the active UI workflow is paused. No production AI dependency is required for the core property-management flow.

## Deployment Shape

The expected baseline is:

- Static React/Vite frontend
- Hosted or local Supabase project
- Supabase migrations applied from version control
- Edge Functions deployed separately
- Demo/seed data kept outside production

## Architectural Limitations

- CRUD services call Supabase directly from the browser.
- Privileged operations require a deliberately restricted server boundary.
- The new database authorization and transaction layers are not yet wired to the frontend, which still reads the legacy `user_roles` contract.
- Maintenance creation still needs correct property/unit tenant resolution.
- E4.3.1 does not yet provide invoice, payment/refund, maintenance or messaging transaction operations.
- Some dashboard figures and billing values are presentation/demo data.
- No background worker or queue is required by the current MVP, but recurring invoices and notifications would eventually need one.
