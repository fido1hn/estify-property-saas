# Security

## Security Model

Estify uses Supabase Auth for identity and PostgreSQL RLS for database authorization. UI route guards improve navigation but do not replace server/database authorization.

## Authentication

`AuthContext.tsx`:

- Restores the current Supabase session
- Subscribes to auth state changes
- Loads the current profile
- Loads the current application role
- Supplies sign-out behavior

The auth guard redirects unauthenticated users to login. The role guard redirects users whose role is not allowed for a route.

## Role Authorization

The interface currently presents these roles:

- Owner
- Admin
- Staff
- Tenant

The greenfield database authorization source is `organization_memberships`: one owner/admin/staff role per user and organization, with independent tenant records optionally linked to Auth. Property staff permissions come from active assignments and permission profiles, not job titles. The React app still reads the legacy `user_roles` table and has not yet been integrated with this model.

## Organization Isolation

The organization is the database tenant boundary. E4.2 RLS and E4.3.1 transaction RPCs enforce relationships through:

```text
authenticated user
  -> organization
  -> property or staff/tenant relationship
```

Tests must cover both allowed and denied access:

- Same owner organization
- Another owner organization
- Tenant outside the organization
- Staff outside the organization
- Anonymous user
- Missing role or profile

## Invite Functions

The greenfield database has separate organization-membership and tenant invitations. E4.3.1 RPCs authenticate with `auth.uid()`, require confirmed email matching, lock invitation/organization state, store only token digests, enforce expiry/revocation/one-time redemption, create membership or link tenant identity atomically, and audit successful state changes. Tenant invitation redemption does not grant organization membership. The existing frontend/Edge Function flows are not yet wired to these RPCs; review them separately before enabling them against the new schema.

## Service-Role Secret Handling

The `seed-db.ts` script and invite functions require privileged access.

Rules:

- Never expose a service-role key through `import.meta.env`
- Never name a browser key with `VITE_*`
- Never commit `.env`
- Keep the seed script server-only
- Rotate any service-role key that has entered a browser bundle or public repository
- Prefer Supabase CLI secrets or deployment secret storage for Edge Functions

The seed script reads server-only variables from `.env.seed`, requires `SEED_ENVIRONMENT=disposable` plus a matching `SEED_PROJECT_REF`, and requires an extra explicit flag for remote demo targets. It performs no broad cleanup. Do not put any secret in the browser `.env` file.

Gemini analysis is disabled at the `gemini-analysis` endpoint unless `GEMINI_ANALYSIS_ENABLED=true`. Do not configure the provider key while disabled. Before reactivation, implement role and organization authorization, abuse controls (per-user/org quotas, rate limits, request/concurrency bounds and timeouts), and document privacy/retention and third-party processing of submitted text. Only then configure `GEMINI_API_KEY`, `SUPABASE_ANON_KEY`, `GEMINI_ANALYSIS_ENABLED=true`, and `APP_ORIGIN` as Edge Function secrets. The Vite build must never receive the Gemini key.

## RLS and Transaction Testing

The local pgTAP and independent-session suites exercise organization and role boundaries, direct-write grants, transactional lifecycle changes and concurrency. At minimum, continue testing each organization-scoped table for:

- Owner select/insert/update/delete
- Admin select/insert/update/delete
- Staff select and allowed mutations
- Tenant select and allowed mutations
- Cross-organization denial
- Anonymous denial

Policy behavior should be tested against Supabase/PostgreSQL, not only mocked in the frontend.

## Financial Security

Before billing is production-facing:

- Use integer minor units
- Make payment callbacks idempotent
- Verify provider signatures server-side
- Store provider event IDs
- Prevent duplicate status transitions
- Audit invoice and payment changes
- Keep provider and webhook secrets server-side

## Storage Security

Verify:

- Which users may upload property images
- Whether uploaded objects are public or signed
- File size and MIME restrictions
- Object naming and overwrite behavior
- Orphan cleanup after failed property creation
- Organization ownership of property objects

## Incident and Review Checklist

- Review the migration and RLS policies before every schema change.
- Do not bypass RLS to unblock development.
- Use least-privilege database grants.
- Add audit records to privileged financial and status changes.
- Add a security-focused test suite before a production launch.
