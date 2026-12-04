# Estify

[![React](https://img.shields.io/badge/React-19-1E293B?logo=react&logoColor=61DAFB)](https://react.dev)
[![TypeScript](https://img.shields.io/badge/TypeScript-5.8-3178C6?logo=typescript&logoColor=white)](https://www.typescriptlang.org/)
[![Vite](https://img.shields.io/badge/Vite-6-646CFF?logo=vite&logoColor=white)](https://vite.dev/)
[![Supabase](https://img.shields.io/badge/Supabase-3FCF8E?logo=supabase&logoColor=white)](https://supabase.com)

Estify is a multi-tenant property-management SaaS for property owners, administrators, staff and tenants. It brings properties, units, tenants, staff, maintenance workflows, invoices and messaging into one role-aware application.

This repository is both a working product prototype and a full-stack engineering portfolio project. Feature status is documented conservatively: routes or database tables do not by themselves mean that a workflow is complete.

## Product Areas

| Area | Current status |
| --- | --- |
| Authentication and role-aware routing | Implemented for owner, admin, staff and tenant roles |
| Organization setup | Partial | Owner UI exists; greenfield bootstrap and membership RPCs are implemented, but frontend integration still uses the legacy `user_roles` contract |
| Properties and units | Owner/admin CRUD and unit management are implemented |
| Tenant and staff invitations | Partial | Legacy UI/Edge Function paths remain; the greenfield database has separate transactional organization and tenant invitation lifecycles that are not yet integrated with the app |
| Maintenance | Page and data operations exist; parts of the workflow still use placeholders |
| Invoices and payments | Schema and basic invoice UI/data operations exist; no complete payment integration |
| Messages | Basic database-backed chat UI exists |
| Analytics | Page/workflow is paused |
| Mobile navigation | Responsive application shell and sidebar are implemented |

See [Feature Status](docs/feature-status.md) for the detailed matrix.

## Architecture

```text
React + TypeScript + Vite
  |  React Router, TanStack Query, React Hook Form
  v
Supabase JavaScript client
  |-- Supabase Auth
  |-- PostgreSQL
  |-- Row Level Security
  |-- Storage
  |-- Edge Functions
  `-- PostgreSQL transaction RPCs
```

- React Query manages server-state caching and mutations.
- Supabase Auth identifies the signed-in user.
- PostgreSQL stores organizations, properties, units, leases, tenants, staff, maintenance, invoices and messages.
- RLS protects organization and user-owned records in the database.
- Greenfield organization, membership, invitation, staff lifecycle and lease transactions are narrowly granted PostgreSQL RPCs. The current frontend and legacy Edge Function flows are not yet integrated with this database model.
- The seed script uses the Supabase service role only for local/demo administration.

Read [Architecture](docs/architecture.md), [Database](docs/database.md), [Security](docs/security.md) and [User Flows](docs/user-flows.md) for implementation details.

## Technology

- **Frontend:** React 19, TypeScript, Vite
- **Routing:** React Router
- **Server state:** TanStack Query
- **Forms:** React Hook Form
- **UI:** Responsive React components, Lucide icons
- **Charts:** Recharts
- **Notifications:** React Hot Toast
- **Backend:** Supabase Auth, PostgreSQL and Edge Functions
- **Authorization:** PostgreSQL RLS
- **Database tooling:** Supabase CLI and migrations

## Quick Start

### Requirements

- Node.js and pnpm
- Docker Desktop
- Supabase CLI
- A local or hosted Supabase project

### Install and configure

```bash
pnpm install
cp .env.example .env
```

Set the browser-safe public values:

```dotenv
VITE_SUPABASE_URL=<supabase-url>
VITE_SUPABASE_ANON_KEY=<supabase-anon-key>
```

The anon key is public and must be paired with RLS. Never expose a Supabase service-role key through a `VITE_*` variable or any browser bundle.

### Run locally with Supabase

```bash
supabase start
supabase status
pnpm dev
```

The Vite development server is available at `http://localhost:5173` by default. Update `.env` with the local API URL and anon key reported by `supabase status`.

### Useful commands

```bash
pnpm dev       # start the Vite development server
pnpm build     # create a production build
pnpm preview   # preview the production build
pnpm seed      # seed local/demo data with privileged administrative access
pnpm verify:client-secrets # verify configured server secret values are absent from dist/
pnpm test      # run Vitest
pnpm test:coverage # run Vitest with V8 coverage
pnpm test:e2e  # run the Playwright smoke test
pnpm test:seed-safety # verify seed guards
supabase db reset --local # rebuild only the disposable local database
supabase test db # run pgTAP database suites
bash supabase/tests/database/transaction_concurrency.sh # run independent-session DB tests
```

### Seed data

The seed script requires administrative access and is disabled unless an explicitly approved disposable project is configured. Use a separate ignored `.env.seed` file (never a `VITE_*` secret):

```bash
pnpm seed
```

Set `SUPABASE_URL`, `SUPABASE_SERVICE_ROLE_KEY`, `SEED_ENVIRONMENT=disposable`, and the exact `SEED_PROJECT_REF` in `.env.seed`. Localhost targets are allowed when the project ref matches. Remote targets additionally require `SEED_ALLOW_REMOTE_DISPOSABLE=true`. The script does not perform automatic cleanup: schema relationships do not currently provide a reliable seed ownership marker, and broad deletion is unsafe. Seed failures stop the run. Keep service-role keys out of browser builds and version control.

Gemini analysis is disabled at the `gemini-analysis` Edge Function endpoint by default. Do not configure a Gemini key while disabled. The endpoint returns `503` unless `GEMINI_ANALYSIS_ENABLED=true` is explicitly configured server-side. Before eventual activation, implement and verify role/organization authorization, per-user and per-organization rate limits and quotas, request size/time limits, and privacy/retention disclosures for text sent to Google. Once approved, configure secrets with `supabase secrets set GEMINI_ANALYSIS_ENABLED=true GEMINI_API_KEY=... SUPABASE_ANON_KEY=... APP_ORIGIN=...` (use the Supabase dashboard’s Edge Function secrets UI if preferred); never expose the Gemini key in Vite variables. Deploy with `supabase functions deploy gemini-analysis`.

## Repository Guide

```text
App.tsx                 application routes and route guards
pages/                  application screens
components/             reusable layout and UI components
contexts/               authentication context
hooks/                  React Query and application hooks
services/               Supabase data-access functions
types/                  generated database types and domain types
supabase/migrations/    database schema and RLS migration
supabase/functions/     Supabase Edge Functions
seed-db.ts              local/demo seed utility
docs/                   architecture and engineering documentation
```

## Database and Authentication

- Schema and RLS definitions: `supabase/migrations/`
- Generated database types: `types/database.types.ts`
- Supabase browser client: `services/supabaseClient.ts`
- Auth and role state: `contexts/AuthContext.tsx`
- Route protection: `App.tsx`

Before relying on organization-scoped behavior, review the RLS policy matrix and test both allowed and denied cross-organization access.

## Current Limitations

- Maintenance request creation is not yet fully wired to real property/unit and user relationships.
- The AI maintenance assistant is present in the UI but its active button flow is paused.
- Billing values and some dashboard figures are not all derived from live transactional records.
- Analytics and maintenance detail routes are paused.
- Voice, video, attachment and other messaging actions are placeholder controls.
- The frontend still queries legacy `user_roles` and is not integrated with the greenfield membership/RPC model.
- Invoice generation, payments, allocations, refunds, maintenance and messaging transaction operations remain deferred.
- Unresolved maintenance assignments can block staff lifecycle changes; immediate access revocation must be addressed before production readiness.
- CI is configured but no GitHub Actions run is claimed. Production deployment remains unvalidated.

These gaps are intentional and are recorded rather than hidden behind mock success states.

## Documentation

- [Documentation Index](docs/README.md)
- [Architecture](docs/architecture.md)
- [Database Model](docs/database.md)
- [Feature Status](docs/feature-status.md)
- [User Flows](docs/user-flows.md)
- [Security](docs/security.md)
- [Testing](docs/testing.md)
- [Database test instructions](supabase/tests/database/README.md)

## Contributing

Keep changes small and reviewable:

1. Inspect the relevant UI, hook and service before changing behavior.
2. Use migrations for database and RLS changes.
3. Keep privileged operations outside the browser.
4. Handle loading, empty, error and permission-denied states.
5. Do not present planned or demo-only behavior as complete.
6. Run the relevant build and tests before delivery.
