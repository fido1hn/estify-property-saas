# Estify — Project Context and Handoff

## Why this project exists
Estify is being developed as a real, useful property-management SaaS product and as a flagship portfolio project for a full-stack engineer seeking international remote opportunities. The goal is not a tutorial clone or a collection of CRUD screens. It should demonstrate the ability to understand business requirements, design secure data models, implement complete workflows, test them, deploy the product and explain engineering decisions.

## Intended positioning
A property operations platform for property owners and property-management organizations to manage properties, units, tenants, leases, invoices, payments, maintenance and operational reporting.

The product may support Nigerian property-management workflows and NGN amounts, but it should be designed cleanly enough to evolve for other markets. Verify the current schema and currency representation before changing anything.

## Database milestone status (2026-12-04)

The approved greenfield database is represented by three migrations: initial schema (`20261130000100`), authorization/RLS (`20261130000200`), and transactional organization/invitation/membership/staff/lease operations (`20261130000300`). E4.3.1 is implemented in the third migration and remains uncommitted until explicit approval. Its verified local baseline is 440 pgTAP assertions and 16 independent-session concurrency scenarios.

The database milestone is not application integration: the React app still queries the legacy `user_roles` contract. Wire Auth, organization selection, invitations, staff/property assignment and lease UI/services to the new membership/RPC model before claiming those database flows are available end to end. Do not modify the approved E3 architecture to make the current app appear integrated.

Before production readiness, resolve or implement: immediate staff access revocation despite unresolved maintenance assignments; same-day cancellation semantics for a scheduled lease beginning today; invitation email delivery; invoice generation; payment/allocation/refund operations; maintenance and messaging transactions; and frontend integration. Historical non-void lease relationships for leasing-staff tenant invitations and creator authorization revalidation at redemption remain documented implementation behavior, not explicit E3 requirements.

## Current project baseline (from prior repository inspection)
- Public repository: https://github.com/fido1hn/estify-property-saas
- React + TypeScript + Vite frontend.
- Supabase Auth, Postgres, Storage and RLS.
- TanStack Query for server-state handling.
- React Router for routing and protected/role-based route composition.
- React Hook Form and toast notifications are present in dependencies.
- The app has modules/routes for dashboard, properties, property details, tenants, tenant details, staff, staff details, maintenance, billing, messages and settings.
- The README describes owner/admin/staff/tenant experiences, property and unit management, role-scoped access and planned/schema-ready areas such as tenant invitations, maintenance, invoices and payments. Verify the actual implementation before treating these as done.
- The app has a seed script that uses a Supabase service-role key for administrative setup. Keep that script server/local-only and ensure the key is never bundled into the browser.

## Framework decision
The starting recommendation is to retain React + Vite for the existing authenticated SaaS dashboard. A migration to Next.js is not justified merely for résumé value. Reassess only if the product gains substantial public, SEO-sensitive pages, needs server-rendered content, or has a clear server-side architecture requirement that Next.js would solve more simply. If server-side processing is needed, compare a small Fastify API, Supabase Edge Functions and other options against the actual requirements before choosing.

## MVP acceptance journeys
### Owner / organization journey
1. Create an organization.
2. Add one or more properties.
3. Create units under a property.
4. Invite a staff member and a tenant.
5. Create a lease for a unit and tenant.
6. Generate an invoice for the lease.
7. Record or receive a payment and update the invoice safely.
8. View the property's occupancy and financial summaries.

### Tenant journey
1. Accept an invitation and complete onboarding.
2. View their own lease and invoices.
3. View payment status and receipts.
4. Submit a maintenance request.
5. Follow request status and updates.

### Staff journey
1. View work assigned to them.
2. Update maintenance request status.
3. Add progress notes or completion details.
4. See only the organization/property data permitted by their role.

## Engineering qualities to demonstrate
- Multi-tenant data isolation enforced through PostgreSQL RLS and appropriate constraints.
- Correct role-based authorization for owner, admin, staff and tenant actions.
- Relational database design, appropriate indexes and referential integrity.
- Strong API/data-boundary validation and consistent error handling.
- Correct money handling using integer minor units, not floating-point arithmetic.
- Transaction-safe invoice/payment state changes.
- Idempotent handling of payment webhooks and other external events.
- Background processing for recurring invoices and notifications where justified.
- Audit history for important changes.
- Automated tests for critical allowed and denied access paths.
- Docker/deployment configuration and reproducible setup documentation where appropriate.

## Scope discipline
Build one end-to-end workflow at a time. Do not begin with elaborate analytics, AI features, microservices or unnecessary infrastructure. Complete and test the core owner, tenant and staff journeys first. Add integrations only when their requirements, provider eligibility and operational costs are understood.

## Collaboration expectations for Codex
- Read `AGENTS.md` first.
- Begin with a read-only audit and written plan.
- Ask before destructive database changes, framework migrations, major schema rewrites or introducing paid services.
- Use existing conventions unless there is a documented reason to change them.
- Do not claim functionality is complete without following the workflow through UI, data layer, authorization and tests.
- Keep commits and changes focused and explain trade-offs.
