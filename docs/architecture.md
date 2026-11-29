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

The auth context:

- Calls `supabase.auth.getSession()` during initialization.
- Subscribes to auth state changes.
- Loads `profiles` and `user_roles` for the authenticated user.
- Exposes a combined loading state to route guards.

The database uses distinct `profiles`, `tenants`, `staff` and `user_roles` records instead of relying only on Auth metadata.

## Authorization Model

The application recognizes four UI roles:

- Owner
- Admin
- Staff
- Tenant

Frontend route guards improve navigation and user experience, but they are not an authorization boundary. Organization-scoped database access must be enforced with RLS.

The current migration includes organization ownership policies for organizations and properties, unit policies for owners and occupants, invite policies for owners and basic policies for profiles and roles. Coverage for every domain table must be reviewed before claiming a complete multi-tenant model.

## Invite Redemption

Staff and tenant invitations use Supabase Edge Functions:

1. The browser submits an invite code and user ID.
2. The function validates the invite state and expiration.
3. The service-role client creates or updates the privileged role records.
4. The invite is marked redeemed.

The service-role key belongs only on the server. It must not be bundled through a Vite `VITE_*` variable.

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
- Maintenance creation still needs correct property/unit tenant resolution.
- RLS coverage is incomplete for some domain tables.
- Some dashboard figures and billing values are presentation/demo data.
- No background worker or queue is required by the current MVP, but recurring invoices and notifications would eventually need one.
